// 阶段 2 重放：读 golden.json 的 14 个场景，用与 Main.kt 完全相同的规则重跑 applyReplaceRules，
// 输出 [{ scenario, result }] 到 actual.json（命令行第 1 个参数，默认 ./actual.json）。
// 运行：node replay.ts [actual.json 路径]

import { readFileSync, writeFileSync } from "node:fs";
import { ReplaceRule } from "./ts/ReplaceRule.ts";
import { applyReplaceRules } from "./ts/ReplaceRuleEngine.ts";

interface GoldenEntry {
  scenario: string;
  result: string;
}

interface ReplayScenario {
  text: string;
  rules: ReplaceRule[];
  forTitle: boolean;
}

/** 对应 Main.kt 里的 rule(...) 便捷构造：默认 isRegex=true, order=0, scopeTitle=false, scopeContent=true。 */
interface RuleArgs {
  name: string;
  pattern: string;
  replacement: string;
  isRegex?: boolean;
  order?: number;
  scopeTitle?: boolean;
  scopeContent?: boolean;
  isEnabled?: boolean;
}

function rule(args: RuleArgs): ReplaceRule {
  return new ReplaceRule({
    name: args.name,
    pattern: args.pattern,
    replacement: args.replacement,
    isRegex: args.isRegex ?? true,
    order: args.order ?? 0,
    scopeTitle: args.scopeTitle ?? false,
    scopeContent: args.scopeContent ?? true,
    isEnabled: args.isEnabled ?? true,
  });
}

const scenarios: Map<string, ReplayScenario> = new Map<string, ReplayScenario>();

function scenario(name: string, text: string, rules: ReplaceRule[], forTitle: boolean = false): void {
  scenarios.set(name, { text: text, rules: rules, forTitle: forTitle });
}

scenario("r1_regex_global", "广告A 正文 广告B 正文 广告C",
  [rule({ name: "去广告", pattern: "广告[A-C]", replacement: "", order: 1 })]);

scenario("r2_group_ref", "第12章 开始 第345章 结束",
  [rule({ name: "章节号", pattern: "第(\\d+)章", replacement: "第 $1 节", order: 1 })]);

scenario("r3_literal_meta", "价格 a.b.c 和 aXbYc",
  [rule({ name: "字面量", pattern: "a.b.c", replacement: "[点]", isRegex: false, order: 1 })]);

scenario("r4_ordered", "aaa bbb ccc",
  [rule({ name: "第二条", pattern: "X", replacement: "Y", order: 2 }),
   rule({ name: "第一条", pattern: "bbb", replacement: "X", order: 1 })]);

scenario("r5_disabled", "保留 删除我 保留",
  [rule({ name: "禁用", pattern: "删除我", replacement: "", order: 1, isEnabled: false })]);

scenario("r6_scope_title", "标题里的词 正文里的词",
  [rule({ name: "标题专用", pattern: "词", replacement: "字", order: 1, scopeTitle: true, scopeContent: false })], true);

scenario("r6_scope_content", "标题里的词 正文里的词",
  [rule({ name: "标题专用", pattern: "词", replacement: "字", order: 1, scopeTitle: true, scopeContent: false })], false);

scenario("r7_empty_pattern", "内容不变",
  [rule({ name: "空", pattern: "", replacement: "x", order: 1 })]);

scenario("r8_invalid_regex", "内容不变",
  [rule({ name: "坏正则", pattern: "([", replacement: "x", order: 1 })]);

scenario("r9_newlines", "第一行\n\n第二行   多余空格\n第三行",
  [rule({ name: "多空行", pattern: "\n{2,}", replacement: "\n", order: 1 }),
   rule({ name: "多空格", pattern: " {2,}", replacement: " ", order: 2 })]);

scenario("r10_cjk", "他说：“你好……”然后走了。",
  [rule({ name: "中文引号", pattern: "[“”]", replacement: "\"", order: 1 })]);

scenario("r11_greedy", "<p>段落一</p><p>段落二</p>",
  [rule({ name: "去标签", pattern: "<p>(.*?)</p>", replacement: "$1\n", order: 1 })]);

scenario("r12_dollar", "价格100元",
  [rule({ name: "美元符", pattern: "100", replacement: "\\$100", order: 1 })]);

scenario("r13_backreference", "abc123def456",
  [rule({ name: "数字加括号", pattern: "(\\d+)", replacement: "[$1]", order: 1 })]);

scenario("r14_unicode_class", "Hello 世界 123 ＡＢＣ",
  [rule({ name: "保留中文", pattern: "[^\\u4e00-\\u9fa5]+", replacement: "", order: 1 })]);

const goldenPath = new URL("./golden.json", import.meta.url);
const actualPath = process.argv[2] !== undefined
  ? process.argv[2]
  : new URL("./actual.json", import.meta.url).pathname;

const golden: GoldenEntry[] = JSON.parse(readFileSync(goldenPath, "utf8")) as GoldenEntry[];
const out: GoldenEntry[] = [];
for (const entry of golden) {
  const def = scenarios.get(entry.scenario);
  if (def === undefined) {
    throw new Error("缺少场景定义: " + entry.scenario);
  }
  out.push({ scenario: entry.scenario, result: applyReplaceRules(def.text, def.rules, def.forTitle) });
}
writeFileSync(actualPath, JSON.stringify(out), "utf8");
console.log("scenarios=" + out.length + " written=" + actualPath);
