package probe;

import android.app.Notification;
import androidx.core.app.NotificationCompat;
import io.legado.app.R;
import java.io.ByteArrayOutputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/** 观测记录器：所有平台替身把可观测副作用写进 events，harness 逐场景输出。 */
public final class Probe {
    public static final List<String> events = new ArrayList<>();
    public static String httpResponse = "";
    public static String uriText = "";
    public static String lastWritten = "";
    public static boolean refuseOutputStream = false;
    private static final Map<Integer, String> strings = new HashMap<>();

    private Probe() {
    }

    public static void reset() {
        events.clear();
        httpResponse = "";
        uriText = "";
        lastWritten = "";
        refuseOutputStream = false;
        strings.clear();
        strings.put(R.string.check_book_source, "Check book sources");
        strings.put(R.string.cancel, "Cancel");
        strings.put(R.string.progress_show, "%s Progress %d/%d");
        strings.put(R.string.service_starting, "Starting service");
        strings.put(R.string.book_source_check_completed, "Check completed: %d succeeded, %d failed");
        strings.put(R.string.book_source_check_cancelled, "Check stopped: %d succeeded, %d failed, %d cancelled");
        strings.put(R.string.no_books_dir, "There is no book save location set!");
    }

    public static void record(String text) {
        events.add(text);
    }

    public static String getString(int id, Object... args) {
        String fmt = strings.get(id);
        if (fmt == null) {
            fmt = "#" + id;
        }
        if (args == null || args.length == 0) {
            return fmt;
        }
        return String.format(Locale.ROOT, fmt, args);
    }

    private static String iconName(int id) {
        if (id == R.drawable.ic_network_check) {
            return "ic_network_check";
        }
        if (id == R.drawable.ic_stop_black_24dp) {
            return "ic_stop_black_24dp";
        }
        return "#" + id;
    }

    public static String snapshot(Notification notification) {
        NotificationCompat.Builder b = (NotificationCompat.Builder) notification.data;
        String actions = String.join("|", b.actions);
        String intent = b.contentIntent == null ? "" : b.contentIntent.toString();
        return "channel=" + b.channelId + ",icon=" + iconName(b.smallIcon)
            + ",title=" + b.contentTitle + ",text=" + b.contentText
            + ",progress=" + b.progress + "/" + b.progressMax + "/" + b.indeterminate
            + ",ongoing=" + b.ongoing + ",onlyAlertOnce=" + b.onlyAlertOnce
            + ",autoCancel=" + b.autoCancel + ",visibility=" + b.visibility
            + ",actions=" + actions + ",contentIntent=" + intent;
    }

    public static OutputStream openOutputStream(String uri) {
        record("outputStream.open:" + uri);
        if (refuseOutputStream) {
            return null;
        }
        final ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        return new OutputStream() {
            @Override
            public void write(int b) {
                buffer.write(b);
            }

            @Override
            public void write(byte[] b, int off, int len) {
                buffer.write(b, off, len);
            }

            @Override
            public void close() {
                try {
                    lastWritten = buffer.toString("UTF-8");
                } catch (Exception e) {
                    lastWritten = "";
                }
                record("outputStream.close");
            }
        };
    }
}
