package com.example.cycle_track

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority

/** Foreground service with CPU wake-lock, provider fallback, and Live-Update notification. */
class RideTrackingService : Service(), LocationListener {

    companion object {
        const val ACTION_START = "com.example.cycle_track.ACTION_START"
        const val ACTION_PAUSE = "com.example.cycle_track.ACTION_PAUSE"
        const val ACTION_RESUME = "com.example.cycle_track.ACTION_RESUME"
        const val ACTION_AUTO_PAUSE = "com.example.cycle_track.ACTION_AUTO_PAUSE"
        const val ACTION_STOP = "com.example.cycle_track.ACTION_STOP"
        const val ACTION_UPDATE_NOTIFICATION = "com.example.cycle_track.ACTION_UPDATE_NOTIFICATION"
        const val EXTRA_SUMMARY_TEXT = "summaryText"
        const val EXTRA_CHIP_TEXT = "chipText"

        private const val CHANNEL_ID = "cycle_track_ride"
        private const val NOTIFICATION_ID = 1001
        private const val WAKE_LOCK_TAG = "cycle_track:RideWakeLock"

        @Volatile
        var isRunning: Boolean = false
            private set

        @Volatile
        var isPaused: Boolean = false
            private set

        /**
         * True while paused because the rider stopped moving (auto-pause).
         * Unlike a manual pause, GPS keeps running so the app can see the
         * rider set off again and resume by itself.
         */
        @Volatile
        var isAutoPaused: Boolean = false
            private set

        @Volatile
        var onLocationUpdate: ((Map<String, Any>) -> Unit)? = null
    }

    private lateinit var locationManager: LocationManager
    private var wakeLock: PowerManager.WakeLock? = null
    private var listening = false
    private var chronometerBaseMs: Long = 0L
    private var accumulatedActiveMs: Long = 0L
    private var segmentStartMs: Long = 0L
    private var lastSummaryText: String = "Tracking your ride..."

    // Short text for the Live Update status-bar chip, such as "18 km/h".
    // Null until the first speed arrives; the chip then shows the timer.
    private var lastChipText: String? = null

    // Fused Location (fuses GPS/Wi-Fi/cell, warms up faster, degrades more
    // gracefully indoors) is used whenever Google Play services is present;
    // devices without it transparently keep using raw LocationManager below.
    private var useFusedLocation = false
    private var fusedClient: FusedLocationProviderClient? = null
    private val fusedCallback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            if (!shouldForwardLocations()) return
            val location = result.lastLocation ?: return
            onLocationUpdate?.invoke(locationToPayload(location))
        }
    }

    override fun onCreate() {
        super.onCreate()
        locationManager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        useFusedLocation = GoogleApiAvailability.getInstance()
            .isGooglePlayServicesAvailable(this) == ConnectionResult.SUCCESS
        if (useFusedLocation) {
            fusedClient = LocationServices.getFusedLocationProviderClient(this)
        }
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                isRunning = true
                isPaused = false
                isAutoPaused = false
                val now = System.currentTimeMillis()
                accumulatedActiveMs = 0L
                segmentStartMs = now
                chronometerBaseMs = now
                lastSummaryText = "Tracking your ride..."
                lastChipText = null
                acquireWakeLock()
                startForegroundWithNotification(lastSummaryText)
                seedWithLastKnownLocation()
                startLocationUpdates()
            }
            ACTION_PAUSE -> {
                if (isRunning && (!isPaused || isAutoPaused)) {
                    // From auto-pause the clock is already stopped; a manual
                    // pause then only has to switch GPS off.
                    if (!isPaused) {
                        accumulatedActiveMs += System.currentTimeMillis() - segmentStartMs
                    }
                    isPaused = true
                    isAutoPaused = false
                    stopLocationUpdates()
                    releaseWakeLock()
                    lastSummaryText = "Ride paused"
                    updateNotification(lastSummaryText)
                }
            }
            ACTION_AUTO_PAUSE -> {
                if (isRunning && !isPaused) {
                    isPaused = true
                    isAutoPaused = true
                    accumulatedActiveMs += System.currentTimeMillis() - segmentStartMs
                    // GPS and the wake lock stay on so movement can resume the ride.
                    lastSummaryText = "Auto-paused — start moving to resume"
                    updateNotification(lastSummaryText)
                }
            }
            ACTION_RESUME -> {
                if (isRunning && isPaused) {
                    isPaused = false
                    isAutoPaused = false
                    val now = System.currentTimeMillis()
                    segmentStartMs = now
                    chronometerBaseMs = now - accumulatedActiveMs
                    acquireWakeLock()
                    startLocationUpdates()
                    lastSummaryText = "Tracking your ride..."
                    lastChipText = null
                    updateNotification(lastSummaryText)
                }
            }
            ACTION_UPDATE_NOTIFICATION -> {
                if (isRunning) {
                    val summary = intent.getStringExtra(EXTRA_SUMMARY_TEXT)
                    if (!summary.isNullOrBlank()) {
                        lastSummaryText = summary
                        lastChipText = intent.getStringExtra(EXTRA_CHIP_TEXT)
                        updateNotification(summary)
                    }
                }
            }
            ACTION_STOP -> {
                stopTracking()
            }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        stopLocationUpdates()
        releaseWakeLock()
        isRunning = false
        isPaused = false
        isAutoPaused = false
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /** Locations flow while recording and while auto-paused, never when manually paused. */
    private fun shouldForwardLocations(): Boolean = isRunning && (!isPaused || isAutoPaused)

    override fun onLocationChanged(location: Location) {
        if (!shouldForwardLocations()) return
        onLocationUpdate?.invoke(locationToPayload(location))
    }

    private fun locationToPayload(location: Location): Map<String, Any> {
        val payload = mutableMapOf<String, Any>(
            "lat" to location.latitude,
            "lon" to location.longitude,
            "altitude" to location.altitude,
            "speedMps" to if (location.hasSpeed()) location.speed.toDouble() else 0.0,
            "hasSpeed" to location.hasSpeed(),
            "accuracy" to if (location.hasAccuracy()) location.accuracy.toDouble() else 999.0,
            "timestampMs" to location.time,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (location.hasVerticalAccuracy()) {
                payload["verticalAccuracy"] = location.verticalAccuracyMeters.toDouble()
            }
            if (location.hasSpeedAccuracy()) {
                payload["speedAccuracy"] = location.speedAccuracyMetersPerSecond.toDouble()
            }
        }
        return payload
    }

    // Only fire for the legacy LocationManager path below — FusedLocationProviderClient
    // has no equivalent callback, so on that path a mid-ride GPS toggle-off simply
    // stops producing fixes until the ride is stopped/restarted.
    override fun onProviderDisabled(provider: String) {
        if (!shouldForwardLocations()) return
        if (provider == LocationManager.GPS_PROVIDER) {
            stopLocationUpdates()
            startLocationUpdates()
            if (!listening) {
                updateNotification("Location disabled — waiting for GPS")
            }
        }
    }

    override fun onProviderEnabled(provider: String) {
        if (!shouldForwardLocations()) return
        if (provider == LocationManager.GPS_PROVIDER) {
            stopLocationUpdates()
            startLocationUpdates()
            updateNotification(lastSummaryText)
        }
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG).apply {
                setReferenceCounted(false)
                acquire(6 * 60 * 60 * 1000L)
            }
        } catch (_: Throwable) {
            wakeLock = null
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Throwable) {
            // Ignore already-released wake lock.
        } finally {
            wakeLock = null
        }
    }

    // Emits a cached fix immediately so the UI isn't blank while waiting for
    // the first live update — only when it's fresh enough to be trustworthy.
    private fun seedWithLastKnownLocation() {
        val fineGranted = ActivityCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        if (!fineGranted) return

        val maxAgeMs = 2 * 60 * 1000L
        val now = System.currentTimeMillis()

        val client = fusedClient
        if (useFusedLocation && client != null) {
            try {
                client.lastLocation.addOnSuccessListener { location ->
                    if (location != null && now - location.time <= maxAgeMs) {
                        onLocationUpdate?.invoke(locationToPayload(location))
                    }
                }
            } catch (_: SecurityException) {
                // Permission revoked between the check above and this call; ignore.
            }
            return
        }

        try {
            val candidates = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            val freshest = candidates
                .mapNotNull { provider ->
                    if (locationManager.isProviderEnabled(provider)) {
                        locationManager.getLastKnownLocation(provider)
                    } else {
                        null
                    }
                }
                .filter { now - it.time <= maxAgeMs }
                .maxByOrNull { it.time }
            if (freshest != null) {
                onLocationUpdate?.invoke(locationToPayload(freshest))
            }
        } catch (_: SecurityException) {
            // Permission revoked between the check above and this call; ignore.
        }
    }

    private fun startLocationUpdates() {
        if (listening) return
        val fineGranted = ActivityCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        if (!fineGranted) return

        val client = fusedClient
        if (useFusedLocation && client != null) {
            // No minimum distance: fixes must keep arriving while the rider
            // stands still, or auto-pause has no proof they stopped. The bloc
            // already filters out stationary GPS jitter.
            val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 1000L)
                .setMinUpdateDistanceMeters(0f)
                .build()
            try {
                client.requestLocationUpdates(request, fusedCallback, Looper.getMainLooper())
                listening = true
            } catch (_: SecurityException) {
                listening = false
            }
            return
        }

        val provider = when {
            locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER) ->
                LocationManager.GPS_PROVIDER
            locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ->
                LocationManager.NETWORK_PROVIDER
            else -> null
        } ?: return

        try {
            locationManager.requestLocationUpdates(
                provider,
                1000L,
                0f,
                this,
                Looper.getMainLooper(),
            )
            listening = true
        } catch (_: SecurityException) {
            listening = false
        } catch (_: IllegalArgumentException) {
            listening = false
        }
    }

    private fun stopLocationUpdates() {
        if (!listening) return
        try {
            val client = fusedClient
            if (useFusedLocation && client != null) {
                client.removeLocationUpdates(fusedCallback)
            } else {
                locationManager.removeUpdates(this)
            }
        } catch (_: Throwable) {
            // Ignore listener removal errors on teardown.
        } finally {
            listening = false
        }
    }

    private fun stopTracking() {
        stopLocationUpdates()
        releaseWakeLock()
        isRunning = false
        isPaused = false
        isAutoPaused = false
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Throwable) {
            // Ignore foreground stop errors.
        }
        stopSelf()
    }

    private fun startForegroundWithNotification(text: String) {
        try {
            val notification = buildNotification(text)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Throwable) {
            stopSelf()
        }
    }

    private fun updateNotification(text: String) {
        try {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, buildNotification(text))
        } catch (_: Throwable) {
            // Non-fatal if notification permission is revoked mid-ride.
        }
    }

    private fun buildNotification(text: String): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(
                when {
                    isAutoPaused -> "Cycle Track • Auto-paused"
                    isPaused -> "Cycle Track • Paused"
                    else -> "Cycle Track • Live"
                },
            )
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setUsesChronometer(!isPaused)
            .setShowWhen(!isPaused)
            .setWhen(chronometerBaseMs)
            .setContentIntent(pendingIntent)
            // Ask Android 16+ to show this as a Live Update: a status-bar chip
            // on Pixel, the Now Bar on Samsung, Live Alerts on OnePlus, and so
            // on. Older versions ignore it and show a normal notification.
            // Promotion needs a plain style (no custom views or colorizing),
            // a title, and the POST_PROMOTED_NOTIFICATIONS permission.
            .setRequestPromotedOngoing(true)
            .setShortCriticalText(
                when {
                    isPaused -> "Paused"
                    else -> lastChipText
                },
            )

        return builder.build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Ride Tracking",
                NotificationManager.IMPORTANCE_LOW,
            )
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }
}
