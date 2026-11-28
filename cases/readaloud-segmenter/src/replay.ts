// readaloud-segmenter 的重放 harness：与 harness/Main.kt 逐场景、逐行同构。
// 驱动逻辑（造段落、拼输出行、转义、百分比）与 Main.kt 一一对应，被测逻辑只在 ./readAloudSegmenter.ts。
import {
  CanonicalSpeechParagraph,
  ContentSplitPolicy,
  RuleBasedSpeechSegmenter,
  SpeechSegmentDraft,
} from "./readAloudSegmenter.ts";

class ScenarioRows {
  readonly scenario: string;
  readonly pages: { text: string }[];

  constructor(scenario: string) {
    this.scenario = scenario;
    this.pages = [];
  }
}

const scenarios: ScenarioRows[] = [];

function rec(scenario: string, row: string): void {
  for (const item of scenarios) {
    if (item.scenario === scenario) {
      item.pages.push({ text: row });
      return;
    }
  }
  const created: ScenarioRows = new ScenarioRows(scenario);
  created.pages.push({ text: row });
  scenarios.push(created);
}

function hex4(value: number): string {
  const digits: string = "0123456789abcdef";
  return "" + digits[(value >> 12) & 0xf] + digits[(value >> 8) & 0xf] +
    digits[(value >> 4) & 0xf] + digits[value & 0xf];
}

function esc(s: string): string {
  let out: string = "";
  for (let i: number = 0; i < s.length; i = i + 1) {
    const code: number = s.charCodeAt(i);
    const c: string = s.charAt(i);
    if (c === "\"") out = out + "\\\"";
    else if (c === "\\") out = out + "\\\\";
    else if (code === 0x0a) out = out + "\\n";
    else if (code === 0x0d) out = out + "\\r";
    else if (code === 0x09) out = out + "\\t";
    else if (code < 0x20 || code === 0x7f) out = out + "\\u" + hex4(code);
    else out = out + c;
  }
  return out;
}

function pct(value: number): number {
  return Math.floor(value * 100 + 0.5);
}

function row(index: number, d: SpeechSegmentDraft): string {
  return "i=" + index +
    " p=" + d.paragraphIndex +
    " s=" + d.start +
    " e=" + d.end +
    " cp=" + d.chapterPosition +
    " role=" + d.roleType +
    " src=" + d.source +
    " conf=" + pct(d.confidence) +
    " emo=" + d.emotion +
    " t=[" + esc(d.text) + "]";
}

function paragraphs(texts: string[], startPosition: number): CanonicalSpeechParagraph[] {
  const list: CanonicalSpeechParagraph[] = [];
  let position: number = startPosition;
  for (let i: number = 0; i < texts.length; i = i + 1) {
    const text: string = texts[i];
    list.push(new CanonicalSpeechParagraph(i, text, position));
    position = position + text.length;
  }
  return list;
}

function run(
  scenario: string,
  label: string,
  list: CanonicalSpeechParagraph[],
  policy: ContentSplitPolicy | null,
): void {
  const segments: SpeechSegmentDraft[] = RuleBasedSpeechSegmenter.segment(list, policy);
  const policyLabel: string = policy === null ? "<null>" : policy.identifier;
  rec(scenario, "case=" + label + " in=" + list.length + " policy=" + policyLabel + " n=" + segments.length);
  for (let i: number = 0; i < segments.length; i = i + 1) {
    rec(scenario, row(i, segments[i]));
  }
}

function sentenceLevel(): ContentSplitPolicy {
  return new ContentSplitPolicy("symbols", ["\u3002", "\uff01", "\uff1f", "\u2026"], true);
}

function paragraphLevel(): ContentSplitPolicy {
  return new ContentSplitPolicy("paragraph", [], false);
}

function pageLevel(): ContentSplitPolicy {
  return new ContentSplitPolicy("page", [], false);
}

const NONE: string[] = [];

// s01 空输入
run("s01_empty", "empty", [], null);
// s02 纯旁白
run("s02_plain_narrator", "plain", paragraphs(["\u4ed6\u8d70\u4e86\u51fa\u53bb\u3002"], 0), null);
// s03 引号台词
run("s03_quoted_speech", "cue_and_quote", paragraphs(["\u4ed6\u8bf4\uff1a\u201c\u4f60\u597d\u3002\u201d"], 0), null);
// s04 未闭合引号跨段续接
run("s04_open_quote_carry", "carry", paragraphs(["\u4ed6\u8bf4\uff1a\u201c\u6211\u5148\u8d70\u4e86", "\u3002\u7136\u540e\u79bb\u5f00\u4e86\u3002\u201d"], 0), null);
// s05 心声提示语
run("s05_thought", "thought_cue", paragraphs(["\u4ed6\u5fc3\u60f3\uff1a\u2018\u8fd9\u4e0b\u5b8c\u4e86\u3002\u2019"], 0), null);
// s06 英文撇号
run("s06_apostrophe", "apostrophe", paragraphs(["\u0022don\u0027t stop,\u0022 he said."], 0), null);
// s07 提示语过长
run("s07_long_cue", "long_cue", paragraphs(["这是一个很长很长很长很长很长很长很长的句子而没有说：后面还有字"], 0), null);
// s08 半角冒号
run("s08_halfwidth_colon", "half_colon", paragraphs(["\u4ed6\u95ee\u9053:\u8d70\u5417\uff1f"], 0), null);
// s09 相邻同角色合并
run("s09_merge_adjacent", "merge", paragraphs(["\u201c\u597d\u3002\u201d\u201c\u8d70\u3002\u201d"], 0), null);
// s10 短引号判旁白并合并
run("s10_short_quote", "short_quote", paragraphs(["\u4ed6\u8bf4\u2018\u55ef\u2019"], 0), null);
// s11 整段划分
run("s11_policy_paragraph", "paragraph_policy", paragraphs(["\u4ed6\u8bf4\uff1a\u201c\u4f60\u597d\u3002\u201d", "", "\u53e6\u4e00\u6bb5\u3002"], 0), paragraphLevel());
// s12 整页划分
run("s12_policy_page", "page_policy", paragraphs(["\u4ed6\u8bf4\uff1a\u201c\u4f60\u597d\u3002\u201d"], 0), pageLevel());
// s13 章节坐标偏移
run("s13_chapter_offset", "offset", paragraphs(["\u7b2c\u4e00\u6bb5\u3002", "\u7b2c\u4e8c\u6bb5\u3002"], 1000), null);
// s14 多种引号对
run("s14_quote_kinds", "kinds", paragraphs(["\u4ed6\u8bf4\u201c\u7532\u201d\uff0c\u5979\u9053\u300c\u4e59\u300d\uff0c\u4ed6\u558a\u300e\u4e19\u300f\u3002"], 0), null);
// s15 段首冒号
run("s15_empty_cue", "empty_cue", paragraphs(["\uff1a\u5f00\u5934\u5c31\u662f\u5192\u53f7"], 0), null);
// s16 显式句级策略
run("s16_sentence_policy", "sentence_policy", paragraphs(["\u4ed6\u8bf4\uff1a\u201c\u4f60\u597d\u3002\u201d"], 0), sentenceLevel());

let out: string = "[";
for (let i: number = 0; i < scenarios.length; i = i + 1) {
  if (i > 0) out = out + ",";
  out = out + "{\"scenario\":\"" + esc(scenarios[i].scenario) + "\",\"pages\":[";
  for (let j: number = 0; j < scenarios[i].pages.length; j = j + 1) {
    if (j > 0) out = out + ",";
    out = out + "{\"text\":\"" + esc(scenarios[i].pages[j].text) + "\"}";
  }
  out = out + "]}";
}
out = out + "]";
process.stdout.write(out + "\n");
