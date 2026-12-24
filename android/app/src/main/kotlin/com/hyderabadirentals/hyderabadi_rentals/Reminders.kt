package com.hyderabadirentals.hyderabadi_rentals

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** Tells owners that a post ends soon, also while the app is closed. */
class Reminders : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            SHOW -> show(context, intent.getIntExtra("n", 0), intent.getStringExtra("text") ?: return)
            // The phone forgets alarms when it restarts or the app is updated.
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> arm(context)
        }
    }

    companion object {
        private const val SHOW = "com.hyderabadirentals.REMIND"
        private const val MOST = 40
        private fun kept(c: Context) = c.getSharedPreferences("reminders", Context.MODE_PRIVATE)

        fun set(c: Context, all: List<Map<String, Any>>) {
            val list = JSONArray()
            all.take(MOST).forEach { list.put(JSONObject().put("at", (it["at"] as Number).toLong()).put("text", it["text"] as String)) }
            kept(c).edit().putString("all", list.toString()).apply()
            arm(c)
        }

        private fun arm(c: Context) {
            val alarms = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val list = JSONArray(kept(c).getString("all", "[]"))
            for (n in 0 until MOST) {
                val r = list.optJSONObject(n)
                val i = Intent(c, Reminders::class.java).setAction(SHOW).putExtra("n", n).putExtra("text", r?.getString("text") ?: "")
                val p = PendingIntent.getBroadcast(c, n, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                alarms.cancel(p)
                if (r != null && r.getLong("at") > System.currentTimeMillis()) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, r.getLong("at"), p)
            }
        }

        private fun show(c: Context, n: Int, text: String) {
            val m = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val b = if (Build.VERSION.SDK_INT >= 26) {
                m.createNotificationChannel(NotificationChannel("posts", "Post reminders", NotificationManager.IMPORTANCE_DEFAULT))
                Notification.Builder(c, "posts")
            } else @Suppress("DEPRECATION") Notification.Builder(c)
            val open = PendingIntent.getActivity(c, 0, c.packageManager.getLaunchIntentForPackage(c.packageName), PendingIntent.FLAG_IMMUTABLE)
            m.notify(1000 + n, b.setSmallIcon(R.drawable.ic_note).setContentTitle("Your post").setContentText(text).setStyle(Notification.BigTextStyle().bigText(text)).setContentIntent(open).setAutoCancel(true).build())
        }
    }
}
