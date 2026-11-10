// 阶段 2 比对：逐场景比较 golden.json 与 actual.json 的 result 字段，必须全等。
// 运行：node compare.ts golden.json actual.json

import { readFileSync } from "node:fs";

interface GoldenEntry {
  scenario: string;
  result: string;
}

const golden: GoldenEntry[] = JSON.parse(readFileSync(process.argv[2], "utf8")) as GoldenEntry[];
const actual: GoldenEntry[] = JSON.parse(readFileSync(process.argv[3], "utf8")) as GoldenEntry[];

const actualByName: Map<string, string> = new Map<string, string>();
for (const entry of actual) {
  actualByName.set(entry.scenario, entry.result);
}

const diffs: string[] = [];
let same = 0;
for (const expected of golden) {
  const got = actualByName.get(expected.scenario);
  if (got === expected.result) {
    same++;
  } else {
    diffs.push(JSON.stringify({
      scenario: expected.scenario,
      expected: expected.result,
      actual: got === undefined ? "<missing>" : got,
    }));
  }
}

const summary = {
  total: golden.length,
  same: same,
  actualCount: actual.length,
  fidelity: golden.length === 0 ? 0 : Math.round(same * 1000 / golden.length) / 10,
  diffs: diffs,
};
console.log(JSON.stringify(summary, null, 1));
if (same !== golden.length || actual.length !== golden.length) {
  process.exitCode = 1;
}
