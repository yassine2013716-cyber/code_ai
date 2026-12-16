package com.example.ai_agent

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.InetAddress

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.ai_agent/system"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "diagnoseNetwork" -> {
                    Thread {
                        val report = performNetworkDiagnostics()
                        runOnUiThread { result.success(report) }
                    }.start()
                }
                "repairNetwork" -> {
                    val actionResult = triggerNetworkRepair()
                    result.success(actionResult)
                }
                "openWifiSettings" -> {
                    openSystemSettings(Settings.ACTION_WIFI_SETTINGS)
                    result.success(true)
                }
                "openNetworkSettings" -> {
                    openSystemSettings(Settings.ACTION_WIRELESS_SETTINGS)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun performNetworkDiagnostics(): Map<String, Any> {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        val activeNetwork = cm.activeNetwork
        val capabilities = cm.getNetworkCapabilities(activeNetwork)

        val isWifiEnabled = wifiManager.isWifiEnabled
        val hasInternetCapability = capabilities?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
        val isValidated = capabilities?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
        val transport = when {
            capabilities == null -> "لا يوجد اتصال"
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "Wi-Fi"
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "بيانات الهاتف"
            else -> "أخرى"
        }

        var dnsReachable = false
        var pingLatencyMs = -1L
        try {
            val start = System.currentTimeMillis()
            val address = InetAddress.getByName("8.8.8.8")
            dnsReachable = address.isReachable(2500)
            pingLatencyMs = System.currentTimeMillis() - start
        } catch (e: Exception) {
            dnsReachable = false
        }

        return mapOf(
            "wifiEnabled" to isWifiEnabled,
            "transport" to transport,
            "hasInternetCapability" to hasInternetCapability,
            "isValidated" to isValidated,
            "dnsReachable" to dnsReachable,
            "latencyMs" to pingLatencyMs
        )
    }

    private fun triggerNetworkRepair(): String {
        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val panelIntent = Intent(Settings.Panel.ACTION_INTERNET_CONNECTIVITY)
                panelIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(panelIntent)
                "تم فتح لوحة إصلاح الإنترنت السريعة للنظام لتحديث الاتصال وإعادة تشغيل Wi-Fi/البيانات."
            } else {
                @Suppress("DEPRECATION")
                wifiManager.isWifiEnabled = false
                Thread.sleep(1000)
                @Suppress("DEPRECATION")
                wifiManager.isWifiEnabled = true
                "تمت إعادة تشغيل وحدة Wi-Fi برمجيًا بنجاح."
            }
        } catch (e: Exception) {
            openSystemSettings(Settings.ACTION_WIRELESS_SETTINGS)
            "تم فتح إعدادات الشبكة لإتمام الإصلاح يدويًا."
        }
    }

    private fun openSystemSettings(action: String) {
        val intent = Intent(action)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }
}
