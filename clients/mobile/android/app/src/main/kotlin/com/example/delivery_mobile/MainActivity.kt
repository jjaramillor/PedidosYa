package com.example.delivery_mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.Manifest
import android.os.Build
import android.content.pm.PackageManager
import android.app.NotificationManager
import androidx.core.app.NotificationManagerCompat

class MainActivity: FlutterActivity() {
    private var notificationResult: MethodChannel.Result? = null
    private fun notificationsEnabled(): Boolean {
        if (!NotificationManagerCompat.from(this).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = getSystemService(NotificationManager::class.java).getNotificationChannel("geolocator_channel_01")
            if (channel?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }
        return true
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "delivery/tracking").setMethodCallHandler { call, result ->
            if (call.method != "ensureNotifications") {
                result.notImplemented()
            } else if (Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                result.success(notificationsEnabled())
            } else if (notificationResult != null) {
                result.error("permission_pending", "Hay una solicitud de permiso en curso.", null)
            } else {
                notificationResult = result
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7104)
            }
        }
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7104) {
            notificationResult?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED && notificationsEnabled())
            notificationResult = null
        }
    }
    override fun onDestroy() {
        notificationResult?.error("activity_closed", "Se cerró la solicitud de permiso.", null)
        notificationResult = null
        super.onDestroy()
    }
}
