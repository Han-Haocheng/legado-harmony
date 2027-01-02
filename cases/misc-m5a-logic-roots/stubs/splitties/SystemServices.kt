package splitties.systemservices

import android.app.Notification
import android.os.PowerManager
import probe.Probe

/** 边界替身：splitties.systemservices.notificationManager / powerManager（通知与唤醒锁记录到 Probe）。 */
class StubNotificationManager {
    fun notify(id: Int, notification: Notification) {
        Probe.record("notify:" + id + "|" + Probe.snapshot(notification))
    }

    fun cancel(id: Int) {
        Probe.record("cancel:" + id)
    }
}

val notificationManager: StubNotificationManager = StubNotificationManager()

val powerManager: PowerManager = PowerManager()
