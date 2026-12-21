package com.bilaquyud.vpn

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "bilaquyud/native"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openVpnSettings" -> result.success(openVpnSettings())
                    "requestNotifications" -> {
                        requestNotifications()
                        result.success(true)
                    }
                    "requestLocation" -> {
                        requestLocation()
                        result.success(true)
                    }
                    "openUrl" -> result.success(openUrl(call))
                    "getWifiInfo" -> result.success(wifiInfo())
                    else -> result.notImplemented()
                }
            }
    }

    // ------------------------------------------------------------------ VPN

    private fun openVpnSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_VPN_SETTINGS)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: Exception) {
            try {
                startActivity(
                    Intent(Settings.ACTION_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                true
            } catch (inner: Exception) {
                false
            }
        }
    }

    // ----------------------------------------------------------- permissions

    private fun granted(perm: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return checkSelfPermission(perm) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestNotifications() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !granted("android.permission.POST_NOTIFICATIONS")
        ) {
            try {
                requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 101)
            } catch (_: Exception) {
            }
        }
    }

    private fun requestLocation() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val perms = mutableListOf<String>()
        if (!granted("android.permission.ACCESS_FINE_LOCATION")) {
            perms.add("android.permission.ACCESS_FINE_LOCATION")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !granted("android.permission.NEARBY_WIFI_DEVICES")
        ) {
            perms.add("android.permission.NEARBY_WIFI_DEVICES")
        }
        if (perms.isNotEmpty()) {
            try {
                requestPermissions(perms.toTypedArray(), 102)
            } catch (_: Exception) {
            }
        }
    }

    // ------------------------------------------------------------------ URL

    private fun openUrl(call: MethodCall): Boolean {
        val url = call.argument<String>("url") ?: return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    // ------------------------------------------------------------- WiFi info

    private fun intToIp(value: Int): String {
        if (value == 0) return ""
        return ((value and 0xFF).toString() + "." +
            ((value shr 8) and 0xFF) + "." +
            ((value shr 16) and 0xFF) + "." +
            ((value shr 24) and 0xFF))
    }

    /**
     * عنوان البوابة (Gateway) — WifiInfo.getGateway() انحذف من SDK 34/35،
     * فمنقرأه من LinkProperties (الطريقة الرسمية الحالية) وبنرجع لـ DhcpInfo كخطة بديلة.
     */
    private fun gatewayAddress(): String {
        try {
            val cm = applicationContext.getSystemService(CONNECTIVITY_SERVICE)
                as android.net.ConnectivityManager
            val network = cm.activeNetwork
            if (network != null) {
                val props = cm.getLinkProperties(network)
                if (props != null) {
                    for (route in props.routes) {
                        if (!route.isDefaultRoute) continue
                        val addr = route.gateway ?: continue
                        if (addr is java.net.Inet4Address) {
                            val host = addr.hostAddress
                            if (!host.isNullOrEmpty()) return host
                        }
                    }
                }
            }
        } catch (_: Exception) {
        }
        try {
            val wm = applicationContext.getSystemService(WIFI_SERVICE) as WifiManager
            @Suppress("DEPRECATION")
            val dhcp = wm.dhcpInfo
            if (dhcp != null) {
                val ip = intToIp(dhcp.gateway)
                if (ip.isNotEmpty()) return ip
            }
        } catch (_: Exception) {
        }
        return ""
    }

    @Suppress("DEPRECATION")
    private fun wifiInfo(): Map<String, String> {
        val map = HashMap<String, String>()
        try {
            val wm = applicationContext.getSystemService(WIFI_SERVICE) as WifiManager
            try {
                val info = wm.connectionInfo
                map["ssid"] = (info.ssid ?: "").replace("\"", "")
                map["bssid"] = info.bssid ?: ""
                map["ip"] = intToIp(info.ipAddress)
                map["gateway"] = gatewayAddress()
            } catch (_: Exception) {
            }
            try {
                if (granted("android.permission.ACCESS_FINE_LOCATION")) {
                    val scan = wm.scanResults ?: emptyList()
                    map["visible"] = scan.size.toString()
                }
            } catch (_: Exception) {
            }
        } catch (e: Exception) {
            map["error"] = e.message ?: "wifi"
        }
        return map
    }
}
