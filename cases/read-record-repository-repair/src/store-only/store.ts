/**
 * read-record-repository-repair 切片的数据面 TS 移植。
 *
 * 逐块对应上游 ReadRecordRepository.kt 的闭包子集（L637-990 方法族 + L41-76 日期/时长工具），
 * 以及 6 个实体与 ReadRecordDao 的边界语义。时间一律按 UTC 整数运算（harness 把默认时区钉在 UTC），
 * 不使用 Date，保证与 Kotlin 侧 Instant/LocalDate 的拆分结果逐位相同。
 */

export interface ReadRecord {
    deviceId: string;
    bookName: string;
    bookAuthor: string;
    readTime: number;
    lastRead: number;
}

export interface ReadRecordDetail {
    deviceId: string;
    bookName: string;
    bookAuthor: string;
    date: string;
    readTime: number;
    readWords: number;
    firstReadTime: number;
    lastReadTime: number;
}

export interface ReadRecordSession {
    id: number;
    deviceId: string;
    bookName: string;
    bookAuthor: string;
    bookUrl: string;
    startTime: number;
    endTime: number;
    words: number;
}

export interface ReadRecordRepairReport {
    duplicateSessionCount: number;
    mergedCount: number;
    exceptionCount: number;
    normalizedRecordCount: number;
}

/* ---------------- 时间工具：上游 L41-76 ---------------- */

const DAY_MILLIS = 86_400_000;

function civilFromDays(dayIndex: number): [number, number, number] {
    const z = dayIndex + 719468;
    const era = Math.floor(z / 146097);
    const doe = z - era * 146097;
    const yoe = Math.floor((doe - Math.floor(doe / 1460) + Math.floor(doe / 36524) - Math.floor(doe / 146096)) / 365);
    const year = yoe + era * 400;
    const doy = doe - (365 * yoe + Math.floor(yoe / 4) - Math.floor(yoe / 100));
    const mp = Math.floor((5 * doy + 2) / 153);
    const day = doy - Math.floor((153 * mp + 2) / 5) + 1;
    const month = mp + (mp < 10 ? 3 : -9);
    return [year + (month <= 2 ? 1 : 0), month, day];
}

function daysFromCivil(year: number, month: number, day: number): number {
    const y = year - (month <= 2 ? 1 : 0);
    const era = Math.floor(y / 400);
    const yoe = y - era * 400;
    const mp = month + (month > 2 ? -3 : 9);
    const doy = Math.floor((153 * mp + 2) / 5) + day - 1;
    const doe = yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy;
    return era * 146097 + doe - 719468;
}

function pad2(value: number): string {
    return value < 10 ? "0" + value : "" + value;
}

function pad4(value: number): string {
    let out = "" + value;
    while (out.length < 4) out = "0" + out;
    return out;
}

/** 上游 L41-42：Long.toDateString()。 */
export function toDateString(epochMillis: number): string {
    const [year, month, day] = civilFromDays(Math.floor(epochMillis / DAY_MILLIS));
    return pad4(year) + "-" + pad2(month) + "-" + pad2(day);
}

function nextLocalMidnight(epochMillis: number): number {
    return (Math.floor(epochMillis / DAY_MILLIS) + 1) * DAY_MILLIS;
}

function dateStringToDayStart(date: string): number {
    const parts = date.split("-");
    return daysFromCivil(Number(parts[0]), Number(parts[1]), Number(parts[2])) * DAY_MILLIS;
}

/** 上游 L45-58：跨自然日拆分，返回保持插入序的日期→时长表。 */
export function sessionDurationByDate(session: ReadRecordSession): Map<string, number> {
    const result = new Map<string, number>();
    if (session.endTime <= session.startTime) return result;
    let cursor = session.startTime;
    while (cursor < session.endTime) {
        const date = toDateString(cursor);
        const segmentEnd = Math.min(session.endTime, nextLocalMidnight(cursor));
        result.set(date, (result.get(date) ?? 0) + (segmentEnd - cursor));
        cursor = segmentEnd;
    }
    return result;
}

/** 上游 L60-63：多会话按日期折叠。 */
export function durationByDate(sessions: ReadRecordSession[]): Map<string, number> {
    const result = new Map<string, number>();
    sessions.forEach((session) => {
        sessionDurationByDate(session).forEach((value, key) => {
            result.set(key, (result.get(key) ?? 0) + value);
        });
    });
    return result;
}

/** 上游 L65-67：按开始日期汇总字数。 */
export function wordsByStartDate(sessions: ReadRecordSession[]): Map<string, number> {
    const result = new Map<string, number>();
    sessions.forEach((session) => {
        const key = toDateString(session.startTime);
        result.set(key, (result.get(key) ?? 0) + session.words);
    });
    return result;
}

/** 上游 L69-76：单会话在某自然日内的有效区间。 */
export function boundsOnDate(session: ReadRecordSession, date: string): [number, number] | null {
    const dayStart = dateStringToDayStart(date);
    const dayEnd = dayStart + DAY_MILLIS;
    const segmentStart = Math.max(session.startTime, dayStart);
    const segmentEnd = Math.min(session.endTime, dayEnd);
    return segmentStart < segmentEnd ? [segmentStart, segmentEnd] : null;
}

/** 上游 L637-641。 */
export function minPositive(left: number, right: number): number {
    if (left <= 0) return right;
    if (right <= 0) return left;
    return Math.min(left, right);
}

/* ---------------- 实体工具 ---------------- */

const WHITESPACE = /[\p{Z}\s]+/gu;

/** ReadRecordIdentity.bookName / .author。 */
export function normalizeIdentity(value: string): string {
    return value.replace(WHITESPACE, " ").trim();
}

export function identityKey(bookName: string, bookAuthor: string): string {
    return normalizeIdentity(bookName) + "\u0000" + normalizeIdentity(bookAuthor);
}

/** ReadRecordTimeTotals。 */
export function legacyTime(readTime: number, sessionTime: number): number {
    return Math.max(readTime - sessionTime, 0);
}

export function totalTime(sessionTime: number, legacyReadTime: number): number {
    return sessionTime + Math.max(legacyReadTime, 0);
}

/* ---------------- AppDatabase 事务边界 ---------------- */

export class AppDatabase {
    snapshotProvider: (() => () => void) | null = null;
    transactions = 0;
    rollbacks = 0;

    runTransactionBlock<T>(block: () => T): T {
        this.transactions += 1;
        const restore = this.snapshotProvider ? this.snapshotProvider() : null;
        try {
            return block();
        } catch (error) {
            this.rollbacks += 1;
            if (restore) restore();
            throw error;
        }
    }
}

/* ---------------- ReadRecordDao 的边界替身 ---------------- */

export class ReadRecordDaoStub {
    private records: ReadRecord[] = [];
    private details: ReadRecordDetail[] = [];
    private sessions: ReadRecordSession[] = [];

    get all(): ReadRecord[] {
        return this.records.slice();
    }

    get allDetail(): ReadRecordDetail[] {
        return this.details.slice();
    }

    get allSession(): ReadRecordSession[] {
        return this.sessions.slice();
    }

    snapshot(): () => void {
        const recordCopy = this.records.slice();
        const detailCopy = this.details.slice();
        const sessionCopy = this.sessions.slice();
        return () => {
            this.records = recordCopy.slice();
            this.details = detailCopy.slice();
            this.sessions = sessionCopy.slice();
        };
    }

    getReadRecord(deviceId: string, bookName: string, bookAuthor: string): ReadRecord | null {
        const hit = this.records.find((it) =>
            it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor);
        return hit ?? null;
    }

    getReadRecordsByName(bookName: string, bookAuthor: string): ReadRecord[] {
        return this.records.filter((it) => it.bookName === bookName && it.bookAuthor === bookAuthor);
    }

    insert(record: ReadRecord): void {
        this.putRecord(record);
    }

    update(record: ReadRecord): void {
        this.putRecord(record);
    }

    deleteReadRecord(record: ReadRecord): void {
        this.records = this.records.filter((it) =>
            !(it.deviceId === record.deviceId && it.bookName === record.bookName &&
                it.bookAuthor === record.bookAuthor));
    }

    deleteByName(bookName: string, bookAuthor: string): void {
        this.records = this.records.filter((it) => !(it.bookName === bookName && it.bookAuthor === bookAuthor));
    }

    clearReadRecords(): void {
        this.records = [];
    }

    getDetail(deviceId: string, bookName: string, bookAuthor: string, date: string): ReadRecordDetail | null {
        const hit = this.details.find((it) =>
            it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor &&
            it.date === date);
        return hit ?? null;
    }

    insertDetail(detail: ReadRecordDetail): void {
        const index = this.details.findIndex((it) =>
            it.deviceId === detail.deviceId && it.bookName === detail.bookName &&
            it.bookAuthor === detail.bookAuthor && it.date === detail.date);
        if (index >= 0) this.details[index] = detail;
        else this.details.push(detail);
    }

    deleteDetail(detail: ReadRecordDetail): void {
        this.details = this.details.filter((it) =>
            !(it.deviceId === detail.deviceId && it.bookName === detail.bookName &&
                it.bookAuthor === detail.bookAuthor && it.date === detail.date));
    }

    deleteDetailByName(bookName: string, bookAuthor: string): void {
        this.details = this.details.filter((it) => !(it.bookName === bookName && it.bookAuthor === bookAuthor));
    }

    clearReadRecordDetails(): void {
        this.details = [];
    }

    getDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): ReadRecordDetail[] {
        return this.details.filter((it) =>
            it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor);
    }

    deleteDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): void {
        this.details = this.details.filter((it) =>
            !(it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor));
    }

    getSession(
        deviceId: string,
        bookName: string,
        bookAuthor: string,
        bookUrl: string,
        startTime: number,
        endTime: number,
        words: number,
    ): ReadRecordSession | null {
        const hit = this.sessions.find((it) =>
            it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor &&
            it.bookUrl === bookUrl && it.startTime === startTime && it.endTime === endTime && it.words === words);
        return hit ?? null;
    }

    updateSession(session: ReadRecordSession): void {
        const index = this.sessions.findIndex((it) => it.id === session.id);
        if (index >= 0) this.sessions[index] = session;
        else this.sessions.push(session);
    }

    deleteSession(session: ReadRecordSession): void {
        this.sessions = this.sessions.filter((it) => it.id !== session.id);
    }

    deleteSessionByName(bookName: string, bookAuthor: string): void {
        this.sessions = this.sessions.filter((it) => !(it.bookName === bookName && it.bookAuthor === bookAuthor));
    }

    clearReadRecordSessions(): void {
        this.sessions = [];
    }

    getSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): ReadRecordSession[] {
        return this.sessions.filter((it) =>
            it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor);
    }

    deleteDuplicateSessions(): void {
        const keepIds = this.dedupeIds(this.sessions);
        this.sessions = this.sessions.filter((it) => keepIds.has(it.id));
    }

    deleteDuplicateSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): void {
        const scoped = this.sessions.filter((it) =>
            it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor);
        const keepIds = this.dedupeIds(scoped);
        this.sessions = this.sessions.filter((it) =>
            !(it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor &&
                !keepIds.has(it.id)));
    }

    private dedupeIds(rows: ReadRecordSession[]): Set<number> {
        const groups = new Map<string, number[]>();
        rows.forEach((row) => {
            const key = [
                row.bookName, row.bookAuthor, row.bookUrl, "" + row.startTime, "" + row.endTime, "" + row.words,
            ].join("\u0001");
            const bucket = groups.get(key);
            if (bucket) bucket.push(row.id);
            else groups.set(key, [row.id]);
        });
        const keep = new Set<number>();
        groups.forEach((ids) => {
            keep.add(Math.min(...ids));
        });
        return keep;
    }

    private putRecord(record: ReadRecord): void {
        const index = this.records.findIndex((it) =>
            it.deviceId === record.deviceId && it.bookName === record.bookName &&
            it.bookAuthor === record.bookAuthor);
        if (index >= 0) this.records[index] = record;
        else this.records.push(record);
    }

    seedRecords(...rows: ReadRecord[]): void {
        rows.forEach((row) => this.putRecord(row));
    }

    seedDetails(...rows: ReadRecordDetail[]): void {
        rows.forEach((row) => this.insertDetail(row));
    }

    seedSessions(...rows: ReadRecordSession[]): void {
        rows.forEach((row) => this.sessions.push(row));
    }
}

/* ---------------- ReadRecordRepository 闭包子集 ---------------- */

export class ReadRecordRepository {
    private readonly dao: ReadRecordDaoStub;
    private readonly database: AppDatabase;

    constructor(dao: ReadRecordDaoStub, database: AppDatabase) {
        this.dao = dao;
        this.database = database;
    }

    /** 上游 L643-678。 */
    updateReadRecordTotal(deviceId: string, bookName: string, bookAuthor: string, legacyReadTime: number): void {
        const allRemainingSessions = this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
        const existingRecord = this.dao.getReadRecord(deviceId, bookName, bookAuthor);
        const sessionTime = allRemainingSessions.reduce((sum, it) => sum + (it.endTime - it.startTime), 0);
        if (allRemainingSessions.length === 0 && legacyReadTime <= 0) {
            if (existingRecord !== null) this.dao.deleteReadRecord(existingRecord);
            return;
        }
        const total = totalTime(sessionTime, legacyReadTime);
        const lastRead = allRemainingSessions.length > 0
            ? Math.max(...allRemainingSessions.map((it) => it.endTime))
            : (existingRecord !== null ? existingRecord.lastRead : 0);
        if (existingRecord === null) {
            this.dao.insert({
                deviceId: deviceId,
                bookName: bookName,
                bookAuthor: bookAuthor,
                readTime: total,
                lastRead: lastRead,
            });
        } else {
            this.dao.update({ ...existingRecord, readTime: total, lastRead: lastRead });
        }
    }

    /** 上游 L680-690。 */
    deleteReadRecord(record: ReadRecord): boolean {
        return this.database.runTransactionBlock(() => {
            const existed = this.dao.all.some((it) =>
                it.bookName === record.bookName && it.bookAuthor === record.bookAuthor);
            this.dao.deleteByName(record.bookName, record.bookAuthor);
            this.dao.deleteDetailByName(record.bookName, record.bookAuthor);
            this.dao.deleteSessionByName(record.bookName, record.bookAuthor);
            return existed;
        });
    }

    /** 上游 L692-700。 */
    clearReadRecords(): boolean {
        return this.database.runTransactionBlock(() => {
            const existed = this.dao.all.length > 0 || this.dao.allDetail.length > 0 ||
                this.dao.allSession.length > 0;
            this.dao.clearReadRecordSessions();
            this.dao.clearReadRecordDetails();
            this.dao.clearReadRecords();
            return existed;
        });
    }

    /** 上游 L702-707。 */
    mergeIndependentReadRecordsInto(targetRecord: ReadRecord, sourceRecords: ReadRecord[]): boolean {
        return this.database.runTransactionBlock(() => this.mergeIndependentReadRecords(targetRecord, sourceRecords));
    }

    /** 上游 L709-710。 */
    mergeSingleReadRecordInto(targetRecord: ReadRecord, sourceRecord: ReadRecord): boolean {
        return this.mergeIndependentReadRecords(targetRecord, [sourceRecord]);
    }

    /** 上游 L712-746。 */
    mergeIndependentReadRecords(targetRecord: ReadRecord, sourceRecords: ReadRecord[]): boolean {
        const resolvedTarget = targetRecord.deviceId.trim() === ""
            ? this.maxByLastRead(this.dao.getReadRecordsByName(targetRecord.bookName, targetRecord.bookAuthor))
            : this.dao.getReadRecord(targetRecord.deviceId, targetRecord.bookName, targetRecord.bookAuthor);
        let targetDeviceId: string;
        if (resolvedTarget !== null) {
            targetDeviceId = resolvedTarget.deviceId;
        } else if (targetRecord.deviceId.trim() !== "") {
            targetDeviceId = targetRecord.deviceId;
        } else if (sourceRecords.length > 0) {
            targetDeviceId = sourceRecords[0].deviceId;
        } else {
            return false;
        }
        const target: ReadRecord = resolvedTarget !== null
            ? resolvedTarget
            : { ...targetRecord, deviceId: targetDeviceId, readTime: 0 };
        const seen = new Set<string>();
        const sources: ReadRecord[] = [];
        sourceRecords.forEach((source) => {
            const hit = this.dao.getReadRecord(source.deviceId, source.bookName, source.bookAuthor);
            if (hit === null) return;
            const key = hit.deviceId + "\u0000" + hit.bookName + "\u0000" + hit.bookAuthor;
            if (seen.has(key)) return;
            seen.add(key);
            if (hit.deviceId === targetDeviceId && hit.bookName === target.bookName &&
                hit.bookAuthor === target.bookAuthor) return;
            sources.push(hit);
        });
        if (sources.length === 0) return false;

        const targetSessions = this.dao.getSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor);
        const targetDetails = this.dao.getDetailsByBook(targetDeviceId, target.bookName, target.bookAuthor);
        const sourceSessions = new Map<ReadRecord, ReadRecordSession[]>();
        const sourceDetails = new Map<ReadRecord, ReadRecordDetail[]>();
        sources.forEach((source) => {
            sourceSessions.set(source, this.dao.getSessionsByBook(source.deviceId, source.bookName, source.bookAuthor));
            sourceDetails.set(source, this.dao.getDetailsByBook(source.deviceId, source.bookName, source.bookAuthor));
        });
        const targetLegacy = legacyTime(
            target.readTime,
            targetSessions.reduce((sum, it) => sum + (it.endTime - it.startTime), 0),
        );
        const sourceLegacy = sources.reduce((sum, source) => {
            const rows = sourceSessions.get(source) ?? [];
            return sum + legacyTime(source.readTime, rows.reduce((acc, it) => acc + (it.endTime - it.startTime), 0));
        }, 0);

        this.rebuildMergedDetails(target, targetDetails, targetSessions, sourceDetails, sourceSessions);
        sources.forEach((source) => {
            (sourceSessions.get(source) ?? []).forEach((session) => {
                this.dao.updateSession({
                    ...session,
                    deviceId: targetDeviceId,
                    bookName: target.bookName,
                    bookAuthor: target.bookAuthor,
                });
            });
            this.dao.deleteReadRecord(source);
        });
        this.dao.deleteDuplicateSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor);
        this.dao.insert({
            ...target,
            lastRead: Math.max(target.lastRead, Math.max(...sources.map((it) => it.lastRead))),
        });
        this.updateReadRecordTotal(targetDeviceId, target.bookName, target.bookAuthor, targetLegacy + sourceLegacy);
        return true;
    }

    private maxByLastRead(records: ReadRecord[]): ReadRecord | null {
        if (records.length === 0) return null;
        let best = records[0];
        records.forEach((it) => {
            if (it.lastRead > best.lastRead) best = it;
        });
        return best;
    }

    /** 上游 L748-789。 */
    rebuildMergedDetails(
        target: ReadRecord,
        targetDetails: ReadRecordDetail[],
        targetSessions: ReadRecordSession[],
        sourceDetails: Map<ReadRecord, ReadRecordDetail[]>,
        sourceSessions: Map<ReadRecord, ReadRecordSession[]>,
    ): void {
        const allDetails: ReadRecordDetail[] = targetDetails.slice();
        sourceDetails.forEach((rows) => allDetails.push(...rows));
        const originalSessions: ReadRecordSession[] = targetSessions.slice();
        sourceSessions.forEach((rows) => originalSessions.push(...rows));
        const sessionsByRecord = new Map<string, ReadRecordSession[]>();
        originalSessions.forEach((session) => {
            const key = recordKey(session.deviceId, session.bookName, session.bookAuthor);
            const bucket = sessionsByRecord.get(key);
            if (bucket) bucket.push(session);
            else sessionsByRecord.set(key, [session]);
        });
        const durationsByRecord = new Map<string, Map<string, number>>();
        const wordsByRecord = new Map<string, Map<string, number>>();
        sessionsByRecord.forEach((rows, key) => {
            durationsByRecord.set(key, durationByDate(rows));
            wordsByRecord.set(key, wordsByStartDate(rows));
        });
        const normalizedSessions: ReadRecordSession[] = [];
        const seenSession = new Set<string>();
        originalSessions.forEach((session) => {
            const normalized: ReadRecordSession = {
                ...session,
                deviceId: target.deviceId,
                bookName: target.bookName,
                bookAuthor: target.bookAuthor,
            };
            const key = [
                normalized.bookName, normalized.bookAuthor,
                "" + normalized.startTime, "" + normalized.endTime, "" + normalized.words,
            ].join("\u0001");
            if (seenSession.has(key)) return;
            seenSession.add(key);
            normalizedSessions.push(normalized);
        });
        const sessionsByDate = new Map<string, ReadRecordSession[]>();
        normalizedSessions.forEach((session) => {
            sessionDurationByDate(session).forEach((_value, date) => {
                const bucket = sessionsByDate.get(date);
                if (bucket) bucket.push(session);
                else sessionsByDate.set(date, [session]);
            });
        });
        const detailsByDate = new Map<string, ReadRecordDetail[]>();
        allDetails.forEach((detail) => {
            const bucket = detailsByDate.get(detail.date);
            if (bucket) bucket.push(detail);
            else detailsByDate.set(detail.date, [detail]);
        });
        this.dao.deleteDetailsByBook(target.deviceId, target.bookName, target.bookAuthor);
        sourceDetails.forEach((_rows, source) => {
            this.dao.deleteDetailsByBook(source.deviceId, source.bookName, source.bookAuthor);
        });
        const dates: string[] = [];
        sessionsByDate.forEach((_rows, date) => dates.push(date));
        detailsByDate.forEach((_rows, date) => {
            if (!dates.includes(date)) dates.push(date);
        });
        dates.forEach((date) => {
            const sessions = sessionsByDate.get(date) ?? [];
            const details = detailsByDate.get(date) ?? [];
            const legacy = details.reduce((sum, detail) => {
                const key = recordKey(detail.deviceId, detail.bookName, detail.bookAuthor);
                const map = durationsByRecord.get(key);
                const value = map === undefined ? 0 : (map.get(date) ?? 0);
                return sum + legacyTime(detail.readTime, value);
            }, 0);
            const legacyWords = details.reduce((sum, detail) => {
                const key = recordKey(detail.deviceId, detail.bookName, detail.bookAuthor);
                const map = wordsByRecord.get(key);
                const value = map === undefined ? 0 : (map.get(date) ?? 0);
                return sum + Math.max(detail.readWords - value, 0);
            }, 0);
            const sessionTime = sessions.reduce(
                (sum, it) => sum + (sessionDurationByDate(it).get(date) ?? 0), 0);
            const sessionWords = sessions
                .filter((it) => toDateString(it.startTime) === date)
                .reduce((sum, it) => sum + it.words, 0);
            if (sessionTime + legacy > 0 || sessionWords + legacyWords > 0) {
                const firsts: number[] = [];
                details.forEach((it) => {
                    if (it.firstReadTime > 0) firsts.push(it.firstReadTime);
                });
                sessions.forEach((it) => {
                    if (it.startTime > 0) firsts.push(it.startTime);
                });
                const lasts: number[] = details.map((it) => it.lastReadTime);
                sessions.forEach((it) => lasts.push(it.endTime));
                this.dao.insertDetail({
                    deviceId: target.deviceId,
                    bookName: target.bookName,
                    bookAuthor: target.bookAuthor,
                    date: date,
                    readTime: sessionTime + legacy,
                    readWords: sessionWords + legacyWords,
                    firstReadTime: firsts.length > 0 ? Math.min(...firsts) : 0,
                    lastReadTime: lasts.length > 0 ? Math.max(...lasts) : 0,
                });
            }
        });
    }

    /** 上游 L792-819。 */
    repairDuplicateSessions(): number {
        return this.database.runTransactionBlock(() => {
            const sessionsBefore = this.dao.allSession;
            const recordsBefore = new Map<string, ReadRecord>();
            this.dao.all.forEach((it) => recordsBefore.set(recordKey(it.deviceId, it.bookName, it.bookAuthor), it));
            const detailsBefore = new Map<string, ReadRecordDetail[]>();
            this.dao.allDetail.forEach((it) => {
                const key = recordKey(it.deviceId, it.bookName, it.bookAuthor);
                const bucket = detailsBefore.get(key);
                if (bucket) bucket.push(it);
                else detailsBefore.set(key, [it]);
            });
            const affectedKeys: string[] = [];
            const affectedSeen = new Set<string>();
            sessionsBefore.forEach((it) => {
                const key = recordKey(it.deviceId, it.bookName, it.bookAuthor);
                if (affectedSeen.has(key)) return;
                affectedSeen.add(key);
                affectedKeys.push(key);
            });
            this.dao.deleteDuplicateSessions();
            affectedKeys.forEach((key) => {
                const parts = key.split("\u0000");
                const deviceId = parts[0];
                const bookName = parts[1];
                const bookAuthor = parts[2];
                const oldSessions = sessionsBefore.filter((it) =>
                    it.deviceId === deviceId && it.bookName === bookName && it.bookAuthor === bookAuthor);
                const record = recordsBefore.get(key);
                const legacyReadTime = record === undefined
                    ? 0
                    : legacyTime(record.readTime,
                        oldSessions.reduce((sum, it) => sum + (it.endTime - it.startTime), 0));
                this.updateReadRecordTotal(deviceId, bookName, bookAuthor, legacyReadTime);
                this.rebuildDetailsAfterSessionRepair(
                    deviceId,
                    bookName,
                    bookAuthor,
                    oldSessions,
                    detailsBefore.get(key) ?? [],
                );
            });
            return sessionsBefore.length - this.dao.allSession.length;
        });
    }

    /** 上游 L821-866。 */
    rebuildDetailsAfterSessionRepair(
        deviceId: string,
        bookName: string,
        bookAuthor: string,
        oldSessions: ReadRecordSession[],
        oldDetails: ReadRecordDetail[],
    ): void {
        const newSessions = this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
        const oldSessionsByDate = durationByDate(oldSessions);
        const newSessionsByDate = durationByDate(newSessions);
        const oldWordsByDate = wordsByStartDate(oldSessions);
        const newWordsByDate = wordsByStartDate(newSessions);
        const detailsByDate = new Map<string, ReadRecordDetail>();
        oldDetails.forEach((it) => detailsByDate.set(it.date, it));
        const dates: string[] = [];
        oldSessionsByDate.forEach((_v, date) => dates.push(date));
        newSessionsByDate.forEach((_v, date) => {
            if (!dates.includes(date)) dates.push(date);
        });
        detailsByDate.forEach((_v, date) => {
            if (!dates.includes(date)) dates.push(date);
        });
        dates.forEach((date) => {
            const oldDetail = detailsByDate.get(date) ?? null;
            const oldSessionTime = oldSessionsByDate.get(date) ?? 0;
            const oldSessionWords = oldWordsByDate.get(date) ?? 0;
            const legacy = oldDetail === null ? 0 : Math.max(oldDetail.readTime - oldSessionTime, 0);
            const legacyWords = oldDetail === null ? 0 : Math.max(oldDetail.readWords - oldSessionWords, 0);
            const readTime = (newSessionsByDate.get(date) ?? 0) + legacy;
            const readWords = (newWordsByDate.get(date) ?? 0) + legacyWords;
            const sessions = newSessions.filter((it) => toDateString(it.startTime) === date);
            if (readTime <= 0 && readWords <= 0) {
                if (oldDetail !== null) this.dao.deleteDetail(oldDetail);
                return;
            }
            const fallback = {
                deviceId: deviceId,
                bookName: bookName,
                bookAuthor: bookAuthor,
                date: date,
                readTime: 0,
                readWords: 0,
                firstReadTime: 0,
                lastReadTime: 0,
            };
            const base: ReadRecordDetail = oldDetail !== null ? oldDetail : fallback;
            const firsts: number[] = [];
            if (oldDetail !== null && oldDetail.firstReadTime > 0) firsts.push(oldDetail.firstReadTime);
            sessions.forEach((it) => {
                if (it.startTime > 0) firsts.push(it.startTime);
            });
            const lasts: number[] = [];
            if (oldDetail !== null) lasts.push(oldDetail.lastReadTime);
            sessions.forEach((it) => lasts.push(it.endTime));
            this.dao.insertDetail({
                ...base,
                readTime: readTime,
                readWords: readWords,
                firstReadTime: firsts.length > 0 ? Math.min(...firsts) : 0,
                lastReadTime: lasts.reduce((acc, v) => Math.max(acc, v), 0),
            });
        });
    }

    /** 上游 L869-927。 */
    repairReadRecordIdentities(): ReadRecordRepairReport {
        return this.database.runTransactionBlock(() => {
            let merged = 0;
            let normalized = 0;
            let exceptions = 0;
            this.dao.all.forEach((record) => {
                const name = normalizeIdentity(record.bookName);
                const author = normalizeIdentity(record.bookAuthor);
                if (name !== record.bookName || author !== record.bookAuthor) {
                    try {
                        this.mergeIndependentReadRecordsInto(
                            {
                                deviceId: record.deviceId,
                                bookName: name,
                                bookAuthor: author,
                                readTime: 0,
                                lastRead: 0,
                            },
                            [record],
                        );
                        merged += 1;
                        normalized += 1;
                    } catch (error) {
                        exceptions += 1;
                    }
                }
            });
            this.dao.allDetail.forEach((detail) => {
                const name = normalizeIdentity(detail.bookName);
                const author = normalizeIdentity(detail.bookAuthor);
                const rewritten: ReadRecordDetail = { ...detail, bookName: name, bookAuthor: author };
                if (rewritten.bookName === detail.bookName && rewritten.bookAuthor === detail.bookAuthor) return;
                const existing = this.dao.getDetail(
                    rewritten.deviceId, rewritten.bookName, rewritten.bookAuthor, rewritten.date);
                if (existing === null) {
                    this.dao.insertDetail(rewritten);
                } else {
                    this.dao.insertDetail({
                        ...existing,
                        readTime: existing.readTime + detail.readTime,
                        readWords: existing.readWords + detail.readWords,
                        firstReadTime: minPositive(existing.firstReadTime, detail.firstReadTime),
                        lastReadTime: Math.max(existing.lastReadTime, detail.lastReadTime),
                    });
                }
                this.dao.deleteDetail(detail);
            });
            this.dao.allSession.forEach((session) => {
                const name = normalizeIdentity(session.bookName);
                const author = normalizeIdentity(session.bookAuthor);
                const rewritten: ReadRecordSession = { ...session, bookName: name, bookAuthor: author };
                if (rewritten.bookName === session.bookName && rewritten.bookAuthor === session.bookAuthor) return;
                const collision = this.dao.getSession(
                    rewritten.deviceId,
                    rewritten.bookName,
                    rewritten.bookAuthor,
                    rewritten.bookUrl,
                    rewritten.startTime,
                    rewritten.endTime,
                    rewritten.words,
                );
                if (collision === null) this.dao.updateSession(rewritten);
                else this.dao.deleteSession(session);
            });
            this.dao.deleteDuplicateSessions();
            return {
                duplicateSessionCount: 0,
                mergedCount: merged,
                exceptionCount: exceptions,
                normalizedRecordCount: normalized,
            };
        });
    }

    /** 上游 L930-952。 */
    scanReadRecordIssues(): ReadRecordRepairReport {
        const records = this.dao.all;
        const details = this.dao.allDetail;
        const sessions = this.dao.allSession;
        const distinctSessions = new Set<string>();
        sessions.forEach((it) => distinctSessions.add([
            it.deviceId, it.bookName, it.bookAuthor, "" + it.startTime, "" + it.endTime, "" + it.words,
        ].join("\u0001")));
        const duplicateSessions = sessions.length - distinctSessions.size;

        const distinctRecords = new Set<string>();
        records.forEach((it) => distinctRecords.add([
            it.deviceId, normalizeIdentity(it.bookName), normalizeIdentity(it.bookAuthor),
        ].join("\u0001")));
        const duplicateRecords = records.length - distinctRecords.size;

        const distinctDetails = new Set<string>();
        details.forEach((it) => distinctDetails.add([
            it.deviceId, normalizeIdentity(it.bookName), normalizeIdentity(it.bookAuthor), it.date,
        ].join("\u0001")));
        const duplicateDetails = details.length - distinctDetails.size;

        const normalized = records.filter((it) =>
            it.bookName !== normalizeIdentity(it.bookName) ||
            it.bookAuthor !== normalizeIdentity(it.bookAuthor)).length;

        return {
            duplicateSessionCount: duplicateSessions,
            mergedCount: duplicateRecords + duplicateDetails,
            exceptionCount: 0,
            normalizedRecordCount: normalized,
        };
    }

    /** 上游 L961-990。 */
    reconcileRestoredReadRecordTotals(): void {
        this.database.runTransactionBlock(() => {
            this.dao.all.forEach((record) => {
                const sessions = this.dao.getSessionsByBook(record.deviceId, record.bookName, record.bookAuthor);
                if (sessions.length === 0) return;
                this.dao.update({
                    ...record,
                    readTime: Math.max(
                        record.readTime,
                        sessions.reduce((sum, it) => sum + (it.endTime - it.startTime), 0),
                    ),
                    lastRead: Math.max(record.lastRead, Math.max(...sessions.map((it) => it.endTime))),
                });
            });
            this.dao.allDetail.forEach((detail) => {
                const sessions = this.dao.getSessionsByBook(detail.deviceId, detail.bookName, detail.bookAuthor);
                const sessionTime = durationByDate(sessions).get(detail.date) ?? 0;
                const sessionWords = wordsByStartDate(sessions).get(detail.date) ?? 0;
                if (sessionTime <= 0 && sessionWords <= 0) return;
                const starts: number[] = [];
                sessions.forEach((it) => {
                    if (toDateString(it.startTime) === detail.date && it.startTime > 0) starts.push(it.startTime);
                });
                this.dao.insertDetail({
                    ...detail,
                    readTime: Math.max(detail.readTime, sessionTime),
                    readWords: Math.max(detail.readWords, sessionWords),
                    firstReadTime: minPositive(
                        detail.firstReadTime,
                        starts.length > 0 ? Math.min(...starts) : 0,
                    ),
                    lastReadTime: Math.max(detail.lastReadTime, Math.max(...sessions.map((it) => it.endTime))),
                });
            });
        });
    }
}

function recordKey(deviceId: string, bookName: string, bookAuthor: string): string {
    return deviceId + "\u0000" + bookName + "\u0000" + bookAuthor;
}
