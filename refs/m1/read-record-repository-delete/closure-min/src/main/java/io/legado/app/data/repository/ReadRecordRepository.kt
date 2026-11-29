package io.legado.app.data.repository

import io.legado.app.data.AppDatabase
import io.legado.app.data.dao.ReadRecordDao
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.data.entities.readRecord.ReadRecordTimeTotals
import io.legado.app.data.entities.readRecord.CONTINUOUS_READ_SESSION_GAP_MILLIS
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import java.time.LocalDate
import java.time.ZoneId

// 本文件由 cases/read-record-repository-delete/prepare.mjs 生成。
// 内容 = 上游 ReadRecordRepository.kt 的 delete 方法族（9 个方法块）逐字节切片，未重写任何一行上游代码；
// 未包含的方法族见 case README「未覆盖」。

class ReadRecordRepository(
    private val dao: ReadRecordDao,
    private val database: AppDatabase,
) {
    private fun Long.toDateString(): String =
        Instant.fromEpochMilliseconds(this).toLocalDateTime(TimeZone.currentSystemDefault()).date.toString()

    /** 将跨自然日的阅读会话按本地时区午夜拆分，时间线仍保留原始整段会话。 */
    private fun ReadRecordSession.durationByDate(): Map<String, Long> {
        if (endTime <= startTime) return emptyMap()
        val zone = ZoneId.systemDefault()
        var cursor = startTime
        val result = linkedMapOf<String, Long>()
        while (cursor < endTime) {
            val date = java.time.Instant.ofEpochMilli(cursor).atZone(zone).toLocalDate()
            val nextMidnight = date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
            val segmentEnd = minOf(endTime, nextMidnight)
            result[date.toString()] = (result[date.toString()] ?: 0L) + (segmentEnd - cursor)
            cursor = segmentEnd
        }
        return result
    }

    private fun List<ReadRecordSession>.durationByDate(): Map<String, Long> =
        flatMap { session -> session.durationByDate().entries }
            .groupingBy { it.key }
            .fold(0L) { total, entry -> total + entry.value }

    private fun List<ReadRecordSession>.wordsByStartDate(): Map<String, Long> =
        groupBy { it.startTime.toDateString() }
            .mapValues { (_, sessions) -> sessions.sumOf { it.words } }

    private fun ReadRecordSession.boundsOnDate(date: String): Pair<Long, Long>? {
        val zone = ZoneId.systemDefault()
        val dayStart = LocalDate.parse(date).atStartOfDay(zone).toInstant().toEpochMilli()
        val dayEnd = LocalDate.parse(date).plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        val segmentStart = maxOf(startTime, dayStart)
        val segmentEnd = minOf(endTime, dayEnd)
        return if (segmentStart < segmentEnd) segmentStart to segmentEnd else null
    }

    suspend fun deleteDetail(detail: ReadRecordDetail): Boolean {
        return database.withTransaction {
            val existed = dao.allDetail.any {
                it.bookName == detail.bookName && it.bookAuthor == detail.bookAuthor && it.date == detail.date
            }
            // 聚合详情代表所有设备同一天的阅读，删除时必须同步删除底层阅读时段记录。
            val affectedDevices = dao.allSession.asSequence()
                .filter {
                    it.bookName == detail.bookName &&
                        it.bookAuthor == detail.bookAuthor &&
                        it.startTime.toDateString() == detail.date
                }
                .mapTo(linkedSetOf()) { it.deviceId }
                .apply { addAll(dao.getReadRecordsByName(detail.bookName, detail.bookAuthor).map { it.deviceId }) }
            // 汇总记录可能包含没有时段明细的旧版历史时长。删除前先扣除所有现存
            // 时段，只保留这部分真正的历史时长；新版本纯由时段产生的记录应被删除。
            val legacyReadTimes = affectedDevices.associateWith { deviceId ->
                val record = dao.getReadRecord(deviceId, detail.bookName, detail.bookAuthor)
                val sessionTime = dao.getSessionsByBook(deviceId, detail.bookName, detail.bookAuthor)
                    .sumOf { it.endTime - it.startTime }
                ((record?.readTime ?: 0L) - sessionTime).coerceAtLeast(0L)
            }
            dao.deleteDetailByNameAndDate(detail.bookName, detail.bookAuthor, detail.date)
            affectedDevices.forEach { deviceId ->
                dao.deleteSessionsByBookAndDate(deviceId, detail.bookName, detail.bookAuthor, detail.date)
                updateReadRecordTotal(
                    deviceId,
                    detail.bookName,
                    detail.bookAuthor,
                    legacyReadTimes[deviceId] ?: 0L,
                )
            }
            existed
        }
    }

    suspend fun deleteSession(requestedSession: ReadRecordSession): Boolean {
        return database.withTransaction {
            // 时间线展示项可能经过合并或跨设备聚合，优先使用 Room 行 ID 定位真实记录，
            // 避免使用展示层的结束时间反查不到底层会话。
            val session = if (requestedSession.id > 0L) {
                dao.allSession.firstOrNull { it.id == requestedSession.id }
            } else {
                dao.allSession.firstOrNull {
                    it.bookName == requestedSession.bookName &&
                        it.bookAuthor == requestedSession.bookAuthor &&
                        it.startTime == requestedSession.startTime &&
                        it.endTime == requestedSession.endTime &&
                        it.words == requestedSession.words
                }
            } ?: return@withTransaction false
            val sessionGroup = dao.allSession
                .asSequence()
                .filter {
                    it.bookName == session.bookName &&
                        it.bookAuthor == session.bookAuthor &&
                        it.startTime.toDateString() == session.startTime.toDateString()
                }
                .sortedBy { it.startTime }
                .toList()
                .let { sessions ->
                    val groups = sessions.fold(mutableListOf<MutableList<ReadRecordSession>>()) { groups, current ->
                        val previous = groups.lastOrNull()?.lastOrNull()
                        if (previous != null && current.startTime - previous.endTime <= CONTINUOUS_READ_SESSION_GAP_MILLIS) {
                            groups.last().add(current)
                        } else {
                            groups.add(mutableListOf(current))
                        }
                        groups
                    }
                    groups.firstOrNull { group -> group.any { it.id == session.id } }
                        ?: groups.firstOrNull { group ->
                            group.any {
                                it.startTime == session.startTime &&
                                    it.endTime == session.endTime &&
                                    it.words == session.words
                            }
                        }
                        .orEmpty()
                }
            val affectedDevices = sessionGroup.mapTo(linkedSetOf()) { it.deviceId }
            val legacyReadTimes = affectedDevices.associateWith { deviceId ->
                val record = dao.getReadRecord(deviceId, session.bookName, session.bookAuthor)
                val sessionTime = dao.getSessionsByBook(deviceId, session.bookName, session.bookAuthor)
                    .sumOf { it.endTime - it.startTime }
                ((record?.readTime ?: 0L) - sessionTime).coerceAtLeast(0L)
            }
            val detailsBeforeDelete = affectedDevices.associateWith { deviceId ->
                dao.getDetailsByBook(deviceId, session.bookName, session.bookAuthor)
            }
            val sessionsBeforeDelete = affectedDevices.associateWith { deviceId ->
                dao.getSessionsByBook(deviceId, session.bookName, session.bookAuthor)
            }
            sessionGroup.forEach { dao.deleteSession(it) }
            affectedDevices.forEach { deviceId ->
                    rebuildDetailsAfterSessionMutation(
                        deviceId,
                        session.bookName,
                        session.bookAuthor,
                        sessionsBeforeDelete[deviceId].orEmpty(),
                        detailsBeforeDelete[deviceId].orEmpty(),
                    )
                    updateReadRecordTotal(
                        deviceId,
                        session.bookName,
                        session.bookAuthor,
                        legacyReadTimes[deviceId] ?: 0L,
                    )
                }
            sessionGroup.isNotEmpty()
        }
    }

    private suspend fun rebuildDetailsAfterSessionMutation(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        oldSessions: List<ReadRecordSession>,
        oldDetails: List<ReadRecordDetail>,
    ) {
        val newSessions = dao.getSessionsByBook(deviceId, bookName, bookAuthor)
        val oldDurations = oldSessions.durationByDate()
        val newDurations = newSessions.durationByDate()
        val oldWords = oldSessions.wordsByStartDate()
        val newWords = newSessions.wordsByStartDate()
        val detailsByDate = oldDetails.associateBy { it.date }
        val dates = (oldDurations.keys + newDurations.keys + oldDetails.map { it.date }).toSet()
        dates.forEach { date ->
            val oldDetail = detailsByDate[date]
            val legacyTime = ((oldDetail?.readTime ?: 0L) - (oldDurations[date] ?: 0L)).coerceAtLeast(0L)
            val legacyWords = ((oldDetail?.readWords ?: 0L) - (oldWords[date] ?: 0L)).coerceAtLeast(0L)
            val readTime = legacyTime + (newDurations[date] ?: 0L)
            val readWords = legacyWords + (newWords[date] ?: 0L)
            if (readTime <= 0L && readWords <= 0L) {
                oldDetail?.let { dao.deleteDetail(it) }
            } else {
                val dayBounds = newSessions.mapNotNull { it.boundsOnDate(date) }
                dao.insertDetail((oldDetail ?: ReadRecordDetail(deviceId, bookName, bookAuthor, date)).copy(
                    readTime = readTime,
                    readWords = readWords,
                    firstReadTime = dayBounds.minOfOrNull { it.first } ?: oldDetail?.firstReadTime ?: 0L,
                    lastReadTime = dayBounds.maxOfOrNull { it.second } ?: oldDetail?.lastReadTime ?: 0L,
                ))
            }
        }
    }

    private suspend fun updateReadRecordTotal(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        legacyReadTime: Long = 0L,
    ) {
        val allRemainingSessions = dao.getSessionsByBook(deviceId, bookName, bookAuthor)
        val existingRecord = dao.getReadRecord(deviceId, bookName, bookAuthor)
        val sessionTime = allRemainingSessions.sumOf { it.endTime - it.startTime }

        if (allRemainingSessions.isEmpty() && legacyReadTime <= 0L) {
            existingRecord?.let { dao.deleteReadRecord(it) }
        } else {
            val totalTime = ReadRecordTimeTotals.total(sessionTime, legacyReadTime)
            val lastRead = allRemainingSessions.maxOfOrNull { it.endTime } ?: existingRecord?.lastRead ?: 0L

            if (existingRecord == null) {
                dao.insert(
                    ReadRecord(
                        deviceId = deviceId,
                        bookName = bookName,
                        bookAuthor = bookAuthor,
                        readTime = totalTime,
                        lastRead = lastRead,
                    )
                )
            } else {
                dao.update(
                    existingRecord.copy(
                        readTime = totalTime,
                        lastRead = lastRead
                    )
                )
            }
        }
    }

}
