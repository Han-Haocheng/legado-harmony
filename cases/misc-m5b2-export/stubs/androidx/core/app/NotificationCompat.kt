package androidx.core.app

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import io.legado.app.R

/** 边界替身：NotificationCompat.Builder（字段与上游 Builder 调用面同名；build() 产出快照）。 */
class NotificationCompat {
    companion object {
        const val VISIBILITY_PUBLIC: Int = 1
    }

    class Builder(private val context: Context?, channelId: String) {
        private val state = Notification()

        init {
            state.channelId = channelId
        }

        fun setSmallIcon(icon: Int): Builder {
            state.smallIcon = iconName(icon)
            return this
        }

        fun setSubText(text: CharSequence?): Builder {
            state.subText = text?.toString() ?: ""
            return this
        }

        fun setVisibility(visibility: Int): Builder {
            state.visibility = visibility
            return this
        }

        fun setGroup(group: String?): Builder {
            state.group = group ?: ""
            return this
        }

        fun setGroupSummary(summary: Boolean): Builder {
            state.groupSummary = summary
            return this
        }

        fun setContentIntent(intent: PendingIntent?): Builder {
            state.contentIntent = intent?.toString() ?: ""
            return this
        }

        fun setContentText(text: CharSequence?): Builder {
            state.contentText = text?.toString() ?: ""
            return this
        }

        fun setDeleteIntent(intent: PendingIntent?): Builder {
            state.deleteIntent = intent?.toString() ?: ""
            return this
        }

        fun setOnlyAlertOnce(onlyAlertOnce: Boolean): Builder {
            state.onlyAlertOnce = onlyAlertOnce
            return this
        }

        fun setOngoing(ongoing: Boolean): Builder {
            state.ongoing = ongoing
            return this
        }

        fun addAction(icon: Int, title: CharSequence?, intent: PendingIntent?): Builder {
            state.actions.add(iconName(icon) + ":" + (title?.toString() ?: "") + ":" + (intent?.toString() ?: ""))
            return this
        }

        fun build(): Notification = Notification().copyFrom(state)

        private fun iconName(icon: Int): String {
            return when (icon) {
                R.drawable.ic_export -> "ic_export"
                R.drawable.ic_stop_black_24dp -> "ic_stop_black_24dp"
                else -> "#" + icon
            }
        }
    }
}
