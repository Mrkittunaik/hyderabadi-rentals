package com.hyderabadirentals.hyderabadi_rentals

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

/** Installs a downloaded update of this app. Android itself asks the person to confirm. */
class MainActivity : FlutterActivity() {
    private val done = "com.hyderabadirentals.UPDATE"
    private var channel: MethodChannel? = null
    private var listening = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    @Suppress("DEPRECATION")
                    val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                    if (ask != null) startActivity(ask)
                }
                PackageInstaller.STATUS_SUCCESS -> channel?.invokeMethod("installed", null)
                PackageInstaller.STATUS_FAILURE_ABORTED -> channel?.invokeMethod("cancelled", null)
                else -> channel?.invokeMethod("failed", intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, IntentFilter(done), Context.RECEIVER_NOT_EXPORTED)
        else @Suppress("UnspecifiedRegisterReceiverFlag") registerReceiver(receiver, IntentFilter(done))
        listening = true
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rentals/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "code" -> result.success(code())
                "remind" -> {
                    Reminders.set(applicationContext, call.arguments<List<Map<String, Any>>>() ?: emptyList())
                    result.success(null)
                }
                "front" -> {
                    PayReturn.home(this)
                    result.success(null)
                }
                "ask" -> {
                    if (Build.VERSION.SDK_INT >= 33) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 71)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rentals/update").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "folder" -> result.success(File(cacheDir, "update").apply { mkdirs() }.path)
                    "allowed" -> result.success(Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls())
                    "allow" -> {
                        if (Build.VERSION.SDK_INT >= 26) startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                        result.success(null)
                    }
                    "install" -> {
                        val file = File(call.argument<String>("path")!!)
                        val sha = call.argument<String>("sha256")!!
                        thread {
                            try {
                                if (!hash(file).equals(sha, true)) runOnUiThread { result.error("damaged", null, null) }
                                else {
                                    install(file)
                                    runOnUiThread { result.success(null) }
                                }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("failed", e.message, null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onDestroy() {
        if (listening) unregisterReceiver(receiver)
        listening = false
        super.onDestroy()
    }

    /** The same for this app on this phone, also after installing again. Scrambled, so the number itself stays here. */
    @SuppressLint("HardwareIds")
    private fun code(): String {
        val id = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: return ""
        return MessageDigest.getInstance("SHA-256").digest("rentals:$id".toByteArray()).joinToString("") { "%02x".format(it) }
    }

    private fun hash(file: File): String {
        val d = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { s ->
            val b = ByteArray(1 shl 16)
            while (true) {
                val n = s.read(b)
                if (n < 0) break
                d.update(b, 0, n)
            }
        }
        return d.digest().joinToString("") { "%02x".format(it) }
    }

    private fun install(file: File) {
        val installer = packageManager.packageInstaller
        // Leftovers of tries that were never finished.
        installer.mySessions.forEach { runCatching { installer.abandonSession(it.sessionId) } }
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(packageName)
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            session.openWrite("app", 0, file.length()).use { out ->
                file.inputStream().use { it.copyTo(out, 1 shl 16) }
                session.fsync(out)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            session.commit(PendingIntent.getBroadcast(this, id, Intent(done).setPackage(packageName), flags).intentSender)
        }
    }
}
