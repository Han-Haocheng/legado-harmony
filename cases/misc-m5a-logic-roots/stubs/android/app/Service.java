package android.app;

import android.content.Context;
import android.content.Intent;

/** 最小替身：android.app.Service（生命周期 + 前台通知/停止常量；记录到 Probe）。 */
public class Service extends Context {
    public static final int START_STICKY_COMPATIBILITY = 0;
    public static final int START_STICKY = 1;
    public static final int START_NOT_STICKY = 2;
    public static final int START_REDELIVER_INTENT = 3;
    public static final int STOP_FOREGROUND_REMOVE = 1;
    public static final int STOP_FOREGROUND_DETACH = 2;

    public void onCreate() {
    }

    public int onStartCommand(Intent intent, int flags, int startId) {
        return START_STICKY_COMPATIBILITY;
    }

    public void onDestroy() {
    }

    public void startForeground(int id, Notification notification) {
        probe.Probe.record("startForeground:" + id + "|" + probe.Probe.snapshot(notification));
    }

    public void stopForeground(int flags) {
        probe.Probe.record("stopForeground:" + flags);
    }

    public void stopSelf() {
        probe.Probe.record("stopSelf");
    }
}
