package kotlinx.datetime

import java.time.ZoneId

/**
 * 边界桩：上游只用 kotlinx-datetime 做「毫秒时间戳 -> 本地日期字符串」。
 * 这里保留同名类型与方法签名，实现落在 JVM 时区（进程内固定 TZ=UTC，见 README「复现」）。
 */
class Instant private constructor(val epochMilliseconds: Long) {
    companion object {
        fun fromEpochMilliseconds(epochMilliseconds: Long): Instant = Instant(epochMilliseconds)
    }
}

class TimeZone private constructor(val id: String) {
    companion object {
        fun currentSystemDefault(): TimeZone = TimeZone(ZoneId.systemDefault().id)
    }
}

class LocalDate(val year: Int, val month: Int, val day: Int) {
    override fun toString(): String = "$year-" + pad(month) + "-" + pad(day)

    private fun pad(value: Int): String = if (value < 10) "0$value" else value.toString()
}

class LocalDateTime(val date: LocalDate)

fun Instant.toLocalDateTime(timeZone: TimeZone): LocalDateTime {
    val zoned = java.time.Instant.ofEpochMilli(epochMilliseconds).atZone(ZoneId.of(timeZone.id))
    return LocalDateTime(LocalDate(zoned.year, zoned.monthValue, zoned.dayOfMonth))
}
