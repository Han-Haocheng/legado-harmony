package splitties.systemservices

import android.app.Notification
import probe.Probe

/** 边界替身：splitties.systemservices.notificationManager（notify/cancel 记录到 Probe）。 */
class StubNotificationManager {
    fun notify(id: Int, notification: Notification) {
        Probe.record("notify:" + id + "|" + Probe.snapshot(notification))
    }

    fun cancel(id: Int) {
        Probe.record("cancel:" + id)
    }
}

val notificationManager: StubNotificationManager = StubNotificationManager()
