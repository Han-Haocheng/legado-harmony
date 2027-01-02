package android.os;

/** 最小替身：android.os.PowerManager（BookSourceCheckService 的 PARTIAL_WAKE_LOCK 唤醒锁）。 */
public class PowerManager {
    public static final int PARTIAL_WAKE_LOCK = 1;

    public WakeLock newWakeLock(int level, String tag) {
        return new WakeLock(tag);
    }

    public static class WakeLock {
        private final String tag;
        private boolean held = false;
        private boolean referenceCounted = true;

        WakeLock(String tag) {
            this.tag = tag;
        }

        public void setReferenceCounted(boolean value) {
            this.referenceCounted = value;
        }

        public void acquire() {
            held = true;
            probe.Probe.record("wakeLock.acquire:" + tag + ":ref=" + referenceCounted);
        }

        public void release() {
            held = false;
            probe.Probe.record("wakeLock.release:" + tag);
        }

        public boolean isHeld() {
            return held;
        }
    }
}
