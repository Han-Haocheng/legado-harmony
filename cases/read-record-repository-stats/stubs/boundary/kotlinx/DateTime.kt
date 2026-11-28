package kotlinx.datetime

import java.time.ZoneId

/**
 * 边界桩：上游 kotlinx-datetime 的单点替身，日期换算走 JDK 的 java.time（真算，不造假）。
 * 上游 toDateString 只用到 Instant.fromEpochMilliseconds(...).toLocalDateTime(TimeZone.currentSystemDefault()).date.toString()。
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
    override fun toString(): String = "$year-${pad(month, 2)}-${pad(day, 2)}"

    private fun pad(value: Int, width: Int): String = value.toString().padStart(width, '0')
}

class LocalDateTime(val date: LocalDate)

fun Instant.toLocalDateTime(timeZone: TimeZone): LocalDateTime {
    val local = java.time.Instant.ofEpochMilli(epochMilliseconds).atZone(ZoneId.of(timeZone.id)).toLocalDate()
    return LocalDateTime(LocalDate(local.year, local.monthValue, local.dayOfMonth))
}
