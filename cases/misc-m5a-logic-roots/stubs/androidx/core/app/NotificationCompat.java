package androidx.core.app;

import android.app.Notification;
import android.content.Context;

/** 最小替身：androidx.core.app.NotificationCompat（Builder 字段逐项承载；Probe.snapshot 读数）。 */
public class NotificationCompat {
    public static final int VISIBILITY_PUBLIC = 1;

    public static class Builder {
        public final String channelId;
        public int smallIcon;
        public String contentTitle = "";
        public String contentText = "";
        public boolean onlyAlertOnce;
        public boolean ongoing;
        public int visibility;
        public boolean autoCancel;
        public Object contentIntent;
        public final java.util.List<String> actions = new java.util.ArrayList<>();
        public int progressMax;
        public int progress;
        public boolean indeterminate;

        public Builder(Context context, String channelId) {
            this.channelId = channelId;
        }

        public Builder setSmallIcon(int icon) {
            this.smallIcon = icon;
            return this;
        }

        public Builder setContentTitle(CharSequence title) {
            this.contentTitle = title == null ? "" : title.toString();
            return this;
        }

        public Builder setContentText(CharSequence text) {
            this.contentText = text == null ? "" : text.toString();
            return this;
        }

        public Builder setContentIntent(Object intent) {
            this.contentIntent = intent;
            return this;
        }

        public Builder setOnlyAlertOnce(boolean value) {
            this.onlyAlertOnce = value;
            return this;
        }

        public Builder setOngoing(boolean value) {
            this.ongoing = value;
            return this;
        }

        public Builder setVisibility(int value) {
            this.visibility = value;
            return this;
        }

        public Builder addAction(int icon, CharSequence title, Object intent) {
            String marker = intent == null ? "" : intent.toString();
            this.actions.add(String.valueOf(title) + "@" + marker);
            return this;
        }

        public Builder clearActions() {
            this.actions.clear();
            return this;
        }

        public Builder setProgress(int max, int progress, boolean indeterminate) {
            this.progressMax = max;
            this.progress = progress;
            this.indeterminate = indeterminate;
            return this;
        }

        public Builder setAutoCancel(boolean value) {
            this.autoCancel = value;
            return this;
        }

        public Notification build() {
            return new Notification(this);
        }
    }
}
