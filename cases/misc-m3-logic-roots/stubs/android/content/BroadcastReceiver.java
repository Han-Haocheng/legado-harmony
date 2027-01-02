package android.content;

/** 最小替身：android.content.BroadcastReceiver（只保留抽象 onReceive，可被 harness/new 子类覆盖）。 */
public abstract class BroadcastReceiver {
    public abstract void onReceive(Context context, Intent intent);
}
