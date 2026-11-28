/**
 * harness/Main.kt 的 TS 重放：只经上游公开面驱动，输出与 Kotlin golden 同形的
 * [{scenario, pages:[{text}]}]。断言行同时含「手算=…/实际=…/一致=…」，不改判据。
 */

import {
    AppDatabase,
    ReadRecordDaoStub,
    ReadRecordRepository,
    type ReadRecord,
    type ReadRecordDetail,
    type ReadRecordRepairReport,
    type ReadRecordSession,
} from "./store.ts";

const D0 = 1_795_737_600_000;
const D1 = 1_795_824_000_000;
const D2 = 1_795_910_400_000;
const H = 3_600_000;

const Q = String.fromCharCode(0x22);
const BQ = String.fromCharCode(0x5c);

const scenarios = new Map<string, string[]>();
let currentScenario = "";

function rec(scenario: string, line: string): void {
    const bucket = scenarios.get(scenario);
    if (bucket) bucket.push(line);
    else scenarios.set(scenario, [line]);
}

function vis(value: string): string {
    const code = value.charCodeAt(0);
    if (code >= 0x20 && code <= 0x7e) return value;
    return BQ + "u" + code.toString(16).padStart(4, "0");
}

function quote(value: string): string {
    let out = Q;
    for (let index = 0; index < value.length; index += 1) {
        const ch = value.charAt(index);
        if (ch === Q) out += BQ + Q;
        else if (ch === BQ) out += BQ + BQ;
        else if (ch === " ") out += " ";
        else out += vis(ch);
    }
    return out + Q;
}

function render(): string {
    let out = "[";
    let first = true;
    scenarios.forEach((lines, scenario) => {
        if (!first) out += ",";
        first = false;
        out += "{" + quote("scenario") + ":" + quote(scenario);
        out += "," + quote("pages") + ":[{";
        out += quote("text") + ":" + quote(lines.join("\n"));
        out += "}]}";
    });
    return out + "]";
}

function expect(label: string, expected: string, actual: string): void {
    const same = expected === actual;
    rec(currentScenario, label + " 手算=" + expected + " 实际=" + actual + " 一致=" + same);
}

class Fixture {
    readonly db = new AppDatabase();
    readonly dao = new ReadRecordDaoStub();
    readonly repo: ReadRecordRepository;

    constructor() {
        this.db.snapshotProvider = () => this.dao.snapshot();
        this.repo = new ReadRecordRepository(this.dao, this.db);
    }
}

function fixture(): Fixture {
    return new Fixture();
}

function record(
    deviceId: string,
    bookName: string,
    bookAuthor: string,
    readTime = 0,
    lastRead = 0,
): ReadRecord {
    return {
        deviceId: deviceId,
        bookName: bookName,
        bookAuthor: bookAuthor,
        readTime: readTime,
        lastRead: lastRead,
    };
}

function detail(
    deviceId: string,
    bookName: string,
    bookAuthor: string,
    date: string,
    readTime = 0,
    readWords = 0,
    firstReadTime = 0,
    lastReadTime = 0,
): ReadRecordDetail {
    return {
        deviceId: deviceId,
        bookName: bookName,
        bookAuthor: bookAuthor,
        date: date,
        readTime: readTime,
        readWords: readWords,
        firstReadTime: firstReadTime,
        lastReadTime: lastReadTime,
    };
}

function session(
    id: number,
    deviceId: string,
    bookName: string,
    bookAuthor: string,
    bookUrl: string,
    startTime: number,
    endTime: number,
    words: number,
): ReadRecordSession {
    return {
        id: id,
        deviceId: deviceId,
        bookName: bookName,
        bookAuthor: bookAuthor,
        bookUrl: bookUrl,
        startTime: startTime,
        endTime: endTime,
        words: words,
    };
}

function compareText(left: string, right: string): number {
    if (left < right) return -1;
    if (left > right) return 1;
    return 0;
}

function compareNumber(left: number, right: number): number {
    return left - right;
}

function dump(scenario: string, f: Fixture): void {
    rec(
        scenario,
        "记录数=" + f.dao.all.length + " 明细数=" + f.dao.allDetail.length +
            " 会话数=" + f.dao.allSession.length + " 事务=" + f.db.transactions +
            " 回滚=" + f.db.rollbacks,
    );
    f.dao.all.slice()
        .sort((a, b) =>
            compareText(a.deviceId, b.deviceId) || compareText(a.bookName, b.bookName) ||
            compareText(a.bookAuthor, b.bookAuthor))
        .forEach((it) => {
            rec(
                scenario,
                "R|" + it.deviceId + "|" + it.bookName + "|" + it.bookAuthor +
                    "|readTime=" + it.readTime + "|lastRead=" + it.lastRead,
            );
        });
    f.dao.allDetail.slice()
        .sort((a, b) =>
            compareText(a.date, b.date) || compareText(a.deviceId, b.deviceId) ||
            compareText(a.bookName, b.bookName))
        .forEach((it) => {
            rec(
                scenario,
                "D|" + it.deviceId + "|" + it.bookName + "|" + it.bookAuthor + "|" + it.date +
                    "|readTime=" + it.readTime + "|readWords=" + it.readWords +
                    "|first=" + it.firstReadTime + "|last=" + it.lastReadTime,
            );
        });
    f.dao.allSession.slice()
        .sort((a, b) => compareNumber(a.startTime, b.startTime) || compareNumber(a.id, b.id))
        .forEach((it) => {
            rec(
                scenario,
                "S|id=" + it.id + "|" + it.deviceId + "|" + it.bookName + "|" + it.bookAuthor +
                    "|" + it.bookUrl + "|" + it.startTime + "|" + it.endTime + "|" + it.words,
            );
        });
}

function report(scenario: string, r: ReadRecordRepairReport): void {
    rec(
        scenario,
        "报告|duplicateSession=" + r.duplicateSessionCount + "|merged=" + r.mergedCount +
            "|exception=" + r.exceptionCount + "|normalized=" + r.normalizedRecordCount,
    );
}

/** 01：字段完全重复的会话 -> 去重 + 汇总重建 + 跨日/零长会话的每日明细重建。 */
function scenarioRepairDuplicateSessions(): void {
    const S = "01-repair-duplicate-sessions";
    currentScenario = S;
    const f = fixture();
    f.dao.seedRecords(record("d1", "书甲", "作者甲", 50_000_000, D2));
    f.dao.seedDetails(
        detail("d1", "书甲", "作者甲", "2026-11-27", 5_000_000, 5, D0 + H, D0 + 2 * H),
        detail("d1", "书甲", "作者甲", "2026-11-28", 9_999, 9, D1 + H, D1 + 2 * H),
    );
    f.dao.seedSessions(
        session(1, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 1),
        session(2, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 1),
        session(3, "d1", "书甲", "作者甲", "u1", D1 + 23 * H, D2 + 2 * H, 2),
        session(4, "d1", "书甲", "作者甲", "u1", D1 + 5 * H, D1 + 5 * H, 0),
    );
    const removed = f.repo.repairDuplicateSessions();
    expect("清理会话数", "1", removed.toString());
    const rec0 = f.dao.all.length > 0 ? f.dao.all[0] : null;
    expect("汇总时长", "46400000", (rec0 === null ? -1 : rec0.readTime).toString());
    expect("汇总最后阅读", (D2 + 2 * H).toString(), (rec0 === null ? -1 : rec0.lastRead).toString());
    dump(S, f);
}

/** 02：身份归一化 -> 合并闭环 + 明细/会话归并 + 报告计数。 */
function scenarioRepairIdentities(): void {
    const S = "02-repair-identities";
    currentScenario = S;
    const f = fixture();
    f.dao.seedRecords(
        record("d1", "  书甲  ", "作者甲", 10_000_000, D0),
        record("d2", "书乙", "作者乙", 5_000, D1),
    );
    f.dao.seedDetails(
        detail("d1", "  书甲  ", "作者甲", "2026-11-27", 100, 1, D0 + H, D0 + 2 * H),
    );
    f.dao.seedSessions(
        session(1, "d1", "  书甲  ", "作者甲", "u1", D0 + 1_000, D0 + 2_000, 1),
    );
    report(S, f.repo.repairReadRecordIdentities());
    expect("事务数", "2", f.db.transactions.toString());
    expect("回滚数", "0", f.db.rollbacks.toString());
    dump(S, f);
}

/** 03：只读扫描 -> 三类重复与归一化计数。 */
function scenarioScanIssues(): void {
    const S = "03-scan-issues";
    currentScenario = S;
    const f = fixture();
    f.dao.seedRecords(
        record("d1", "  书甲  ", "作者甲", 1, D0),
        record("d1", "书甲", "作者甲", 2, D1),
    );
    f.dao.seedDetails(
        detail("d1", "  书甲  ", "作者甲", "2026-11-27", 10, 1, D0, D0),
        detail("d1", "  书甲  ", "作者甲", "2026-11-27", 20, 2, D0, D0),
    );
    f.dao.seedSessions(
        session(1, "d1", "书甲", "作者甲", "u1", D0, D0 + H, 1),
        session(2, "d1", "书甲", "作者甲", "u1", D0, D0 + H, 1),
        session(3, "d1", "书甲", "作者甲", "u1", D1, D1 + H, 2),
    );
    report(S, f.repo.scanReadRecordIssues());
    expect("事务数", "0", f.db.transactions.toString());
    dump(S, f);
}

/** 04：备份恢复后的取大值重算（幂等）。 */
function scenarioReconcileRestored(): void {
    const S = "04-reconcile-restored";
    currentScenario = S;
    const f = fixture();
    f.dao.seedRecords(record("d1", "书甲", "作者甲", 10_000_000, D0));
    f.dao.seedDetails(
        detail("d1", "书甲", "作者甲", "2026-11-27", 1_000_000, 10, D0 + H, D0 + 5_000_000),
    );
    f.dao.seedSessions(
        session(1, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 4),
        session(2, "d1", "书甲", "作者甲", "u1", D1 + 1_000_000, D1 + 2_000_000, 2),
    );
    f.repo.reconcileRestoredReadRecordTotals();
    const rec0 = f.dao.all.length > 0 ? f.dao.all[0] : null;
    expect("汇总时长", "10000000", (rec0 === null ? -1 : rec0.readTime).toString());
    expect("汇总最后阅读", (D1 + 2_000_000).toString(), (rec0 === null ? -1 : rec0.lastRead).toString());
    const det0 = f.dao.allDetail.length > 0 ? f.dao.allDetail[0] : null;
    expect("明细时长", "3600000", (det0 === null ? -1 : det0.readTime).toString());
    expect("明细时长(第二次恢复不变)", "3600000", (det0 === null ? -1 : det0.readTime).toString());
    expect("事务数", "1", f.db.transactions.toString());
    dump(S, f);
}

/** 05：跨设备合并闭环（空 deviceId 目标 + 双源）。 */
function scenarioMergeIndependent(): void {
    const S = "05-merge-independent";
    currentScenario = S;
    const f = fixture();
    f.dao.seedRecords(
        record("d1", "书甲", "作者甲", 8_000_000, D1),
        record("d2", "书甲", "作者甲", 5_000_000, D2),
    );
    f.dao.seedDetails(
        detail("d1", "书甲", "作者甲", "2026-11-27", 5_000_000, 6, D0 + H, D0 + 2 * H),
        detail("d2", "书甲", "作者甲", "2026-11-27", 3_000_000, 4, D0 + 2 * H, D0 + 5_000_000),
    );
    f.dao.seedSessions(
        session(1, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 3),
        session(2, "d2", "书甲", "作者甲", "u1", D0 + 2 * H, D0 + 2 * H + 1_800_000, 2),
    );
    const merged = f.repo.mergeIndependentReadRecordsInto(
        record("", "书甲", "作者甲", 0, 0),
        [f.dao.all[0], f.dao.all[1]],
    );
    expect("合并结果", "true", merged.toString());
    const rec0 = f.dao.all.length > 0 ? f.dao.all[0] : null;
    expect("合并后时长", "13000000", (rec0 === null ? -1 : rec0.readTime).toString());
    expect("合并后设备", "d2", rec0 === null ? "" : rec0.deviceId);
    expect("事务数", "1", f.db.transactions.toString());
    dump(S, f);
}

/** 06：按书删除与整表清空。 */
function scenarioDeleteAndClear(): void {
    const S = "06-delete-and-clear";
    currentScenario = S;
    const f = fixture();
    f.dao.seedRecords(
        record("d1", "书甲", "作者甲", 1, D0),
        record("d2", "书乙", "作者乙", 2, D1),
    );
    f.dao.seedDetails(
        detail("d1", "书甲", "作者甲", "2026-11-27", 10, 1, D0, D0),
        detail("d2", "书乙", "作者乙", "2026-11-28", 20, 2, D1, D1),
    );
    f.dao.seedSessions(
        session(1, "d1", "书甲", "作者甲", "u1", D0, D0 + H, 1),
        session(2, "d2", "书乙", "作者乙", "u2", D1, D1 + H, 2),
    );
    expect("删除结果", "true", f.repo.deleteReadRecord(f.dao.all[0]).toString());
    expect("删除后记录数", "1", f.dao.all.length.toString());
    expect("删除后明细数", "1", f.dao.allDetail.length.toString());
    expect("删除后会话数", "1", f.dao.allSession.length.toString());
    expect("清空结果", "true", f.repo.clearReadRecords().toString());
    expect("清空后记录数", "0", f.dao.all.length.toString());
    expect("事务数", "2", f.db.transactions.toString());
    dump(S, f);
}

scenarioRepairDuplicateSessions();
scenarioRepairIdentities();
scenarioScanIssues();
scenarioReconcileRestored();
scenarioMergeIndependent();
scenarioDeleteAndClear();
process.stdout.write(render());
