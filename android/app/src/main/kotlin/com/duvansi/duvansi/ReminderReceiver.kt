package com.duvansi.duvansi

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.util.Calendar

class ReminderReceiver : BroadcastReceiver() {
    companion object {
        const val CHANNEL_ID = "ricap_daily_reminder_v2"

        fun ensureChannel(context: Context): NotificationManager {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Nhắc chụp hằng ngày",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Nhắc lưu ít nhất 1 khoảnh khắc mỗi ngày trên Rì Cáp"
                    enableVibration(true)
                    enableLights(true)
                }
                manager.createNotificationChannel(channel)
            }
            return manager
        }

        fun showNotification(
            context: Context,
            notifId: Int,
            title: String,
            body: String,
        ) {
            val manager = ensureChannel(context)
            val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
            val pending = PendingIntent.getActivity(
                context,
                notifId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                android.app.Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                android.app.Notification.Builder(context)
            }

            builder
                .setSmallIcon(context.applicationInfo.icon)
                .setContentTitle(title)
                .setContentText(body)
                .setContentIntent(pending)
                .setAutoCancel(true)

            manager.notify(notifId, builder.build())
        }

        fun scheduleSingleExact(
            context: Context,
            requestCode: Int,
            hour: Int,
            minute: Int,
            body: String,
            skipToday: Boolean,
        ) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, ReminderReceiver::class.java).apply {
                putExtra("notifId", requestCode)
                putExtra("hour", hour)
                putExtra("minute", minute)
                putExtra("title", "Rì Cáp")
                putExtra("body", body)
            }
            val pi = PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val cal = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (skipToday || timeInMillis <= System.currentTimeMillis() + 5000L) {
                    add(Calendar.DAY_OF_YEAR, 1)
                }
            }
            val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
            try {
                if (canExact) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
                }
            } catch (_: SecurityException) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
            }
        }

        fun cancelAlarm(context: Context, requestCode: Int) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, ReminderReceiver::class.java)
            val pi = PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pi != null) am.cancel(pi)
        }

        fun rescheduleFromDisk(context: Context, skipToday: Boolean) {
            val file = File(context.filesDir, "vault/meta/journal_state.json")
            if (!file.exists()) return
            try {
                val root = JSONObject(file.readText())
                val settings = root.optJSONObject("settings") ?: return
                val reminders = settings.optJSONArray("reminders") ?: return
                for (code in 20270..20299) {
                    cancelAlarm(context, code)
                }
                val limit = minOf(reminders.length(), 20)
                for (i in 0 until limit) {
                    val r = reminders.optJSONObject(i) ?: continue
                    if (!r.optBoolean("enabled", true)) continue
                    val hour = r.optInt("hour", 20)
                    val minute = r.optInt("minute", 0)
                    val message = r.optString("message", "Lưu 1 khoảnh khắc hôm nay nhé.")
                    scheduleSingleExact(
                        context = context,
                        requestCode = 20271 + i,
                        hour = hour,
                        minute = minute,
                        body = message,
                        skipToday = skipToday,
                    )
                }
            } catch (_: Exception) {
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action == Intent.ACTION_BOOT_COMPLETED || action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            rescheduleFromDisk(context, skipToday = false)
            return
        }

        val notifId = intent.getIntExtra("notifId", 20271)
        val title = intent.getStringExtra("title") ?: "Rì Cáp"
        val body = intent.getStringExtra("body") ?: "Hôm nay bạn chưa lưu khoảnh khắc nào."
        val hour = intent.getIntExtra("hour", 20)
        val minute = intent.getIntExtra("minute", 0)

        showNotification(context, notifId, title, body)

        // Immediately schedule tomorrow's exact alarm so daily reminders never drift or stop!
        scheduleSingleExact(
            context = context,
            requestCode = notifId,
            hour = hour,
            minute = minute,
            body = body,
            skipToday = true,
        )
    }
}
