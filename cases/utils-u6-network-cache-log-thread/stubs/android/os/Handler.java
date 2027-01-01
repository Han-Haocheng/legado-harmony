package android.os;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;

/**
 * 最小替身（stub）：主线程 Handler 队列 + 虚拟时钟（due = SystemClock.uptimeMillis() + delay）。
 * 与 runtime 的 FakeMainHandler 同构：postDelayed 追加条目、removeCallbacks 移除同一 runnable 全部条目、
 * drainDue 按 (due, seq) 升序执行所有到期任务。
 */
public class Handler {
    /** Handler.Callback 最小载体（HandlerUtils 反射构造时只取 Class 对象）。 */
    public interface Callback {
    }

    public static class Entry {
        public final Runnable runnable;
        public final long due;
        public final long seq;
        public Entry(Runnable runnable, long due, long seq) {
            this.runnable = runnable;
            this.due = due;
            this.seq = seq;
        }
    }

    public static final List<Entry> queue = new ArrayList<>();
    public static long seqCounter = 0;

    public Handler(Looper looper) {
    }

    public static Handler createAsync(Looper looper) {
        return new Handler(looper);
    }

    public boolean post(Runnable r) {
        return postDelayed(r, 0L);
    }

    public boolean postDelayed(Runnable r, long delayMillis) {
        queue.add(new Entry(r, SystemClock.uptimeMillis() + delayMillis, seqCounter++));
        return true;
    }

    public void removeCallbacks(Runnable r) {
        Iterator<Entry> it = queue.iterator();
        while (it.hasNext()) {
            if (it.next().runnable == r) {
                it.remove();
            }
        }
    }

    public static void clearQueue() {
        queue.clear();
        seqCounter = 0;
    }

    public static int pendingCount() {
        return queue.size();
    }

    public static void drainDue() {
        int guard = 0;
        while (guard++ < 1000) {
            Entry best = null;
            for (Entry e : queue) {
                if (e.due > SystemClock.uptimeMillis()) {
                    continue;
                }
                if (best == null || e.due < best.due || (e.due == best.due && e.seq < best.seq)) {
                    best = e;
                }
            }
            if (best == null) {
                break;
            }
            queue.remove(best);
            best.runnable.run();
        }
    }
}
