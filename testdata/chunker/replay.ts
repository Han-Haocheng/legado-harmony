// 保真重放：读 golden.json 的场景表，用 ts/ContentChunker.ts 重跑，
// 按 src/Main.kt 的 render()（每块用 | 连接）输出 [{ scenario, pages: [{ text }] }] 到 actual.json。
//
// 场景输入逐字复制 src/Main.kt 的 emit(...) 调用（文本 + maxChars 完全相同）；
// golden 里有、这里没有的场景 → 直接失败，避免"没得比就通过"。
//
// 运行：node replay.ts [golden.json] [actual.json] [implModule]
//   默认 golden.json / actual.json 在本目录，implModule 默认 ts/ContentChunker.ts；
//   传 ets-parity/ContentChunker.ts 即可对 ArkTS 版（.ets 的副本）做同一份重放。

import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { TextChunk } from "./ts/TranslationModels.ts";

interface ScenarioInput {
  text: string;
  maxChars: number;
}

interface GoldenEntry {
  scenario: string;
  pages: { text: string }[];
}

interface ChunkerApi {
  chunk(text: string, maxCharsPerChunk: number): TextChunk[];
  merge(chunks: TextChunk[]): string;
}

interface ChunkerModule {
  ContentChunker: ChunkerApi;
}

const here: string = dirname(fileURLToPath(import.meta.url));
const goldenPath: string = process.argv[2] !== undefined ? process.argv[2] : join(here, "golden.json");
const actualPath: string = process.argv[3] !== undefined ? process.argv[3] : join(here, "actual.json");
const implPath: string = process.argv[4] !== undefined ? process.argv[4] : join(here, "ts", "ContentChunker.ts");
const implUrl: string = pathToFileURL(resolve(process.cwd(), implPath)).href;

const inputs: Map<string, ScenarioInput> = new Map<string, ScenarioInput>();
const scenario = (name: string, text: string, maxChars: number): void => {
  inputs.set(name, { text: text, maxChars: maxChars });
};

// 与 src/Main.kt 的 8 个 emit 调用一一对应（顺序、文本、maxChars 全同）。
scenario("c1_empty", "", 3000);
scenario("c2_short", "一段很短的正文。", 3000);
scenario("c3_paragraphs", "第一段。\n\n第二段。\n\n第三段。", 3000);
scenario("c4_crlf", "第一段。\r\n\r\n第二段。", 3000);
scenario("c5_sentences", "第一句。第二句！第三句？第四句。", 12);
scenario("c6_long", "这是一个很长的段落。".repeat(40), 100);
scenario("c7_blank_lines", "\n\n\n", 3000);
scenario("c8_mixed", "段落一。\n\n段落二很长很长很长很长很长很长。\n\n段落三。", 20);

/** 对应 src/Main.kt 的 render(chunks)：每块用 | 分隔（块内换行原样保留）。 */
function render(chunks: TextChunk[]): string {
  let out: string = "";
  for (let i = 0; i < chunks.length; i++) {
    if (i > 0) {
      out = out + "|";
    }
    out = out + chunks[i].content;
  }
  return out;
}

const module: ChunkerModule = (await import(implUrl)) as ChunkerModule;
const chunker: ChunkerApi = module.ContentChunker;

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
    pages: [{ text: render(chunker.chunk(input.text, input.maxChars)) }]
  });
}

writeFileSync(actualPath, JSON.stringify(actual) + "\n", "utf8");
console.log("replay: " + actual.length + " 个场景  impl=" + implPath + "  -> " + actualPath);
