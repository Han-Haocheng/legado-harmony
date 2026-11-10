// 保真重放：读 golden.json 的场景表，用指定实现根目录下的 ContentProcessor 重跑，
// 按 src/Main.kt 的 emit() 形状（[{scenario, pages:[{text, sameTitleRemoved, rules, logs}]}]）
// 输出到 actual.json。
//
// 场景输入逐字复制 src/Main.kt 的 Case(...)（content / chapterTitle / bookName / settings /
// 规则表 / 五个开关 / 缩进 / NBSP / 缓存 / 转换器 全部一致）；golden 里有、这里没有的场景 → 直接失败，
// 避免「没得比就通过」。
//
// 运行：node replay.ts [golden.json] [actual.json] [implRoot]
//   默认 implRoot = ts（TS 转写产物）；传 ets-parity 即对 ArkTS 版（.ets 文本副本）做同一份重放。

import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { ReplaceRule } from "./ts/model/ReplaceRule.ts";

interface GoldenEntry {
  scenario: string;
  pages: { text: string; sameTitleRemoved: boolean; rules: string; logs: string }[];
}

interface ChineseConverter {
  convert(text: string, type: number): string;
}

interface BookLike {
  name: string;
  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean;
  getReSegment(): boolean;
}

interface SettingsSnapshot {
  chineseConverterType: number;
  adaptSpecialStyle: boolean;
  replaceEnableDefault: boolean;
}

class BookModel implements BookLike {
  name: string;
  isEpub: boolean = false;
  isImage: boolean = false;
  private readonly useReplaceRule: boolean | null;
  private readonly reSegment: boolean;

  constructor(name: string, useReplaceRule: boolean | null, reSegment: boolean) {
    this.name = name;
    this.useReplaceRule = useReplaceRule;
    this.reSegment = reSegment;
  }

  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean {
    if (this.useReplaceRule !== null) return this.useReplaceRule;
    if (this.isImage || this.isEpub) return false;
    return defaultReplaceEnabled;
  }

  getReSegment(): boolean {
    return this.reSegment;
  }
}

const T2S_MAP: Map<string, string> = new Map<string, string>([
  ["這", "这"], ["裡", "里"], ["個", "个"], ["開", "开"],
  ["學", "学"], ["啟", "启"], ["東", "东"],
]);

class T2sConverter implements ChineseConverter {
  convert(text: string, type: number): string {
    if (type !== 1) return text;
    let out: string = "";
    for (let i = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      const mapped: string | undefined = T2S_MAP.get(ch);
      out += mapped !== undefined ? mapped : ch;
    }
    return out;
  }
}

class ThrowingConverter implements ChineseConverter {
  convert(text: string, type: number): string {
    throw new Error("词典未就绪");
  }
}

const DEFAULT_SETTINGS: SettingsSnapshot = { chineseConverterType: 0, adaptSpecialStyle: false, replaceEnableDefault: true };

function rule(
  name: string,
  pattern: string,
  replacement: string,
  isRegex: boolean = true,
  scopeTitle: boolean = false,
  scopeContent: boolean = true,
  order: number = 0,
): ReplaceRule {
  return new ReplaceRule({
    name: name, pattern: pattern, replacement: replacement,
    isRegex: isRegex, scopeTitle: scopeTitle, scopeContent: scopeContent, order: order,
  });
}

interface CaseInput {
  name: string;
  content: string;
  chapterTitle?: string;
  bookName?: string;
  settings?: SettingsSnapshot;
  titleRules?: ReplaceRule[];
  contentRules?: ReplaceRule[];
  includeTitle?: boolean;
  useReplace?: boolean;
  chineseConvert?: boolean;
  reSegment?: boolean;
  bookReSegment?: boolean;
  paragraphIndent?: string | null;
  isAndroid8?: boolean;
  cachedFileNames?: Set<string>;
  converter?: ChineseConverter | null;
  bookUseReplaceRule?: boolean | null;
}

const FILE_NAME: string = "00000-7f3a.nr";

// 与 src/Main.kt 的 Case(...) 一一对应（顺序、输入、规则、开关全同）。
const CASES: CaseInput[] = [
  { name: "s01_empty_content", content: "" },
  { name: "s02_title_only", content: "第一章 开始" },
  { name: "s03_null_sentinel", content: "null" },
  {
    name: "s04_title_then_replace",
    content: "第一章 开始\n这是<bad>内容。",
    contentRules: [rule("删标记", "<bad>", "", false)],
  },
  {
    name: "s05_rules_no_match",
    content: "第一章 开始\n干净正文。",
    contentRules: [rule("不命中", "不存在", "X")],
  },
  {
    name: "s06_display_title_fallback",
    content: "[第一章 开始]\n正文。",
    chapterTitle: "[第一章 开始]",
    contentRules: [rule("标题方括号", "^\\[(.*)\\]$", "$1")],
  },
  {
    name: "s07_convert_then_replace",
    content: "第一章\n這裡開啟了東西。",
    chapterTitle: "第一章",
    settings: { chineseConverterType: 1, adaptSpecialStyle: false, replaceEnableDefault: true },
    contentRules: [rule("开启", "开启", "打开", false)],
    converter: new T2sConverter(),
  },
  {
    name: "s08_convert_throws",
    content: "第一章\n這裡開啟了東西。",
    settings: { chineseConverterType: 1, adaptSpecialStyle: false, replaceEnableDefault: true },
    contentRules: [rule("开启", "开启", "打开", false)],
    includeTitle: false,
    converter: new ThrowingConverter(),
  },
  {
    name: "s09_rule_chain",
    content: "第一章\n甲乙。",
    chapterTitle: "第一章",
    contentRules: [
      rule("链甲", "甲", "乙", false, false, true, 1),
      rule("链乙", "乙", "丙", false, false, true, 2),
    ],
  },
  {
    name: "s10_rule_unchanged",
    content: "第一章\n一二三",
    chapterTitle: "第一章",
    contentRules: [rule("无变化", "一", "一", false)],
  },
  {
    name: "s11_empty_pattern",
    content: "第一章\n正文。",
    chapterTitle: "第一章",
    contentRules: [rule("空模式", "", "X", false)],
  },
  {
    name: "s12_regex_group_ref",
    content: "第一章\n第12章第345节",
    chapterTitle: "第一章",
    contentRules: [rule("加括号", "(\\d+)", "[$1]")],
  },
  {
    name: "s13_include_title_false",
    content: "第一章 开始\n第一段\n第二段",
    includeTitle: false,
  },
  {
    name: "s14_resegment_on",
    content: "第一章 开始\n第一段没有结束\n第二段接上。",
    bookReSegment: true,
  },
  {
    name: "s15_nbsp_android8",
    content: "第一章\n甲\u00A0乙",
    chapterTitle: "第一章",
    isAndroid8: true,
  },
  {
    name: "s16_usehtml",
    content: "第一章\n<usehtml><p>甲&amp;乙</p></usehtml>正文<bad>尾",
    settings: { chineseConverterType: 0, adaptSpecialStyle: true, replaceEnableDefault: true },
    contentRules: [rule("删标记", "<bad>", "", false)],
  },
  { name: "s17_ideographic_space_prefix", content: "　第一章 开始\n正文" },
  { name: "s18_trim_lines", content: "第一章 开始\n　行一 \t\n行二\u00A0" },
  {
    name: "s19_use_replace_false",
    content: "開學第一天\n正文<bad>尾",
    chapterTitle: "開學第一天",
    settings: { chineseConverterType: 1, adaptSpecialStyle: false, replaceEnableDefault: true },
    contentRules: [rule("删标记", "<bad>", "", false)],
    useReplace: false,
    converter: new T2sConverter(),
  },
  { name: "s20_empty_book_name", content: "第一章 开始\n正文", bookName: "" },
  { name: "s21_punct_prefix", content: "【 第一章 开始 】\n正文" },
  {
    name: "s22_cache_skip",
    content: "第一章 开始\n正文",
    cachedFileNames: new Set<string>([FILE_NAME]),
  },
  {
    name: "s23_title_conversion",
    content: "開學第一天\n正文",
    chapterTitle: "開學第一天",
    settings: { chineseConverterType: 1, adaptSpecialStyle: false, replaceEnableDefault: true },
    converter: new T2sConverter(),
  },
  {
    name: "s24_indent_override",
    content: "第一章 开始\n正文",
    includeTitle: false,
    paragraphIndent: "",
  },
  {
    name: "s25_js_literal_rule",
    content: "第一章\n甲",
    chapterTitle: "第一章",
    contentRules: [rule("字面量 JS 文本", "甲", "@js: result + '乙'", false)],
  },
  {
    name: "s25b_js_regex_unsupported",
    content: "第一章\n甲",
    chapterTitle: "第一章",
    contentRules: [rule("JS 规则", "甲", "@js: result + '乙'", true)],
  },
  {
    name: "s26_book_disables_replace",
    content: "第一章 开始\n这是<bad>内容。",
    contentRules: [rule("删标记", "<bad>", "", false)],
    bookUseReplaceRule: false,
  },
];

const here: string = dirname(fileURLToPath(import.meta.url));
const goldenPath: string = process.argv[2] !== undefined ? process.argv[2] : join(here, "golden.json");
const actualPath: string = process.argv[3] !== undefined ? process.argv[3] : join(here, "actual.json");
const implRoot: string = process.argv[4] !== undefined ? process.argv[4] : "ts";
const implUrl: string = pathToFileURL(resolve(here, implRoot, "service", "ContentProcessor.ts")).href;

const module = (await import(implUrl)) as { ContentProcessor: any };
const ContentProcessor = module.ContentProcessor;

const golden: GoldenEntry[] = JSON.parse(readFileSync(goldenPath, "utf8")) as GoldenEntry[];
const byName: Map<string, CaseInput> = new Map<string, CaseInput>();
for (const item of CASES) byName.set(item.name, item);

const actual: object[] = [];
for (const entry of golden) {
  const input: CaseInput | undefined = byName.get(entry.scenario);
  if (input === undefined) {
    throw new Error("golden 里的场景没有对应的重放输入：" + entry.scenario);
  }
  const logs: string[] = [];
  const processor = new ContentProcessor({
    book: new BookModel(
      input.bookName !== undefined ? input.bookName : "测试书",
      input.bookUseReplaceRule !== undefined ? input.bookUseReplaceRule : null,
      input.bookReSegment !== undefined ? input.bookReSegment : false,
    ),
    chapter: { title: input.chapterTitle !== undefined ? input.chapterTitle : "第一章 开始", index: 0 },
    settings: input.settings !== undefined ? input.settings : DEFAULT_SETTINGS,
    titleReplaceRules: input.titleRules !== undefined ? input.titleRules : [],
    contentReplaceRules: input.contentRules !== undefined ? input.contentRules : [],
    removeSameTitleCache: input.cachedFileNames !== undefined ? input.cachedFileNames : new Set<string>(),
    chapterFileName: FILE_NAME,
    defaultParagraphIndent: "　　",
    chineseConverter: input.converter !== undefined ? input.converter : null,
    isAndroid8: input.isAndroid8 !== undefined ? input.isAndroid8 : false,
    logger: (message: string): void => {
      logs.push(message);
    },
  });
  const result = processor.getContent(
    input.content,
    input.includeTitle !== undefined ? input.includeTitle : true,
    input.useReplace !== undefined ? input.useReplace : true,
    input.chineseConvert !== undefined ? input.chineseConvert : true,
    input.reSegment !== undefined ? input.reSegment : true,
    input.paragraphIndent !== undefined ? input.paragraphIndent : null,
  );
  actual.push({
    scenario: entry.scenario,
    pages: [{
      text: (result.contents as string[]).join("\n"),
      sameTitleRemoved: result.sameTitleRemoved,
      rules: (result.effectiveReplaceRules as ReplaceRule[]).map((r: ReplaceRule): string => r.name).join("|"),
      logs: logs.join("\n"),
    }],
  });
}

writeFileSync(actualPath, JSON.stringify(actual) + "\n", "utf8");
console.log("replay: " + actual.length + " 个场景  impl=" + implRoot + "  -> " + actualPath);
