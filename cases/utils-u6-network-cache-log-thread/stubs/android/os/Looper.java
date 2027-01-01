package android.os;

/** 最小替身（stub）：主 Looper 的线程由 mainThread 控制（isMainThread 读 mainLooper.thread）。 */
public class Looper {
    public static Thread mainThread = Thread.currentThread();
    public static final Looper MAIN = new Looper();

    public static Looper getMainLooper() {
        return MAIN;
    }

    public Thread getThread() {
        return mainThread;
    }
}
