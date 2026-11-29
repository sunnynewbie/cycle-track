package com.example.cycle_track

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Bridges Flutter MethodChannel/EventChannel calls to RideTrackingService and Android OS. */
class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.example.cycle_track/tracking"
        private const val EVENT_CHANNEL = "com.example.cycle_track/location_stream"
        private const val PERMISSION_REQUEST_CODE = 4201
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPermissionCheck: (() -> Boolean)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkPermissions" -> result.success(hasLocationPermission())
                    "requestPermissions" -> handleRequestPermissions(result)
                    "checkNotificationPermission" -> result.success(hasNotificationPermission())
                    "requestNotificationPermission" -> handleRequestNotificationPermission(result)
                    "isGpsEnabled" -> result.success(isGpsProviderEnabled())
                    "openLocationSettings" -> {
                        val opened = openSettingsWithFallback(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
                        result.success(opened)
                    }
                    "openAppSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        )
                        val opened = tryStartActivity(intent) ||
                            openSettingsWithFallback(Settings.ACTION_SETTINGS)
                        result.success(opened)
                    }
                    "startTracking" -> {
                        if (!hasLocationPermission()) {
                            result.error("PERMISSION_DENIED", "Location permission is required.", null)
                        } else if (!isGpsProviderEnabled()) {
                            result.error("GPS_DISABLED", "Please enable GPS / Location on your device.", null)
                        } else {
                            val ok = sendServiceAction(RideTrackingService.ACTION_START, foreground = true)
                            if (ok) result.success(true)
                            else result.error("SERVICE_ERROR", "Could not start tracking service.", null)
                        }
                    }
                    "pauseTracking" -> {
                        if (RideTrackingService.isRunning) {
                            sendServiceAction(RideTrackingService.ACTION_PAUSE, foreground = false)
                        }
                        result.success(true)
                    }
                    "resumeTracking" -> {
                        if (RideTrackingService.isRunning) {
                            sendServiceAction(RideTrackingService.ACTION_RESUME, foreground = false)
                        }
                        result.success(true)
                    }
                    "stopTracking" -> {
                        if (RideTrackingService.isRunning) {
                            sendServiceAction(RideTrackingService.ACTION_STOP, foreground = false)
                        }
                        result.success(true)
                    }
                    "updateNotification" -> {
                        if (!RideTrackingService.isRunning) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val summary = call.argument<String>("summary") ?: ""
                        try {
                            val intent = Intent(this, RideTrackingService::class.java).apply {
                                action = RideTrackingService.ACTION_UPDATE_NOTIFICATION
                                putExtra(RideTrackingService.EXTRA_SUMMARY_TEXT, summary)
                            }
                            startService(intent)
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }
                    "shareGpx" -> {
                        val fileName = call.argument<String>("fileName") ?: "ride.gpx"
                        val content = call.argument<String>("content") ?: ""
                        try {
                            shareGpxFile(fileName, content)
                            result.success(true)
                        } catch (e: Throwable) {
                            result.error("SHARE_FAILED", e.message ?: "Unable to share GPX file.", null)
                        }
                    }
                    "getState" -> {
                        result.success(
                            mapOf(
                                "isRunning" to RideTrackingService.isRunning,
                                "isPaused" to RideTrackingService.isPaused,
                            ),
                        )
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        RideTrackingService.onLocationUpdate = { data ->
                            mainHandler.post { events?.success(data) }
                        }
                    }

                    override fun onCancel(arguments: Any?) {
                        RideTrackingService.onLocationUpdate = null
                    }
                },
            )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST_CODE) {
            val pending = pendingPermissionResult
            val check = pendingPermissionCheck
            pendingPermissionResult = null
            pendingPermissionCheck = null
            pending?.success(check?.invoke() ?: hasLocationPermission())
        }
    }

    private fun shareGpxFile(fileName: String, content: String) {
        val dir = File(cacheDir, "gpx").apply { mkdirs() }
        val safeName = File(fileName).name.ifBlank { "ride.gpx" }
        val file = File(dir, safeName)
        if (!file.canonicalPath.startsWith(dir.canonicalPath + File.separator)) {
            throw SecurityException("Invalid GPX file name.")
        }
        file.writeText(content)
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = "application/gpx+xml"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(shareIntent, "Export Ride GPX"))
    }

    private fun openSettingsWithFallback(action: String): Boolean {
        return tryStartActivity(Intent(action)) ||
            tryStartActivity(Intent(Settings.ACTION_SETTINGS))
    }

    private fun tryStartActivity(intent: Intent): Boolean {
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: Throwable) {
            false
        }
    }

    private fun hasLocationPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun isGpsProviderEnabled(): Boolean {
        val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        return manager.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
            manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
    }

    private fun handleRequestPermissions(result: MethodChannel.Result) {
        if (hasLocationPermission()) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("IN_PROGRESS", "Permission request already in progress.", null)
            return
        }
        pendingPermissionResult = result
        pendingPermissionCheck = ::hasLocationPermission
        val permissions = mutableListOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            permissions.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        ActivityCompat.requestPermissions(
            this,
            permissions.toTypedArray(),
            PERMISSION_REQUEST_CODE,
        )
    }

    private fun handleRequestNotificationPermission(result: MethodChannel.Result) {
        if (hasNotificationPermission() || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("IN_PROGRESS", "Permission request already in progress.", null)
            return
        }
        pendingPermissionResult = result
        pendingPermissionCheck = ::hasNotificationPermission
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            PERMISSION_REQUEST_CODE,
        )
    }

    private fun sendServiceAction(action: String, foreground: Boolean): Boolean {
        return try {
            val intent = Intent(this, RideTrackingService::class.java).apply {
                this.action = action
            }
            if (foreground) {
                ContextCompat.startForegroundService(this, intent)
            } else {
                startService(intent)
            }
            true
        } catch (_: Throwable) {
            false
        }
    }
}
