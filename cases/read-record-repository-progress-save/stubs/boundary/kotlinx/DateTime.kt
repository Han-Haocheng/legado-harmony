package kotlinx.datetime

/**
 * 边界替身：真实 kotlinx-datetime 是跨平台时间库（平台面）。save 路径只用到一句：
 * `Instant.fromEpochMilliseconds(ms).toLocalDateTime(TimeZone.currentSystemDefault()).date.toString()`，
 * 即「毫秒 -> 系统默认时区的本地日期字符串」。替身保留上游的「Instant + 扩展函数 toLocalDateTime + TimeZone +
 * LocalDate.toString」形状，用 java.time 实现同一语义（上游 L41-42 原样调用）。
 */
class Instant private constructor(val epochMilliseconds: Long) {
    companion object {
        fun fromEpochMilliseconds(epochMilliseconds: Long): Instant = Instant(epochMilliseconds)
    }
}

fun Instant.toLocalDateTime(timeZone: TimeZone): LocalDateTime {
    val zoned = java.time.Instant.ofEpochMilli(epochMilliseconds).atZone(java.time.ZoneId.of(timeZone.id))
    return LocalDateTime(LocalDate(zoned.year, zoned.monthValue, zoned.dayOfMonth))
}

class TimeZone private constructor(val id: String) {
    companion object {
        fun currentSystemDefault(): TimeZone = TimeZone(java.time.ZoneId.systemDefault().id)
    }
}

class LocalDate(private val year: Int, private val month: Int, private val day: Int) {
    override fun toString(): String = pad(year, 4) + "-" + pad(month, 2) + "-" + pad(day, 2)

    private fun pad(value: Int, width: Int): String {
        var text = value.toString()
        while (text.length < width) text = "0" + text
        return text
    }
}

class LocalDateTime(val date: LocalDate)
