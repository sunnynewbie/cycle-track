package com.example.cycle_track

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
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
        private const val BLE_METHOD_CHANNEL = "com.example.cycle_track/ble_sensors"
        private const val BLE_SCAN_EVENT_CHANNEL = "com.example.cycle_track/ble_scan_stream"
        private const val BLE_READING_EVENT_CHANNEL = "com.example.cycle_track/sensor_stream"
        private const val PERMISSION_REQUEST_CODE = 4201
        private const val BLE_PERMISSION_REQUEST_CODE = 4202
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPermissionCheck: (() -> Boolean)? = null
    private var pendingBlePermissionResult: MethodChannel.Result? = null
    private val bleHeartRateManager by lazy { BleHeartRateManager(applicationContext) }
    private val voiceAnnouncer by lazy { VoiceAnnouncer(applicationContext) }
    private var bleScanEventSink: EventChannel.EventSink? = null
    private var bleReadingEventSink: EventChannel.EventSink? = null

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
                    "autoPauseTracking" -> {
                        if (RideTrackingService.isRunning) {
                            sendServiceAction(RideTrackingService.ACTION_AUTO_PAUSE, foreground = false)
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
                        val chip = call.argument<String>("chip")
                        try {
                            val intent = Intent(this, RideTrackingService::class.java).apply {
                                action = RideTrackingService.ACTION_UPDATE_NOTIFICATION
                                putExtra(RideTrackingService.EXTRA_SUMMARY_TEXT, summary)
                                putExtra(RideTrackingService.EXTRA_CHIP_TEXT, chip)
                            }
                            startService(intent)
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }
                    "speak" -> {
                        val text = call.argument<String>("text").orEmpty()
                        voiceAnnouncer.speak(text) { spoken -> result.success(spoken) }
                    }
                    "shareGpx" -> {
                        val fileName = call.argument<String>("fileName") ?: "ride.gpx"
                        val content = call.argument<String>("content") ?: ""
                        val mimeType = call.argument<String>("mimeType") ?: "application/gpx+xml"
                        try {
                            shareTextFile(fileName, content, mimeType)
                            result.success(true)
                        } catch (e: Throwable) {
                            result.error("SHARE_FAILED", e.message ?: "Unable to share file.", null)
                        }
                    }
                    "shareImage" -> {
                        val fileName = call.argument<String>("fileName") ?: "ride.png"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("SHARE_FAILED", "No image bytes provided.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            shareBinaryFile(fileName, bytes, "image/png")
                            result.success(true)
                        } catch (e: Throwable) {
                            result.error("SHARE_FAILED", e.message ?: "Unable to share image.", null)
                        }
                    }
                    "saveImage" -> {
                        val fileName = call.argument<String>("fileName") ?: "ride.png"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("SAVE_FAILED", "No image bytes provided.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            saveImageToGallery(fileName, bytes)
                            result.success(true)
                        } catch (e: Throwable) {
                            result.error("SAVE_FAILED", e.message ?: "Unable to save image.", null)
                        }
                    }
                    "liveUpdatesStatus" -> result.success(liveUpdatesStatus())
                    "openLiveUpdatesSettings" -> result.success(openLiveUpdatesSettings())
                    "getState" -> {
                        result.success(
                            mapOf(
                                "isRunning" to RideTrackingService.isRunning,
                                "isPaused" to RideTrackingService.isPaused,
                                "isAutoPaused" to RideTrackingService.isAutoPaused,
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

        configureBleChannels(flutterEngine)
    }

    private fun configureBleChannels(flutterEngine: FlutterEngine) {
        bleHeartRateManager.onDeviceFound = { address, name, rssi ->
            bleScanEventSink?.success(
                mapOf("address" to address, "name" to name, "rssi" to rssi),
            )
        }
        bleHeartRateManager.onReading = { bpm, timestampMs ->
            bleReadingEventSink?.success(
                mapOf("heartRateBpm" to bpm, "timestampMs" to timestampMs),
            )
        }
        bleHeartRateManager.onConnectionStateChanged = { connected, address ->
            bleReadingEventSink?.success(
                mapOf("connected" to connected, "address" to address),
            )
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BLE_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkBlePermissions" -> result.success(bleHeartRateManager.hasPermissions())
                    "requestBlePermissions" -> handleRequestBlePermissions(result)
                    "isBluetoothEnabled" -> result.success(bleHeartRateManager.isBluetoothEnabled())
                    "startScan" -> {
                        bleHeartRateManager.startScan()
                        result.success(true)
                    }
                    "stopScan" -> {
                        bleHeartRateManager.stopScan()
                        result.success(true)
                    }
                    "connect" -> {
                        val address = call.argument<String>("address")
                        if (address == null) {
                            result.error("INVALID_ARGUMENT", "Missing device address.", null)
                        } else {
                            bleHeartRateManager.connect(address)
                            result.success(true)
                        }
                    }
                    "disconnect" -> {
                        bleHeartRateManager.disconnect()
                        result.success(true)
                    }
                    "getConnectedAddress" -> result.success(bleHeartRateManager.connectedAddress)
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, BLE_SCAN_EVENT_CHANNEL)
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        bleScanEventSink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        bleScanEventSink = null
                    }
                },
            )

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, BLE_READING_EVENT_CHANNEL)
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        bleReadingEventSink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        bleReadingEventSink = null
                    }
                },
            )
    }

    private fun handleRequestBlePermissions(result: MethodChannel.Result) {
        if (bleHeartRateManager.hasPermissions()) {
            result.success(true)
            return
        }
        if (pendingBlePermissionResult != null) {
            result.error("IN_PROGRESS", "Permission request already in progress.", null)
            return
        }
        pendingBlePermissionResult = result
        val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        ActivityCompat.requestPermissions(this, permissions, BLE_PERMISSION_REQUEST_CODE)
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
        } else if (requestCode == BLE_PERMISSION_REQUEST_CODE) {
            val pending = pendingBlePermissionResult
            pendingBlePermissionResult = null
            pending?.success(bleHeartRateManager.hasPermissions())
        }
    }

    override fun onDestroy() {
        voiceAnnouncer.shutdown()
        bleHeartRateManager.stopScan()
        bleHeartRateManager.disconnect()
        super.onDestroy()
    }

    private fun shareTextFile(fileName: String, content: String, mimeType: String) {
        val file = resolveExportFile(fileName, "ride.gpx")
        file.writeText(content)
        shareExportedFile(file, mimeType, "Export Ride")
    }

    private fun saveImageToGallery(fileName: String, bytes: ByteArray) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            throw UnsupportedOperationException("Saving to the gallery needs Android 10 or newer.")
        }
        val safeName = File(fileName).name.ifBlank { "ride.png" }
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, safeName)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Cycle Track")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("Could not create gallery entry.")
        try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Could not open gallery entry.")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Throwable) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    private fun shareBinaryFile(fileName: String, bytes: ByteArray, mimeType: String) {
        val file = resolveExportFile(fileName, "ride.png")
        file.writeBytes(bytes)
        shareExportedFile(file, mimeType, "Share Ride")
    }

    private fun resolveExportFile(fileName: String, fallbackName: String): File {
        val dir = File(cacheDir, "exports").apply { mkdirs() }
        val safeName = File(fileName).name.ifBlank { fallbackName }
        val file = File(dir, safeName)
        if (!file.canonicalPath.startsWith(dir.canonicalPath + File.separator)) {
            throw SecurityException("Invalid export file name.")
        }
        return file
    }

    private fun shareExportedFile(file: File, mimeType: String, chooserTitle: String) {
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = mimeType
            putExtra(Intent.EXTRA_STREAM, uri)
            // ClipData is what actually carries the read grant through
            // createChooser to the system share sheet (for its preview) and
            // on to the chosen app; EXTRA_STREAM alone isn't granted.
            clipData = ClipData.newRawUri(file.name, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(shareIntent, chooserTitle))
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

    /**
     * "unsupported" before Android 16, where there are no Live Updates;
     * otherwise "allowed" or "blocked" (the rider can turn them off per app).
     */
    private fun liveUpdatesStatus(): String {
        if (Build.VERSION.SDK_INT < 36) return "unsupported"
        return try {
            if (NotificationManagerCompat.from(this).canPostPromotedNotifications()) {
                "allowed"
            } else {
                "blocked"
            }
        } catch (_: Throwable) {
            "unsupported"
        }
    }

    private fun openLiveUpdatesSettings(): Boolean {
        // The Live Updates screen only exists on newer Android 16 builds; fall
        // back to the app's notification settings, then its details page.
        val promotion = Intent("android.settings.APP_NOTIFICATION_PROMOTION_SETTINGS").apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        }
        if (tryStartActivity(promotion)) return true
        val notifications = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        }
        if (tryStartActivity(notifications)) return true
        return tryStartActivity(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null),
            ),
        )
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
