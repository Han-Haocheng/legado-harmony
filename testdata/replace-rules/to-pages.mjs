// 把 replay.ts 输出的 [{ scenario, result }] 转成 verify-fidelity 需要的 [{ scenario, pages: [{ text }] }]，
// 用于对 golden-pages.json 跑同一个门禁（result 字段与 text 字段内容一致）。
// 用法：node to-pages.mjs [actual.json] [actual-pages.json]
import { readFileSync, writeFileSync } from "node:fs";

const input = process.argv[2] ?? "actual.json";
const output = process.argv[3] ?? "actual-pages.json";
const rows = JSON.parse(readFileSync(input, "utf8"));
const pages = rows.map((row) => ({ scenario: row.scenario, pages: [{ text: row.result }] }));
writeFileSync(output, JSON.stringify(pages) + "\n", "utf8");
console.log("to-pages: " + rows.length + " scenarios -> " + output);
