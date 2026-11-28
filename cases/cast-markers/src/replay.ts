// cast-markers 的重放：逐场景复刻 harness/Main.kt 的 16 个场景、210 项断言，
// 输出与 golden.json 同形的 [{scenario,pages:[{text}]}]（场景按插入顺序聚合，同一 scenario 追加到同一个 pages）。
import {
  CastMarkers,
  CastPair,
  CastQuoteTracker,
  CastSyntax,
  CastSyntaxHolder,
  ClosedSpan,
  Match,
  Parsed,
  Spoken,
} from "./castMarkers.ts";

const EMOJI: string = "\uD83D\uDE00";

const scenarioOrder: string[] = [];
const scenarioRows: Map<string, string[]> = new Map<string, string[]>();

function rec(scenario: string, text: string): void {
  let list: string[] | undefined = scenarioRows.get(scenario);
  if (list === undefined) {
    list = [];
    scenarioRows.set(scenario, list);
    scenarioOrder.push(scenario);
  }
  list.push(text);
}

function esc(value: string): string {
  let out: string = "";
  for (let i = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    const code: number = value.charCodeAt(i);
    if (ch === "\"") {
      out += "\\\"";
    } else if (ch === "\\") {
      out += "\\\\";
    } else if (ch === "\n") {
      out += "\\n";
    } else if (ch === "\r") {
      out += "\\r";
    } else if (ch === "\t") {
      out += "\\t";
    } else if (code < 0x20) {
      let digits: string = code.toString(16);
      while (digits.length < 4) {
        digits = "0" + digits;
      }
      out += "\\u" + digits;
    } else {
      out += ch;
    }
  }
  return out;
}

function show(value: string | null): string {
  return value === null ? "<null>" : "[" + value + "]";
}

function rangeStr(ranges: number[][]): string {
  let out: string = "[";
  let first: boolean = true;
  for (const range of ranges) {
    if (!first) {
      out += ",";
    }
    first = false;
    out += range[0].toString() + "-" + range[1].toString();
  }
  return out + "]";
}

function matchStr(list: Match[]): string {
  let out: string = "[";
  let first: boolean = true;
  for (const item of list) {
    if (!first) {
      out += ",";
    }
    first = false;
    out += item.start.toString() + "-" + item.end.toString() + ":" + item.name + "/" + item.voicePoolLabel;
  }
  return out + "]";
}

function spanStr(span: ClosedSpan | null): string {
  return span === null ? "<null>" : span.ordinal.toString() + ":" + span.start.toString() + "-" + span.endExclusive.toString();
}

function core(text: string): string {
  const blank: string = CastMarkers.blank(text);
  const stripped: string = CastMarkers.strip(text);
  const spoken: Spoken = CastMarkers.stripKeepingOffsets(text);
  return "in=" + show(text) +
    " len=" + text.length.toString() +
    " blank=" + show(blank) + "/" + blank.length.toString() +
    " strip=" + show(stripped) + "/" + stripped.length.toString() +
    " spoken=" + show(spoken.text) + "/" + spoken.text.length.toString() +
    " ranges=" + rangeStr(CastMarkers.markerRanges(text)) +
    " matches=" + matchStr(CastMarkers.findMarkers(text));
}

function trackerRows(text: string, out: string[]): void {
  const tracker: CastQuoteTracker = new CastQuoteTracker();
  for (let index = 0; index < text.length; index++) {
    const ch: string = text.charAt(index);
    const hit: boolean = tracker.feed(ch);
    out.push(
      "i=" + index.toString() + " ch=" + ch + " hit=" + hit.toString() +
        " ord=" + tracker.lastCastOrdinal.toString() +
        " span=" + spanStr(tracker.lastClosedSpan),
    );
  }
  out.push("fed=" + tracker.fedCharacters.toString() + " lastOrd=" + tracker.lastCastOrdinal.toString());
}

function longParagraph(): string {
  let out: string = "";
  const unit: string = "他抬头看了看天，“要下雨了”，然后说：“走吧。”她没有回答，只是把伞递过去。";
  for (let i = 0; i < 10; i++) {
    out += "第" + (i + 1).toString() + "段：";
    out += unit;
  }
  out += "<<旁白（叙述）>>最后一句。";
  return out;
}

function stampRows(text: string, base: number, out: string[]): void {
  const spoken: Spoken = CastMarkers.stripKeepingOffsets(text, base);
  out.push(
    "base=" + base.toString() + " len=" + text.length.toString() +
      " spokenLen=" + spoken.text.length.toString() +
      " spoken=" + show(spoken.text),
  );
  const low: number = -2;
  const high: number = spoken.text.length + 2;
  for (let index = low; index <= high; index++) {
    out.push("base=" + base.toString() + " i=" + index.toString() + " -> " + spoken.storedOf(index).toString());
  }
}

// s01 空文本
{
  rec("s01_empty_text", core(""));
  const parsed: Parsed | null = CastMarkers.parse("");
  rec("s01_empty_text", "parse([])=" + show(parsed === null ? null : parsed.name + "/" + parsed.voicePoolLabel));
  rec("s01_empty_text", "validName([])=" + CastMarkers.isValidName("").toString());
  rec("s01_empty_text", "markerText([],[])=" + show(CastMarkers.markerText("", "")));
  rec("s01_empty_text", "labelOf([],[])=" + show(CastMarkers.labelOf("", "")));
  const trackerA: CastQuoteTracker = new CastQuoteTracker();
  const injectedA: string = CastMarkers.injectParagraph("", trackerA, new Map<number, string>([[0, "<<甲>>"]]));
  rec("s01_empty_text", "inject(empty,labels=1)=" + show(injectedA) + " fed=" + trackerA.fedCharacters.toString());
  const trackerB: CastQuoteTracker = new CastQuoteTracker();
  const injectedB: string = CastMarkers.injectParagraph("", trackerB, new Map<number, string>());
  rec("s01_empty_text", "inject(empty,labels=0)=" + show(injectedB) + " fed=" + trackerB.fedCharacters.toString());
  rec(
    "s01_empty_text",
    "quotePairs=" + CastMarkers.QuotePairs.length.toString() +
      " closeOnly=" + CastMarkers.CloseOnlyQuotes.size.toString() +
      " singleOpens=" + CastMarkers.SingleQuoteOpens.size.toString(),
  );
}

// s02 纯标点
{
  const inputs: string[] = ["，。！？…；：", "……", "!!!???", "　", "　　", "—…—", "（）【】〈〉"];
  for (const text of inputs) {
    rec("s02_pure_punctuation", core(text));
  }
}

// s03 长段分块
{
  const para: string = longParagraph();
  const whole: Spoken = CastMarkers.stripKeepingOffsets(para);
  rec(
    "s03_long_paragraph",
    "para len=" + para.length.toString() + " spokenLen=" + whole.text.length.toString() +
      " ranges=" + rangeStr(CastMarkers.markerRanges(para)) +
      " matches=" + CastMarkers.findMarkers(para).length.toString(),
  );
  rec(
    "s03_long_paragraph",
    "whole storedOf(0)=" + whole.storedOf(0).toString() +
      " storedOf(mid)=" + whole.storedOf(Math.floor(whole.text.length / 2)).toString() +
      " storedOf(len)=" + whole.storedOf(whole.text.length).toString() +
      " storedOf(len+5)=" + whole.storedOf(whole.text.length + 5).toString(),
  );
  const chunkSize: number = 40;
  const tracker: CastQuoteTracker = new CastQuoteTracker();
  let base: number = 0;
  while (base < para.length) {
    const until: number = base + chunkSize > para.length ? para.length : base + chunkSize;
    const chunk: string = para.substring(base, until);
    const spoken: Spoken = CastMarkers.stripKeepingOffsets(chunk, base);
    for (let i = 0; i < chunk.length; i++) {
      tracker.feed(chunk.charAt(i));
    }
    rec(
      "s03_long_paragraph",
      "chunkBase=" + base.toString() + " chunkLen=" + chunk.length.toString() +
        " spokenLen=" + spoken.text.length.toString() +
        " first=" + spoken.storedOf(0).toString() +
        " last=" + spoken.storedOf(spoken.text.length).toString() +
        " fed=" + tracker.fedCharacters.toString() +
        " lastOrd=" + tracker.lastCastOrdinal.toString(),
    );
    base = until;
  }
  const probeBase: number = 80;
  const probeChunk: string = para.substring(probeBase, probeBase + chunkSize);
  const probe: Spoken = CastMarkers.stripKeepingOffsets(probeChunk, probeBase);
  let text: string = "";
  let prev: number = -1;
  let monotonic: boolean = true;
  let inRange: boolean = true;
  const probeLen: number = probe.text.length;
  for (let index = 0; index <= probeLen; index++) {
    const mapped: number = probe.storedOf(index);
    if (mapped < prev) {
      monotonic = false;
    }
    if (mapped < probeBase || mapped > probeBase + probeChunk.length) {
      inRange = false;
    }
    prev = mapped;
    if (index % 8 === 0 || index === probeLen) {
      text += index.toString() + "->" + mapped.toString() + " ";
    }
  }
  rec(
    "s03_long_paragraph",
    "probeBase=" + probeBase.toString() + " monotonic=" + monotonic.toString() + " inRange=" + inRange.toString() +
      " map=" + show(text.trim()),
  );
}

// s04 全角/半角混排
{
  const inputs: string[] = [
    "他说：abc 123，ＡＢＣ！１２３。",
    "<<李雷（男声）>> abc <<韩梅梅>> １２３",
    "「引号」『双层』“弯引号”'直引号'",
    "　全角空格　段首<<甲>>尾巴",
  ];
  for (const text of inputs) {
    rec("s04_width_mix", core(text));
  }
  rec(
    "s04_width_mix",
    "fullwidthLen=" + "Ａ".length.toString() + " asciiLen=" + "A".length.toString() + " cjkLen=" + "中".length.toString(),
  );
}

// s05 emoji 代理对
{
  const inputs: string[] = [
    EMOJI + "<<甲>>",
    "a" + EMOJI + "<<乙（池）>>" + EMOJI,
    EMOJI + EMOJI + EMOJI,
    "<<甲>>" + EMOJI + "<<乙>>",
    "脸" + EMOJI + "字" + EMOJI + "尾",
  ];
  for (const text of inputs) {
    rec("s05_emoji_surrogate", core(text) + " units=" + text.length.toString());
  }
  const text: string = EMOJI + "<<甲>>" + EMOJI;
  const spoken: Spoken = CastMarkers.stripKeepingOffsets(text);
  let mapping: string = "";
  const limit: number = spoken.text.length + 1;
  for (let index = 0; index <= limit; index++) {
    mapping += index.toString() + "->" + spoken.storedOf(index).toString() + " ";
  }
  rec(
    "s05_emoji_surrogate",
    "in=" + show(text) + " len=" + text.length.toString() +
      " spoken=" + show(spoken.text) + "/" + spoken.text.length.toString() +
      " map=" + show(mapping.trim()),
  );
}

// s06 连续标记合并
{
  const inputs: string[] = [
    "<<甲>><<乙>>",
    "前<<甲>><<乙>>后",
    "<<甲（池1）>><<乙（池2）>><<丙>>",
    "<<甲>> <<乙>>",
    "<<甲>><<甲>>",
    "<<甲>><<乙>><<丙>><<丁>>",
  ];
  for (const text of inputs) {
    rec("s06_adjacent_markers", core(text));
  }
  rec(
    "s06_adjacent_markers",
    "adjacentBlankSame=" + (CastMarkers.blank("<<甲>><<乙>>") === " ".repeat(12)).toString() +
      " adjacentStripEmpty=" + (CastMarkers.strip("<<甲>><<乙>>") === "").toString(),
  );
}

// s07 边界恰好落在标记内
{
  const text: string = "开头<<甲（男声）>>中间<<乙>>结尾";
  const rows: string[] = [];
  stampRows(text, 0, rows);
  for (const row of rows) {
    rec("s07_boundary_inside_marker", row);
  }
  const rowsBase: string[] = [];
  stampRows(text, 1000, rowsBase);
  for (const row of rowsBase) {
    rec("s07_boundary_inside_marker", row);
  }
}

// s08 markerRanges / findMarkers
{
  const inputs: string[] = [
    "<<甲>>",
    "<<甲（池）>>",
    "<<甲.池>>",
    "<<甲,池>>",
    "<<甲、池>>",
    "<<甲乙丙_丁>>",
    "<<甲（池>>",
    "<<（池）>>",
    "<<>>",
    "<< >>",
    "abc<<甲>>def",
    "<<甲>><<乙>>",
    "<<" + "名".repeat(24) + ">>",
    "<<" + "名".repeat(25) + ">>",
  ];
  for (const text of inputs) {
    rec(
      "s08_marker_ranges",
      "in=" + show(text) + " len=" + text.length.toString() +
        " ranges=" + rangeStr(CastMarkers.markerRanges(text)) +
        " matches=" + matchStr(CastMarkers.findMarkers(text)),
    );
  }
}

// s09 名字合法性 / 标记生成 / 解析
{
  const names: string[] = [
    "甲", " 乙 ", "丙".repeat(24), "丁".repeat(25), "戊（池）", "己&", "", " ",
    "庚.池", "辛|壬", "癸，子", "丑’寅",
    // NO-BREAK 空白三种：纯空白名、前导、尾随（Kotlin Char.isWhitespace 全口径必须裁掉它们）
    "\u00A0", "\u2007", "\u202F",
    "\u00A0甲", "\u2007乙", "\u202F丙",
    "甲\u00A0", "乙\u2007", "丙\u202F",
  ];
  for (const name of names) {
    rec(
      "s09_name_and_parse",
      "name=" + show(name) +
        " valid=" + CastMarkers.isValidName(name).toString() +
        " markerText=" + show(CastMarkers.markerText(name, "男声")) +
        " labelOf=" + show(CastMarkers.labelOf(name, "男声")),
    );
  }
  const pools: string[] = [
    "", " ", "女声", "池".repeat(12), "池".repeat(13),
    "\u00A0", "\u2007", "\u202F", "\u00A0女声", "女声\u2007",
  ];
  for (const pool of pools) {
    rec(
      "s09_name_and_parse",
      "name=[甲] pool=" + show(pool) +
        " markerText=" + show(CastMarkers.markerText("甲", pool)) +
        " labelOf=" + show(CastMarkers.labelOf("甲", pool)),
    );
  }
  const parses: string[] = ["<<甲>>", "<<甲（池）>>", "<<甲.池>>", "<<甲,池>>", "  <<甲>>  ", "abc<<甲>>def", "<<甲", "无标记", "<<>>"];
  for (const text of parses) {
    const parsed: Parsed | null = CastMarkers.parse(text);
    rec(
      "s09_name_and_parse",
      "parse in=" + show(text) + " out=" +
        (parsed === null ? "<null>" : show(parsed.name + "/" + parsed.voicePoolLabel)),
    );
  }
  // Kotlin Char.isWhitespace 全口径（28 码点 = Character.isWhitespace || Character.isSpaceChar）：
  // U+00A0 / U+2007 / U+202F 这三个 NO-BREAK 空格只被 isSpaceChar 认，是本切片被复核判
  // 「不等价」的根因之一（旧 golden 里这三个码点出现 0 次），必须逐码点取证。
  const probes: string[] = ["\u00A0", "\u2007", "\u202F"];
  for (const cp of probes) {
    const code: string = codeLabel(cp);
    const parsedCp: Parsed | null = CastMarkers.parse("<<" + cp + ">>");
    rec(
      "s09_name_and_parse",
      "ws " + code +
        " validName=" + CastMarkers.isValidName(cp).toString() +
        " parse=[<<" + cp + ">>] -> " +
        (parsedCp === null ? "<null>" : show(parsedCp.name + "/" + parsedCp.voicePoolLabel)) +
        " find=[<<" + cp + "甲>>] -> " + matchStr(CastMarkers.findMarkers("<<" + cp + "甲>>")) +
        " find=[<<甲" + cp + ">>] -> " + matchStr(CastMarkers.findMarkers("<<甲" + cp + ">>")) +
        " labelOf=[甲," + code + "] " + show(CastMarkers.labelOf("甲", cp)) +
        " markerText=[甲," + code + "] " + show(CastMarkers.markerText("甲", cp)),
    );
  }
}

// s10 blank 与 strip 的偏移差
{
  const inputs: string[] = ["<<甲>>台词", "台词<<甲>>", "a<<甲>>b<<乙>>c", "<<甲>><<乙>>"];
  for (const text of inputs) {
    const blank: string = CastMarkers.blank(text);
    const stripped: string = CastMarkers.strip(text);
    rec(
      "s10_blank_vs_strip",
      "in=" + show(text) + " len=" + text.length.toString() +
        " blankLen=" + blank.length.toString() + " blankSameLen=" + (blank.length === text.length).toString() +
        " stripLen=" + stripped.length.toString() +
        " removed=" + (text.length - stripped.length).toString() +
        " blank=" + show(blank) + " strip=" + show(stripped),
    );
  }
}

// s11 引号跟踪器
{
  const inputs: string[] = ["“甲”", "“甲”‘乙’", "「外『内』外」", "\"a\" 'b'", "无引号，。", "“甲“乙””"];
  for (const text of inputs) {
    const out: string[] = [];
    trackerRows(text, out);
    for (const row of out) {
      rec("s11_quote_tracker", "in=" + show(text) + " " + row);
    }
  }
}

// s12 漏半边引号
{
  const inputs: string[] = ["“漏半边’后”", "「外『内』", "“a‘b”", "‘甲’“乙”", "“甲””", "「甲『乙』」"];
  for (const text of inputs) {
    const out: string[] = [];
    trackerRows(text, out);
    for (const row of out) {
      rec("s12_quote_tracker_mismatch", "in=" + show(text) + " " + row);
    }
  }
}

// s13 注入
{
  const para: string = "“甲好。”他说。“乙来。”（旁白）“丙也来。”";
  const labels: Map<number, string> = new Map<number, string>([[0, "<<甲（男声）>>"], [2, "<<乙（女声）>>"]]);
  const trackerA: CastQuoteTracker = new CastQuoteTracker();
  const inserted: string[] = [];
  const outA: string = CastMarkers.injectParagraph(para, trackerA, labels, (index: number, length: number): void => {
    inserted.push(index.toString() + "+" + length.toString());
  });
  rec(
    "s13_inject_paragraph",
    "in=" + show(para) + " out=" + show(outA) + " len=" + outA.length.toString() +
      " fed=" + trackerA.fedCharacters.toString() +
      " insert=" + show(inserted.join(",")),
  );
  const trackerB: CastQuoteTracker = new CastQuoteTracker();
  const outB: string = CastMarkers.injectParagraph(para, trackerB, new Map<number, string>());
  rec(
    "s13_inject_paragraph",
    "emptyLabels out=" + show(outB) + " fed=" + trackerB.fedCharacters.toString() +
      " sameFed=" + (trackerA.fedCharacters === trackerB.fedCharacters).toString(),
  );
  const trackerC: CastQuoteTracker = new CastQuoteTracker();
  const outC: string = CastMarkers.injectParagraph("没有引号也没有标记。", trackerC, labels);
  rec("s13_inject_paragraph", "noQuotes out=" + show(outC) + " fed=" + trackerC.fedCharacters.toString());
  const trackerD: CastQuoteTracker = new CastQuoteTracker();
  const outD: string = CastMarkers.injectParagraph(
    "“仅第一句”",
    trackerD,
    new Map<number, string>([[5, "<<缺号>>"]]),
  );
  rec("s13_inject_paragraph", "ordinalMiss out=" + show(outD) + " fed=" + trackerD.fedCharacters.toString());
  const trackerE: CastQuoteTracker = new CastQuoteTracker();
  const markerLabel: string | null = CastMarkers.markerText("甲", "男声");
  const outE: string = CastMarkers.injectParagraph(
    para,
    trackerE,
    new Map<number, string>([[0, markerLabel === null ? "" : markerLabel]]),
  );
  rec("s13_inject_paragraph", "markerTextLabel out=" + show(outE));
}

// s14 自定义符号
{
  const syntaxNames: string[] = ["parens", "brackets", "carets"];
  const syntaxes: CastSyntax[] = [
    new CastSyntax("((", "))", "<", ">"),
    new CastSyntax("[", "]", "{", "}"),
    new CastSyntax("^", "-", "<", ">"),
  ];
  for (let i = 0; i < syntaxes.length; i++) {
    const syntax: CastSyntax = syntaxes[i];
    const sample: string = syntax.markerText("甲", "池") === null ? "" : syntax.markerText("甲", "池") as string;
    const sampleRanges: number[][] = [];
    for (const span of syntax.allMatches(sample)) {
      sampleRanges.push([span.index, span.index + span.length]);
    }
    rec(
      "s14_custom_syntax",
      "kind=" + syntaxNames[i] +
        " ranges=" + rangeStr(sampleRanges) +
        " markerText=" + show(syntax.markerText("甲", "池")) +
        " labelOf=" + show(syntax.labelOf("甲", "池")) +
        " validBracket=" + syntax.isValidName("(").toString() +
        " validPlain=" + syntax.isValidName("甲").toString(),
    );
    const generated: string | null = syntax.markerText("乙", "女声");
    const parsedPair: string = generated === null
      ? "<null>"
      : show(pairOf(syntax.parse(generated)));
    rec("s14_custom_syntax", "kind=" + syntaxNames[i] + " parse=[" + (generated === null ? "" : generated) + "] -> " + parsedPair);
  }
  const saved: CastSyntax = CastSyntaxHolder.current;
  CastSyntaxHolder.current = new CastSyntax("((", "))", "<", ">");
  rec(
    "s14_custom_syntax",
    "holderForward markerText=" + show(CastMarkers.markerText("甲", "池")) +
      " labelOf=" + show(CastMarkers.labelOf("甲", "池")) +
      " blank=" + show(CastMarkers.blank("a(甲<池>)b")) +
      " strip=" + show(CastMarkers.strip("a(甲<池>)b")) +
      " ranges=" + rangeStr(CastMarkers.markerRanges("a(甲<池>)b")),
  );
  CastSyntaxHolder.current = saved;
  rec("s14_custom_syntax", "holderRestored=" + show(CastMarkers.blank("a<<甲>>b")));
}

function pairOf(pair: CastPair | null): string | null {
  return pair === null ? null : pair.first + "/" + pair.second;
}

// s15 Spoken.passThrough
{
  const base0: Spoken = Spoken.passThrough("abc");
  const base5: Spoken = Spoken.passThrough("abc", 5);
  let mapping: string = "";
  for (let index = -3; index <= 10; index++) {
    mapping += index.toString() + "->" + base0.storedOf(index).toString() + "/" + base5.storedOf(index).toString() + " ";
  }
  rec("s15_passthrough", "text=" + show(base5.text) + " map(-3..10)=" + show(mapping.trim()));
}

// s16 无标记文本
{
  const text: string = "没有标记的普通段落。";
  const bases: number[] = [0, 7];
  for (const base of bases) {
    const spoken: Spoken = CastMarkers.stripKeepingOffsets(text, base);
    let mapping: string = "";
    for (let index = -3; index <= text.length + 3; index++) {
      mapping += index.toString() + "->" + spoken.storedOf(index).toString() + " ";
    }
    rec(
      "s16_no_marker",
      "base=" + base.toString() + " text=" + show(spoken.text) +
        " noMarkerSame=" + (spoken.text === text).toString() +
        " map=" + show(mapping.trim()),
    );
  }
}

// s17 emoji 名字（星面计数）：Java 正则量词按**码点**计，JS 无 u 标志时按 code unit 计。
// 13 个 emoji = 26 code unit 但只有 13 码点，故 {1,24} 必须匹配（本切片第二处「不等价」根因）。
{
  const candidates: string[][] = [
    ["e12", EMOJI.repeat(12)],
    ["e13", EMOJI.repeat(13)],
    ["e24", EMOJI.repeat(24)],
    ["e25", EMOJI.repeat(25)],
  ];
  for (const pair of candidates) {
    const name: string = pair[1];
    const found: Match[] = CastMarkers.findMarkers("<<" + name + ">>");
    const parsedEmoji: Parsed | null = CastMarkers.parse("<<" + name + ">>");
    rec(
      "s17_emoji_name",
      "kind=" + pair[0] +
        " units=" + name.length.toString() +
        " codepoints=" + codePointCount(name).toString() +
        " find=[<<" + name + ">>] -> " + matchStr(found) +
        " matchNameLen=" + (found.length === 0 ? "-1" : found[0].name.length.toString()) +
        " parse=" + (parsedEmoji === null ? "<null>" : parsedEmoji.name.length.toString() + "/" + parsedEmoji.voicePoolLabel) +
        " validName=" + CastMarkers.isValidName(name).toString() +
        " markerText=" + show(CastMarkers.markerText(name, "池")),
    );
  }
}

/** Kotlin String.format("U+%04X", code)。 */
function codeLabel(value: string): string {
  let hex: string = value.charCodeAt(0).toString(16).toUpperCase();
  while (hex.length < 4) {
    hex = "0" + hex;
  }
  return "U+" + hex;
}

/** Kotlin String.codePointCount(0, length)。 */
function codePointCount(value: string): number {
  return Array.from(value).length;
}

// 渲染（与 Main.kt 的 render 同形：手写 JSON，避免 JSON.stringify 的转义口径差异）
let json: string = "[";
let firstScenario: boolean = true;
for (const name of scenarioOrder) {
  const rows: string[] = scenarioRows.get(name) as string[];
  if (!firstScenario) {
    json += ",";
  }
  firstScenario = false;
  json += "{\"scenario\":\"" + esc(name) + "\",\"pages\":[";
  for (let i = 0; i < rows.length; i++) {
    if (i > 0) {
      json += ",";
    }
    json += "{\"text\":\"" + esc(rows[i]) + "\"}";
  }
  json += "]}";
}
json += "]";
process.stdout.write(json + "\n");
