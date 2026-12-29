package com.budgetjars.budget_app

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
import java.util.Calendar
import java.util.TimeZone

/**
 * Shows the reminders that the app has listed, when they are due. The list is
 * kept here, so the app does not have to be open. Only the next one has an
 * alarm, and each alarm sets the one after it.
 */
object Reminders {
    private const val CHANNEL = "reminders"
    private const val LIST = "list"

    /** Takes a new list, after showing what was due in the old one. */
    fun replace(context: Context, items: List<Map<String, Any>>) {
        showDue(context)
        store(context, items.map { JSONObject(it) })
        setAlarm(context)
    }

    /** Called when an alarm goes off, and when the phone's clock starts or changes. */
    fun wake(context: Context) {
        showDue(context)
        setAlarm(context)
    }

    fun allowed(context: Context): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        createChannel(context)
        return manager.getNotificationChannel(CHANNEL).importance != NotificationManager.IMPORTANCE_NONE
    }

    fun exact(context: Context) = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
        context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

    private fun preferences(context: Context) =
        context.getSharedPreferences("reminders", Context.MODE_PRIVATE)

    private fun load(context: Context): List<JSONObject> {
        val list = JSONArray(preferences(context).getString(LIST, "[]"))
        return List(list.length()) { list.getJSONObject(it) }
    }

    private fun store(context: Context, items: List<JSONObject>) {
        preferences(context).edit().putString(LIST, JSONArray(items).toString()).commit()
    }

    /** The day and minute on the phone's clock, as a time in its zone of now. */
    private fun timeOf(item: JSONObject): Long {
        val date = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        date.timeInMillis = item.getLong("day") * 86_400_000L
        val minute = item.getInt("minute")
        val local = Calendar.getInstance()
        local.clear()
        local.set(
            date.get(Calendar.YEAR), date.get(Calendar.MONTH), date.get(Calendar.DAY_OF_MONTH),
            minute / 60, minute % 60
        )
        return local.timeInMillis
    }

    private fun showDue(context: Context) {
        val now = System.currentTimeMillis()
        val (due, later) = load(context).partition { timeOf(it) <= now }
        if (due.isEmpty()) return
        store(context, later)
        // After the phone was off for days, a repeat is shown once.
        due.sortedBy { timeOf(it) }.associateBy { it.getString("id") }.values.forEach { show(context, it) }
    }

    private fun show(context: Context, item: JSONObject) {
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            createChannel(context)
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        val text = item.getString("text")
        val notification = builder
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(0xFF137A8C.toInt())
            .setContentTitle(item.getString("title"))
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setWhen(timeOf(item))
            .setShowWhen(true)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        context.getSystemService(NotificationManager::class.java)
            .notify(item.getString("id"), 1, notification)
    }

    private fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_HIGH)
        )
    }

    private fun setAlarm(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = PendingIntent.getBroadcast(
            context, 0, Intent(context, ReminderReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val next = load(context).minOfOrNull { timeOf(it) } ?: return alarms.cancel(intent)
        try {
            if (exact(context)) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, intent)
                return
            }
        } catch (e: SecurityException) {
            // The permission was withdrawn just now.
        }
        // Android may show this one some minutes late.
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, intent)
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Reminders.wake(context)
}
