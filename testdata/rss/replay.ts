// 保真重放：把 harness（src/Main.kt）的 22 个场景原样搬到 TS，跑 parity/（ArkTS 文本副本），
// 按同一形状（[{scenario, pages:[{text}]}]）输出 actual.json。
//
// 运行：node replay.ts [fixtures] [actual.json]
//   fixtures 默认 fixtures/；实现固定为 parity/（由 tools/make-parity.mjs 从 harmony 的 .ets 复制而来）。
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { RssParserByRule } from "./parity/model/RssParserByRule.ts";
import { RssParserDefault } from "./parity/model/RssParserDefault.ts";
import { RuleData } from "./parity/engine/analyzeRule.ts";
import { RssSource } from "./parity/entities/RssSource.ts";

const here = dirname(fileURLToPath(import.meta.url));
const fixturesDir = resolve(here, process.argv[2] ?? "fixtures");
const outPath = resolve(here, process.argv[3] ?? "actual.json");

function esc(s: string | null): string {
  if (s === null || s === undefined) return "null";
  let out = "";
  for (const ch of s) {
    if (ch === "\\") out += "\\\\";
    else if (ch === "|") out += "\\|";
    else if (ch === "\n") out += "\\n";
    else if (ch === "\r") out += "\\r";
    else if (ch === "\t") out += "\\t";
    else out += ch;
  }
  return out;
}

function str(o: Record<string, any>, key: string): string | null {
  const v = o[key];
  if (v === undefined || v === null) return null;
  return String(v);
}

function renderArticle(index: number, a: any): string {
  return "i=" + index +
    "|title=" + esc(a.title) +
    "|pubDate=" + esc(a.pubDate) +
    "|desc=" + esc(a.description) +
    "|image=" + esc(a.image) +
    "|link=" + esc(a.link) +
    "|sort=" + esc(a.sort) +
    "|origin=" + esc(a.origin) +
    "|variable=" + esc(a.variable);
}

function pagesOf(list: any[], nextUrl: string | null, error: string | null): any[] {
  const pages: any[] = [];
  const headText = "count=" + list.length +
    "|nextUrl=" + esc(nextUrl) +
    (error === null ? "" : "|error=" + esc(error));
  pages.push({ text: headText });
  for (let i = 0; i < list.length; i++) {
    pages.push({ text: renderArticle(i, list[i]) });
  }
  return pages;
}

const scenarioFile = join(fixturesDir, "scenarios.json");
const scenarios: any[] = JSON.parse(readFileSync(scenarioFile, "utf8"));
const out: any[] = [];

for (const o of scenarios) {
  const id: string = str(o, "id") ?? "unnamed";
  const kind: string = str(o, "kind") ?? "rule";
  const fileName: string = str(o, "file") ?? "";
  const body: string = readFileSync(join(fixturesDir, fileName), "utf8");

  const source = new RssSource();
  source.sourceUrl = str(o, "sourceUrl") ?? "";
  source.sourceName = str(o, "sourceName") ?? source.sourceUrl;
  source.ruleArticles = str(o, "ruleArticles");
  source.ruleNextPage = str(o, "ruleNextPage");
  source.ruleTitle = str(o, "ruleTitle");
  source.rulePubDate = str(o, "rulePubDate");
  source.ruleDescription = str(o, "ruleDescription");
  source.ruleImage = str(o, "ruleImage");
  source.ruleLink = str(o, "ruleLink");
  source.sortUrl = str(o, "sortUrl");
  const sortName: string = str(o, "sortName") ?? "默认";
  const sortUrl: string = str(o, "sortUrl") ?? source.sourceUrl;
  const redirectUrl: string = str(o, "redirectUrl") ?? sortUrl;

  let list: any[] = [];
  let nextUrl: string | null = null;
  let error: string | null = null;
  try {
    if (kind === "default") {
      const result = RssParserDefault.parseXML(sortName, body, source.sourceUrl);
      list = result.articles;
      nextUrl = result.nextUrl;
    } else {
      const result = RssParserByRule.parseXML(sortName, sortUrl, redirectUrl, body, source, new RuleData());
      list = result.articles;
      nextUrl = result.nextUrl;
    }
  } catch (e: any) {
    error = e?.constructor?.name ?? "Error";
  }
  out.push({ scenario: id, pages: pagesOf(list, nextUrl, error) });
}

writeFileSync(outPath, JSON.stringify(out));
console.log("scenarios=" + out.length + " pages=" + out.reduce((n: number, s: any) => n + s.pages.length, 0));
