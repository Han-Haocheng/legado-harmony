package io.legado.app.data.repository

import io.legado.app.data.AppDatabase
import io.legado.app.data.dao.ReadRecordDao
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordAliasAction
import io.legado.app.data.entities.readRecord.ReadRecordAliasDecision
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordIdentity
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.data.entities.readRecord.ReadRecordTimeTotals
import io.legado.app.data.local.preferences.LocalPreferencesKeys
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.max
import kotlin.math.min

// 本文件由 cases/read-record-repository-progress-save/prepare.mjs 生成。
// 内容 = 上游 ReadRecordRepository.kt 的 save 方法族（15 个方法块）逐字节切片，未重写任何一行上游代码；
// 类声明与 import 也逐字取自上游（prepare 已断言）。未包含的方法族见 case README「未覆盖」。

class ReadRecordRepository(
    private val dao: ReadRecordDao,
    private val database: AppDatabase,
    private val localPreferencesRepository: SettingsRepository,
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

    val readRecordEnabled: Flow<Boolean> =
        localPreferencesRepository.getPreference(LocalPreferencesKeys.ENABLE_READ_RECORD, true)

    /**
     * 保存一个完整的阅读时段记录.
     */
    suspend fun saveReadSession(newSession: ReadRecordSession) {
        if (!readRecordEnabled.first()) return
        if (newSession.endTime <= newSession.startTime) return
        // 单独为某本书关掉记录时，只跳过这本书的写入，其他书照常。
        if (newSession.bookUrl.isNotBlank() &&
            withContext(Dispatchers.IO) {
                database.bookDao.getBook(newSession.bookUrl)?.disableReadRecord == true
            }
        ) return
        val normalizedSession = newSession.copy(
            bookName = ReadRecordIdentity.bookName(newSession.bookName),
            bookAuthor = ReadRecordIdentity.author(newSession.bookAuthor),
        )
        database.withTransaction {
            // 旧版记录可能没有作者；打开同一本有作者的书后，将未知作者记录并入当前记录，
            // 避免第一次阅读时重新创建一条独立的阅读统计。
            // 用户曾明确选择「保留独立记录」时尊重该决定，不自动合并。
            if (normalizedSession.bookAuthor.isNotBlank() &&
                !hasKeepAliasDecision(normalizedSession.bookName, normalizedSession.bookAuthor)
            ) {
                val unknownAuthorRecord = dao.getReadRecord(
                    normalizedSession.deviceId,
                    normalizedSession.bookName,
                    ""
                )
                if (unknownAuthorRecord != null) {
                    mergeSingleReadRecordInto(
                        targetRecord = ReadRecord(
                            deviceId = normalizedSession.deviceId,
                            bookName = normalizedSession.bookName,
                            bookAuthor = normalizedSession.bookAuthor
                        ),
                        sourceRecord = unknownAuthorRecord
                    )
                }
            }
            val existingSession = dao.getSession(
                normalizedSession.deviceId,
                normalizedSession.bookName,
                normalizedSession.bookAuthor,
                normalizedSession.bookUrl,
                normalizedSession.startTime,
                normalizedSession.endTime,
                normalizedSession.words
            )
            if (existingSession != null) return@withTransaction

            val segmentDuration = normalizedSession.endTime - normalizedSession.startTime
            dao.insertSession(normalizedSession)
            normalizedSession.durationByDate().forEach { (date, duration) ->
                updateReadRecordDetail(
                    normalizedSession,
                    duration,
                    if (date == normalizedSession.startTime.toDateString()) normalizedSession.words else 0L,
                    date,
                )
            }
            updateReadRecord(normalizedSession, segmentDuration)
        }
    }

    /** 用户是否曾为当前书籍明确选择「保留独立记录」。 */
    private suspend fun hasKeepAliasDecision(bookName: String, bookAuthor: String): Boolean {
        val key = ReadRecordIdentity.key(bookName, bookAuthor)
        return localPreferencesRepository
            .getString(LocalPreferencesKeys.READ_RECORD_ALIAS_DECISIONS.name)
            .first()
            .split('\n')
            .mapNotNull { ReadRecordAliasDecision.decode(it, key) }
            .firstOrNull() == ReadRecordAliasAction.KEEP
    }

    private suspend fun updateReadRecord(session: ReadRecordSession, durationDelta: Long) {
        if (durationDelta <= 0) return
        val existingRecord = dao.getReadRecord(session.deviceId, session.bookName, session.bookAuthor)
        if (existingRecord != null) {
            dao.update(
                existingRecord.copy(
                    readTime = existingRecord.readTime + durationDelta,
                    lastRead = session.endTime
                )
            )
        } else {
            dao.insert(
                ReadRecord(
                    deviceId = session.deviceId,
                    bookName = session.bookName,
                    bookAuthor = session.bookAuthor,
                    readTime = durationDelta,
                    lastRead = session.endTime
                )
            )
        }
    }

    private suspend fun updateReadRecordDetail(
        session: ReadRecordSession,
        durationDelta: Long,
        wordsDelta: Long,
        dateString: String
    ) {
        if (durationDelta <= 0 && wordsDelta <= 0) return
        val (segmentStart, segmentEnd) = session.boundsOnDate(dateString) ?: return
        val existingDetail = dao.getDetail(
            session.deviceId,
            session.bookName,
            session.bookAuthor,
            dateString
        )
        if (existingDetail != null) {
            existingDetail.readTime += durationDelta
            existingDetail.readWords += wordsDelta
            existingDetail.firstReadTime = minPositive(existingDetail.firstReadTime, segmentStart)
            existingDetail.lastReadTime = max(existingDetail.lastReadTime, segmentEnd)
            dao.insertDetail(existingDetail)
        } else {
            dao.insertDetail(
                ReadRecordDetail(
                    deviceId = session.deviceId,
                    bookName = session.bookName,
                    bookAuthor = session.bookAuthor,
                    date = dateString,
                    readTime = durationDelta,
                    readWords = wordsDelta,
                    firstReadTime = segmentStart,
                    lastReadTime = segmentEnd
                )
            )
        }
    }

    private fun minPositive(left: Long, right: Long): Long = when {
        left <= 0L -> right
        right <= 0L -> left
        else -> min(left, right)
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

    private suspend fun mergeSingleReadRecordInto(targetRecord: ReadRecord, sourceRecord: ReadRecord) =
        mergeIndependentReadRecords(targetRecord, listOf(sourceRecord))

    private suspend fun mergeIndependentReadRecords(targetRecord: ReadRecord, sourceRecords: List<ReadRecord>): Boolean {
        val resolvedTarget = if (targetRecord.deviceId.isBlank()) {
            dao.getReadRecordsByName(targetRecord.bookName, targetRecord.bookAuthor).maxByOrNull { it.lastRead }
        } else {
            dao.getReadRecord(targetRecord.deviceId, targetRecord.bookName, targetRecord.bookAuthor)
        }
        val targetDeviceId = resolvedTarget?.deviceId ?: targetRecord.deviceId.ifBlank { sourceRecords.firstOrNull()?.deviceId ?: return false }
        val target = resolvedTarget ?: targetRecord.copy(deviceId = targetDeviceId, readTime = 0L)
        val sources = sourceRecords.mapNotNull { source ->
            dao.getReadRecord(source.deviceId, source.bookName, source.bookAuthor)
        }.distinctBy { Triple(it.deviceId, it.bookName, it.bookAuthor) }
            .filterNot { it.deviceId == targetDeviceId && it.bookName == target.bookName && it.bookAuthor == target.bookAuthor }
        if (sources.isEmpty()) return false

        val targetSessions = dao.getSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor)
        val targetDetails = dao.getDetailsByBook(targetDeviceId, target.bookName, target.bookAuthor)
        val sourceSessions = sources.associateWith { dao.getSessionsByBook(it.deviceId, it.bookName, it.bookAuthor) }
        val sourceDetails = sources.associateWith { dao.getDetailsByBook(it.deviceId, it.bookName, it.bookAuthor) }
        val targetLegacy = ReadRecordTimeTotals.legacy(target.readTime, targetSessions.sumOf { it.endTime - it.startTime })
        val sourceLegacy = sources.sumOf { source ->
            ReadRecordTimeTotals.legacy(source.readTime, sourceSessions.getValue(source).sumOf { it.endTime - it.startTime })
        }

        rebuildMergedDetails(target, targetDetails, targetSessions, sourceDetails, sourceSessions)
        sources.forEach { source ->
            sourceSessions.getValue(source).forEach { session ->
                dao.updateSession(session.copy(deviceId = targetDeviceId, bookName = target.bookName, bookAuthor = target.bookAuthor))
            }
            dao.deleteReadRecord(source)
        }
        dao.deleteDuplicateSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor)
        dao.insert(target.copy(lastRead = maxOf(target.lastRead, sources.maxOf { it.lastRead })))
        updateReadRecordTotal(targetDeviceId, target.bookName, target.bookAuthor, targetLegacy + sourceLegacy)
        return true
    }

    private suspend fun rebuildMergedDetails(
        target: ReadRecord,
        targetDetails: List<ReadRecordDetail>,
        targetSessions: List<ReadRecordSession>,
        sourceDetails: Map<ReadRecord, List<ReadRecordDetail>>,
        sourceSessions: Map<ReadRecord, List<ReadRecordSession>>,
    ) {
        val allDetails = targetDetails + sourceDetails.values.flatten()
        val originalSessions = targetSessions + sourceSessions.values.flatten()
        val sessionsByRecord = originalSessions.groupBy { Triple(it.deviceId, it.bookName, it.bookAuthor) }
        val durationsByRecord = sessionsByRecord.mapValues { it.value.durationByDate() }
        val wordsByRecord = sessionsByRecord.mapValues { it.value.wordsByStartDate() }
        val normalizedSessions = originalSessions
            .map { it.copy(deviceId = target.deviceId, bookName = target.bookName, bookAuthor = target.bookAuthor) }
            .distinctBy { listOf(it.bookName, it.bookAuthor, it.startTime, it.endTime, it.words) }
        val sessionsByDate = normalizedSessions
            .flatMap { session -> session.durationByDate().keys.map { it to session } }
            .groupBy({ it.first }, { it.second })
        val detailsByDate = allDetails.groupBy { it.date }
        dao.deleteDetailsByBook(target.deviceId, target.bookName, target.bookAuthor)
        sourceDetails.keys.forEach { dao.deleteDetailsByBook(it.deviceId, it.bookName, it.bookAuthor) }
        (sessionsByDate.keys + detailsByDate.keys).forEach { date ->
            val sessions = sessionsByDate[date].orEmpty()
            val details = detailsByDate[date].orEmpty()
            val legacyTime = details.sumOf { detail ->
                ReadRecordTimeTotals.legacy(detail.readTime, durationsByRecord[Triple(detail.deviceId, detail.bookName, detail.bookAuthor)]?.get(date) ?: 0L)
            }
            val legacyWords = details.sumOf { detail ->
                (detail.readWords - (wordsByRecord[Triple(detail.deviceId, detail.bookName, detail.bookAuthor)]?.get(date) ?: 0L)).coerceAtLeast(0L)
            }
            val sessionTime = sessions.sumOf { it.durationByDate()[date] ?: 0L }
            val sessionWords = sessions.filter { it.startTime.toDateString() == date }.sumOf { it.words }
            if (sessionTime + legacyTime > 0L || sessionWords + legacyWords > 0L) {
                dao.insertDetail(ReadRecordDetail(
                    deviceId = target.deviceId, bookName = target.bookName, bookAuthor = target.bookAuthor, date = date,
                    readTime = sessionTime + legacyTime, readWords = sessionWords + legacyWords,
                    firstReadTime = details.map { it.firstReadTime }.filter { it > 0L }.plus(sessions.map { it.startTime }.filter { it > 0L }).minOrNull() ?: 0L,
                    lastReadTime = maxOf(details.maxOfOrNull { it.lastReadTime } ?: 0L, sessions.maxOfOrNull { it.endTime } ?: 0L),
                ))
            }
        }
    }

}
