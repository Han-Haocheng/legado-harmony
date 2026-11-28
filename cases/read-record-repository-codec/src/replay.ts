import {
  HomeRecentBookRow,
  ReadRecord,
  ReadRecordAliasAction,
  ReadRecordAliasDecision,
  ReadRecordDetail,
  ReadRecordIdentity,
  ReadRecordRepairReport,
  ReadRecordSession,
  ReadRecordTimeTotals,
  ReadRecordTimelineDay,
} from "./store.ts";

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function row(name: string, line: string): void {
  const existing: Scenario | undefined = scenarios.find((item: Scenario) => item.scenario === name);
  if (existing !== undefined) {
    existing.pages.push({ text: line });
    return;
  }
  scenarios.push({ scenario: name, pages: [{ text: line }] });
}

/** 与 harness 的 vis() 同口径：控制字符（<0x20）转可见转义 */
function vis(value: string): string {
  let out = "";
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code < 0x20) {
      out += "\\u" + code.toString(16).padStart(4, "0");
    } else {
      out += value.charAt(i);
    }
  }
  return out;
}

const s1 = "01 ReadRecordIdentity 规范化";
row(s1, "trim=" + ReadRecordIdentity.bookName("  三体  "));
row(s1, "innerSpace=" + ReadRecordIdentity.bookName("三 体"));
row(s1, "nbsp=" + ReadRecordIdentity.author("三" + String.fromCharCode(0xa0) + "体"));
row(s1, "ideographicSpace=" + ReadRecordIdentity.author("三" + String.fromCharCode(0x3000) + "体"));
row(s1, "multiRun=" + ReadRecordIdentity.bookName("三 " + String.fromCharCode(0xa0) + " 体"));
row(s1, "blankOnly=" + ReadRecordIdentity.author("   "));
row(s1, "key=" + vis(ReadRecordIdentity.key(" 三体 ", "刘慈欣")));
row(s1, "unknownAuthor=" + vis(ReadRecordIdentity.key("三体", "")));

const s2 = "02 ReadRecordAliasDecision 编解码";
const k = ReadRecordAliasDecision.key("三体", "刘慈欣");
row(s2, "encodeMerge=" + vis(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.MERGE)));
row(s2, "encodeKeep=" + vis(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP)));
row(s2, "decodeMerge=" + String(ReadRecordAliasDecision.decode(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.MERGE), k)));
row(s2, "decodeKeep=" + String(ReadRecordAliasDecision.decode(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP), k)));
row(s2, "decodeOtherKey=" + String(ReadRecordAliasDecision.decode(ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP), "other")));
row(s2, "decodeBadAction=" + String(ReadRecordAliasDecision.decode(k + String.fromCharCode(1) + "skip", k)));
const multi = ReadRecordAliasDecision.encode(k, ReadRecordAliasAction.KEEP) + "\n" +
  ReadRecordAliasDecision.encode("other", ReadRecordAliasAction.MERGE) + "\n" +
  "   " + "\n" + ReadRecordAliasDecision.encode("third", ReadRecordAliasAction.MERGE);
row(s2, "removeForKey=" + vis(ReadRecordAliasDecision.removeForKey(multi, k)));
row(s2, "removeMissing=" + String(ReadRecordAliasDecision.removeForKey("", k).length));

const s3 = "03 ReadRecordTimeTotals";
row(s3, "legacy(100,30)=" + String(ReadRecordTimeTotals.legacy(100, 30)));
row(s3, "legacy(10,30)=" + String(ReadRecordTimeTotals.legacy(10, 30)));
row(s3, "total(30,-5)=" + String(ReadRecordTimeTotals.total(30, -5)));
row(s3, "total(30,70)=" + String(ReadRecordTimeTotals.total(30, 70)));

const s4 = "04 ReadRecordSession 指纹与归属";
const session = new ReadRecordSession(7, "dev1", "三体", "刘慈欣", "url1", 1000, 2000, 300);
row(s4, "fingerprint=" + vis(session.stableFingerprint));
row(s4, "matchesHit=" + String(session.matchesBook("url1", "三体", "刘慈欣")));
row(s4, "matchesUrlMiss=" + String(session.matchesBook("url2", "三体", "刘慈欣")));
row(s4, "matchesNameMiss=" + String(session.matchesBook("url1", "三体2", "刘慈欣")));
row(s4, "gapMillis=" + String(20 * 60 * 1000));

const s5 = "05 数据类默认值";
const record = new ReadRecord();
row(s5, "ReadRecord=" + record.deviceId + "|" + record.bookName + "|" + record.bookAuthor + "|" + String(record.readTime));
const detail = new ReadRecordDetail();
row(s5, "ReadRecordDetail=" + detail.date + "|" + String(detail.readTime) + "|" + String(detail.readWords) + "|" +
  String(detail.firstReadTime) + "|" + String(detail.lastReadTime));
const report = new ReadRecordRepairReport();
row(s5, "RepairReport=" + String(report.mergedCount) + "|" + String(report.exceptionCount) + "|" +
  String(report.duplicateSessionCount) + "|" + String(report.normalizedRecordCount));
const timeline = new ReadRecordTimelineDay("2026-11-28", [session]);
row(s5, "TimelineDay=" + timeline.date + "|" + String(timeline.sessions.length));
const home = new HomeRecentBookRow();
home.recordName = "三体";
home.recordAuthor = "刘慈欣";
row(s5, "HomeRecentBookRow=" + home.recordName + "|" + home.recordAuthor + "|" + String(home.bookUrl === null) + "|" +
  String(home.totalChapterNum === null));

process.stdout.write(JSON.stringify(scenarios));
