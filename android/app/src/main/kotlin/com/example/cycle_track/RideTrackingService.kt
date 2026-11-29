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

/** Foreground service with CPU wake-lock, provider fallback, and Live-Update notification. */
class RideTrackingService : Service(), LocationListener {

    companion object {
        const val ACTION_START = "com.example.cycle_track.ACTION_START"
        const val ACTION_PAUSE = "com.example.cycle_track.ACTION_PAUSE"
        const val ACTION_RESUME = "com.example.cycle_track.ACTION_RESUME"
        const val ACTION_STOP = "com.example.cycle_track.ACTION_STOP"
        const val ACTION_UPDATE_NOTIFICATION = "com.example.cycle_track.ACTION_UPDATE_NOTIFICATION"
        const val EXTRA_SUMMARY_TEXT = "summaryText"

        private const val CHANNEL_ID = "cycle_track_ride"
        private const val NOTIFICATION_ID = 1001
        private const val WAKE_LOCK_TAG = "cycle_track:RideWakeLock"

        @Volatile
        var isRunning: Boolean = false
            private set

        @Volatile
        var isPaused: Boolean = false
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

    override fun onCreate() {
        super.onCreate()
        locationManager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                isRunning = true
                isPaused = false
                val now = System.currentTimeMillis()
                accumulatedActiveMs = 0L
                segmentStartMs = now
                chronometerBaseMs = now
                lastSummaryText = "Tracking your ride..."
                acquireWakeLock()
                startForegroundWithNotification(lastSummaryText)
                startLocationUpdates()
            }
            ACTION_PAUSE -> {
                if (isRunning && !isPaused) {
                    isPaused = true
                    accumulatedActiveMs += System.currentTimeMillis() - segmentStartMs
                    stopLocationUpdates()
                    releaseWakeLock()
                    lastSummaryText = "Ride paused"
                    updateNotification(lastSummaryText)
                }
            }
            ACTION_RESUME -> {
                if (isRunning && isPaused) {
                    isPaused = false
                    val now = System.currentTimeMillis()
                    segmentStartMs = now
                    chronometerBaseMs = now - accumulatedActiveMs
                    acquireWakeLock()
                    startLocationUpdates()
                    lastSummaryText = "Tracking your ride..."
                    updateNotification(lastSummaryText)
                }
            }
            ACTION_UPDATE_NOTIFICATION -> {
                if (isRunning) {
                    val summary = intent.getStringExtra(EXTRA_SUMMARY_TEXT)
                    if (!summary.isNullOrBlank()) {
                        lastSummaryText = summary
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
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onLocationChanged(location: Location) {
        if (!isRunning || isPaused) return
        val payload = mapOf<String, Any>(
            "lat" to location.latitude,
            "lon" to location.longitude,
            "altitude" to location.altitude,
            "speedMps" to if (location.hasSpeed()) location.speed.toDouble() else 0.0,
            "accuracy" to if (location.hasAccuracy()) location.accuracy.toDouble() else 999.0,
            "timestampMs" to location.time,
        )
        onLocationUpdate?.invoke(payload)
    }

    override fun onProviderDisabled(provider: String) {
        if (!isRunning || isPaused) return
        if (provider == LocationManager.GPS_PROVIDER) {
            stopLocationUpdates()
            startLocationUpdates()
            if (!listening) {
                updateNotification("Location disabled — waiting for GPS")
            }
        }
    }

    override fun onProviderEnabled(provider: String) {
        if (!isRunning || isPaused) return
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

    private fun startLocationUpdates() {
        if (listening) return
        val fineGranted = ActivityCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        if (!fineGranted) return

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
                3.0f,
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
            locationManager.removeUpdates(this)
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
            .setContentTitle(if (isPaused) "Cycle Track • Paused" else "Cycle Track • Live")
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

        // Promote to Android 16+ Live Updates status-bar chip when supported on device.
        if (Build.VERSION.SDK_INT >= 36) {
            try {
                val method = builder.javaClass.getMethod(
                    "setRequestPromotedOngoing",
                    Boolean::class.javaPrimitiveType,
                )
                method.invoke(builder, true)
            } catch (_: Throwable) {
                // Fallback gracefully on older AndroidX/OS builds.
            }
        }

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
