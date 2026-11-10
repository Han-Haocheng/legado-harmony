// 差分探针（TS 侧）：与 probe/DiffProbe.kt 输出同一格式（UTF-16 code unit 序列），供 diff 比对。
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { ContentChunker } from "../ts/ContentChunker.ts";
import type { TextChunk } from "../ts/TranslationModels.ts";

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

function units(s: string): string {
  const parts: string[] = [];
  for (let i = 0; i < s.length; i++) {
    parts.push(s.charCodeAt(i).toString());
  }
  return parts.join(",");
}

const here: string = dirname(fileURLToPath(import.meta.url));
const path: string = process.argv[2] !== undefined ? process.argv[2] : join(here, "corpus.txt");
const lines: string[] = readFileSync(path, "utf8").split("\n");
let index = 0;
const out: string[] = [];
for (const line of lines) {
  if (line.length === 0) {
    continue;
  }
  const tab: number = line.indexOf("\t");
  const maxChars: number = Number.parseInt(line.substring(0, tab), 10);
  const text: string = Buffer.from(line.substring(tab + 1), "base64").toString("utf8");
  const chunks: TextChunk[] = ContentChunker.chunk(text, maxChars);
  out.push(index + "\t" + units(render(chunks)) + "\t" + units(ContentChunker.merge(chunks)));
  index++;
}
process.stdout.write(out.join("\n") + "\n");
