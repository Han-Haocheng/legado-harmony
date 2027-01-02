package android.app;

/** 最小替身：android.app.Notification（data 指向 NotificationCompat.Builder 快照）。 */
public class Notification {
    public final Object data;

    public Notification(Object data) {
        this.data = data;
    }
}
