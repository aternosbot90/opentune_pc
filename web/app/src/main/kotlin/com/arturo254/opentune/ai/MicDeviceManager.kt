/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ai

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import kotlinx.coroutines.flow.MutableStateFlow

data class MicInputOption(
    val id: Int, // -1 for Auto / Default
    val label: String,
    val typeLabel: String,
    val isBluetooth: Boolean = false,
)

object MicDeviceManager {
    val availableMics = MutableStateFlow<List<MicInputOption>>(emptyList())
    val activeMicLabel = MutableStateFlow("Auto (Default)")

    fun refreshMics(context: Context, preferredId: Int = -1): List<MicInputOption> {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return emptyList()
        val inputs = runCatching { am.getDevices(AudioManager.GET_DEVICES_INPUTS) }.getOrNull().orEmpty()

        val options = mutableListOf(
            MicInputOption(id = -1, label = "Auto (System Default)", typeLabel = "Auto"),
        )
        val seenLabels = mutableSetOf<String>()

        for (dev in inputs) {
            val (typeName, isBt) = when (dev.type) {
                AudioDeviceInfo.TYPE_BUILTIN_MIC -> "Phone Mic" to false
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "Bluetooth Mic" to true
                AudioDeviceInfo.TYPE_BLE_HEADSET -> "BLE Earbuds" to true
                AudioDeviceInfo.TYPE_WIRED_HEADSET -> "Wired Headset Mic" to false
                AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_DEVICE -> "USB Mic" to false
                else -> continue
            }
            val rawName = dev.productName?.toString()?.trim().orEmpty()
            val label = if (rawName.isNotBlank() && !rawName.equals(Build.MODEL, ignoreCase = true)) {
                "$typeName ($rawName)"
            } else {
                typeName
            }
            if (seenLabels.add(label)) {
                options.add(MicInputOption(id = dev.id, label = label, typeLabel = typeName, isBluetooth = isBt))
            }
        }

        availableMics.value = options
        val chosen = options.find { it.id == preferredId }
        activeMicLabel.value = when {
            chosen != null && chosen.id != -1 -> chosen.label
            options.any { it.isBluetooth } -> options.first { it.isBluetooth }.label
            else -> options.firstOrNull { it.id != -1 }?.label ?: "Phone Mic"
        }
        return options
    }

    @Suppress("DEPRECATION")
    fun applyPreferredMic(context: Context, preferredId: Int) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        val options = refreshMics(context, preferredId)
        val target = options.find { it.id == preferredId }

        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (preferredId == -1) {
                    am.clearCommunicationDevice()
                } else {
                    val dev = am.getDevices(AudioManager.GET_DEVICES_INPUTS).firstOrNull { it.id == preferredId }
                    if (dev != null) am.setCommunicationDevice(dev)
                }
            } else {
                if (target?.isBluetooth == true) {
                    am.isBluetoothScoOn = true
                    am.startBluetoothSco()
                } else if (preferredId != -1) {
                    // Explicit non-Bluetooth mic (e.g., Phone Mic or Wired)
                    am.stopBluetoothSco()
                    am.isBluetoothScoOn = false
                }
            }
        }
        refreshMics(context, preferredId)
    }

    @Suppress("DEPRECATION")
    fun releaseBluetoothScoIfUnused(context: Context) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                am.clearCommunicationDevice()
            } else if (am.isBluetoothScoOn) {
                am.stopBluetoothSco()
                am.isBluetoothScoOn = false
            }
        }
    }
}
