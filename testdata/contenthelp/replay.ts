// 保真重放：读 golden.json 的场景表，用 ts/ContentHelp.ts 重跑，
// 按 src/Main.kt 的 emit()（[{scenario, pages:[{text}]}]）输出到 actual.json。
//
// 场景输入逐字复制 src/Main.kt 的 emit(...) 调用（content + chapterName 完全相同）；
// golden 里有、这里没有的场景 → 直接失败，避免"没得比就通过"。
//
// 运行：node replay.ts [golden.json] [actual.json] [implModule]
//   默认 golden.json / actual.json 在本目录，implModule 默认 ts/ContentHelp.ts；
//   传 ets-parity/ContentHelp.ts 即可对 ArkTS 版（.ets 的副本）做同一份重放。

import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

interface ScenarioInput {
  content: string;
  chapterName: string;
}

interface GoldenEntry {
  scenario: string;
  pages: { text: string }[];
}

interface ContentHelpApi {
  reSegment(content: string, chapterName: string): string;
}

interface ContentHelpModule {
  ContentHelp: ContentHelpApi;
}

const here: string = dirname(fileURLToPath(import.meta.url));
const goldenPath: string = process.argv[2] !== undefined ? process.argv[2] : join(here, "golden.json");
const actualPath: string = process.argv[3] !== undefined ? process.argv[3] : join(here, "actual.json");
const implPath: string = process.argv[4] !== undefined ? process.argv[4] : join(here, "ts", "ContentHelp.ts");
const implUrl: string = pathToFileURL(resolve(process.cwd(), implPath)).href;

const inputs: Map<string, ScenarioInput> = new Map<string, ScenarioInput>();
const scenario = (name: string, content: string, chapterName: string): void => {
  inputs.set(name, { content: content, chapterName: chapterName });
};

// 与 src/Main.kt 的 15 个 emit 调用一一对应（顺序、content、chapterName 全同）。
scenario("r01_title_dropped", "第一章 开始\n这是第一段。\n这是第二段", "第一章 开始");
scenario("r02_title_kept", "第一章 起源\n这是第一段。\n这是第二段", "第一章");
scenario("r03_broken_join", "书名\n第一段没有结束\n第二段接上。\n第三段", "书名");
scenario("r04_quote_entity", "书名\n&quot;你好&quot;\n他走了", "书名");
scenario("r05_quote_normalize", "书名\n他说:\"走吧\n我们\"继续。", "书名");
scenario("r06_fullwidth_space", "书名\n这是\u3000第一段 有空格。\n第二段", "书名");
scenario("r07_english_period", "Chapter 1\nThis is one sentence. This is two\nand more.", "Chapter 1");
scenario("r08_english_say_split", "书名\n他说.下一句\n另一段", "书名");
scenario("r09_empty", "", "");
scenario("r10_single_para", "书名\n只有一段，没有句号", "书名");
scenario("r11_blank_lines", "书名\n\n\n第一段\n\n第二段", "书名");
scenario("r12_dialogue", "书名\n“你好。”他说\n“走吧”\n“锅”、“碗”", "书名");
scenario("r13_dict_words", "书名\n他说：“锅”、“碗”、“锅”、“碗”都在。", "书名");
scenario("r14_unclosed_quote", "书名\n他抬头看着天说：“今天真好\n我们出去吧", "书名");
scenario("r15_quoted_para", "书名\n“你好”\n他说这话\n“再来一次”\n结束", "书名");

const module: ContentHelpModule = (await import(implUrl)) as ContentHelpModule;
const contentHelp: ContentHelpApi = module.ContentHelp;

const golden: GoldenEntry[] = JSON.parse(readFileSync(goldenPath, "utf8")) as GoldenEntry[];
const actual: object[] = [];
for (let i = 0; i < golden.length; i++) {
  const name: string = golden[i].scenario;
  const input: ScenarioInput | undefined = inputs.get(name);
  if (input === undefined) {
    throw new Error("golden 里的场景没有对应的重放输入：" + name);
  }
  actual.push({
    scenario: name,
    pages: [{ text: contentHelp.reSegment(input.content, input.chapterName) }]
  });
}

writeFileSync(actualPath, JSON.stringify(actual) + "\n", "utf8");
console.log("replay: " + actual.length + " 个场景  impl=" + implPath + "  -> " + actualPath);
