package com.example.cycle_track

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import java.util.UUID

/**
 * Scans for and connects to a standard BLE Heart Rate Service (0x180D) sensor
 * (chest straps, watches, etc). Any device advertising this GATT service works —
 * it is a BLE SIG standard, not vendor-specific.
 */
class BleHeartRateManager(private val context: Context) {

    companion object {
        private val HEART_RATE_SERVICE: UUID = sigUuid(0x180D)
        private val HEART_RATE_MEASUREMENT: UUID = sigUuid(0x2A37)
        private val CLIENT_CONFIG_DESCRIPTOR: UUID = sigUuid(0x2902)

        private fun sigUuid(shortCode: Long): UUID =
            UUID.fromString(String.format("%08X-0000-1000-8000-00805f9b34fb", shortCode))
    }

    var onDeviceFound: ((address: String, name: String?, rssi: Int) -> Unit)? = null
    var onReading: ((bpm: Int, timestampMs: Long) -> Unit)? = null
    var onConnectionStateChanged: ((connected: Boolean, address: String?) -> Unit)? = null

    private val mainHandler = Handler(Looper.getMainLooper())
    private val bluetoothManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    private val adapter: BluetoothAdapter? get() = bluetoothManager?.adapter
    private var scanner: BluetoothLeScanner? = null
    private var gatt: BluetoothGatt? = null
    private var scanning = false
    var connectedAddress: String? = null
        private set

    fun hasPermissions(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            hasPermission(Manifest.permission.BLUETOOTH_SCAN) &&
                hasPermission(Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            hasPermission(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun hasPermission(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
    }

    fun isBluetoothEnabled(): Boolean = adapter?.isEnabled == true

    @Suppress("MissingPermission")
    fun startScan() {
        if (!hasPermissions() || !isBluetoothEnabled()) return
        val leScanner = adapter?.bluetoothLeScanner ?: return
        if (scanning) return
        scanner = leScanner
        scanning = true
        val filters = listOf(
            ScanFilter.Builder().setServiceUuid(android.os.ParcelUuid(HEART_RATE_SERVICE)).build(),
        )
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()
        leScanner.startScan(filters, settings, scanCallback)
    }

    @Suppress("MissingPermission")
    fun stopScan() {
        if (!scanning) return
        scanning = false
        try {
            scanner?.stopScan(scanCallback)
        } catch (_: Throwable) {
            // Best-effort; adapter may already be off.
        }
    }

    private val scanCallback = object : ScanCallback() {
        @Suppress("MissingPermission")
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val device = result.device
            mainHandler.post {
                onDeviceFound?.invoke(device.address, device.name, result.rssi)
            }
        }
    }

    @Suppress("MissingPermission")
    fun connect(address: String) {
        if (!hasPermissions()) return
        disconnect()
        val device: BluetoothDevice = adapter?.getRemoteDevice(address) ?: return
        gatt = device.connectGatt(context, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
    }

    @Suppress("MissingPermission")
    fun disconnect() {
        gatt?.close()
        gatt = null
        val previous = connectedAddress
        connectedAddress = null
        if (previous != null) {
            mainHandler.post { onConnectionStateChanged?.invoke(false, previous) }
        }
    }

    private val gattCallback = object : BluetoothGattCallback() {
        @Suppress("MissingPermission")
        override fun onConnectionStateChange(bluetoothGatt: BluetoothGatt, status: Int, newState: Int) {
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                bluetoothGatt.discoverServices()
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                val address = connectedAddress
                connectedAddress = null
                mainHandler.post { onConnectionStateChanged?.invoke(false, address) }
            }
        }

        @Suppress("MissingPermission")
        override fun onServicesDiscovered(bluetoothGatt: BluetoothGatt, status: Int) {
            val service = bluetoothGatt.getService(HEART_RATE_SERVICE) ?: return
            val characteristic = service.getCharacteristic(HEART_RATE_MEASUREMENT) ?: return
            bluetoothGatt.setCharacteristicNotification(characteristic, true)
            val descriptor = characteristic.getDescriptor(CLIENT_CONFIG_DESCRIPTOR)
            if (descriptor != null) {
                descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                bluetoothGatt.writeDescriptor(descriptor)
            }
            connectedAddress = bluetoothGatt.device.address
            mainHandler.post { onConnectionStateChanged?.invoke(true, connectedAddress) }
        }

        override fun onCharacteristicChanged(
            bluetoothGatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
        ) {
            if (characteristic.uuid != HEART_RATE_MEASUREMENT) return
            val bpm = parseHeartRate(characteristic.value) ?: return
            mainHandler.post { onReading?.invoke(bpm, System.currentTimeMillis()) }
        }
    }

    /**
     * Heart Rate Measurement characteristic layout per Bluetooth SIG GATT spec:
     * byte 0 flags (bit 0 = HR value format, 0 = UINT8, 1 = UINT16), followed by
     * the HR value in the matching width. Energy/RR-interval fields are ignored.
     */
    private fun parseHeartRate(data: ByteArray?): Int? {
        if (data == null || data.isEmpty()) return null
        val flags = data[0].toInt()
        val is16Bit = (flags and 0x01) != 0
        return if (is16Bit) {
            if (data.size < 3) return null
            (data[1].toInt() and 0xFF) or ((data[2].toInt() and 0xFF) shl 8)
        } else {
            if (data.size < 2) return null
            data[1].toInt() and 0xFF
        }
    }
}
