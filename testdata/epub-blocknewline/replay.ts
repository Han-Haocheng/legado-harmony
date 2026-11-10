// 保真重放：读 golden.json 的场景表，用指定实现重新生成 prettyPrint 结构，
// 再走已移植的 HtmlFormatter.formatKeepImg + unescapeHtml4 得到正文文本。
//
// 运行（在本目录）：node replay.ts [golden.json] [actual.json] [corpusDir] [implDir]
//   implDir 默认 ts；传 ets-parity 可对 ArkTS 产物副本做同一份重放。
// 说明：golden 里有、语料里没有的场景 -> 直接失败（不静默跳过）。
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { formatKeepImg } from "./ts/vendor/HtmlFormatter.ts";
import { replaceMappedLiteral, unescapeHtml4 } from "./ts/vendor/TextProjectionExtensions.ts";

interface GoldenPage { text: string; pretty?: string; }
interface GoldenEntry { scenario: string; pages: GoldenPage[]; }
interface BlockNewlineModule { prettyPrintBlockNewlines: (html: string) => string; }

const here: string = dirname(fileURLToPath(import.meta.url));
const goldenPath: string = process.argv[2] ?? join(here, "golden.json");
const actualPath: string = process.argv[3] ?? join(here, "actual.json");
const corpusDir: string = resolve(process.argv[4] ?? join(here, "corpus"));
const implDir: string = resolve(process.argv[5] ?? join(here, "ts"));
const impl: BlockNewlineModule = (await import(pathToFileURL(join(implDir, "BlockNewline.ts")).href)) as BlockNewlineModule;

/** 与 LocalBookSemanticHtml.plainTextMapped(decodeEntities = true, projection = null) 等价 */
function readerText(pretty: string): string {
  const formatted = formatKeepImg(pretty, null);
  return unescapeHtml4(replaceMappedLiteral(formatted, "&lt;img", "&lt; img", null, true));
}

function jsonEscape(value: string): string {
  let out = "";
  for (const ch of value) {
    const code = ch.codePointAt(0) as number;
    if (ch === "\\") out += "\\\\";
    else if (ch === '"') out += '\\"';
    else if (code < 0x20) out += "\\u" + code.toString(16).padStart(4, "0");
    else if (code < 0x7f) out += ch;
    else if (code > 0xffff) {
      const high = Math.floor((code - 0x10000) / 0x400) + 0xd800;
      const low = ((code - 0x10000) % 0x400) + 0xdc00;
      out += "\\u" + high.toString(16).padStart(4, "0") + "\\u" + low.toString(16).padStart(4, "0");
    } else out += "\\u" + code.toString(16).padStart(4, "0");
  }
  return out;
}

const golden: GoldenEntry[] = JSON.parse(readFileSync(goldenPath, "utf8")) as GoldenEntry[];
const actual: string[] = [];
let identical = 0;
const diffs: string[] = [];
for (const entry of golden) {
  if (!entry.pages || entry.pages.length !== 1) throw new Error("unexpected golden shape: " + entry.scenario);
  const source = readFileSync(join(corpusDir, entry.scenario), "utf8");
  const pretty = impl.prettyPrintBlockNewlines(source);
  const text = readerText(pretty);
  if (text === entry.pages[0].text) identical++;
  else diffs.push(entry.scenario);
  actual.push('{"scenario":"' + jsonEscape(entry.scenario) + '","pages":[{"text":"' + jsonEscape(text) +
    '","pretty":"' + jsonEscape(pretty) + '"}]}');
}
writeFileSync(actualPath, "[" + actual.join(",") + "]\n", "utf8");
console.log("replay: " + golden.length + " scenarios, identical=" + identical + ", diff=" + diffs.length + "  impl=" + implDir);
if (diffs.length > 0) console.log("DIFF " + diffs.join("\nDIFF "));
