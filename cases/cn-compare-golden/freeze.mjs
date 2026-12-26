import { copyFileSync, existsSync, mkdirSync, readdirSync, statSync } from "node:fs";
import { resolve } from "node:path";

// 冻结 gen-golden 的产物到 cases/cn-compare-golden/golden.json：
// case 目录里的 golden 是提交物（verify-fidelity 读它），out/ 下的刚生成物只作当次比对输入。
// 与 cases/book-group-repository/freeze.mjs 同构（outRoot 指向本 case 的 out 子目录）。

const caseDir = resolve(import.meta.dirname, ".");
const outRoot = resolve(caseDir, "../../out/case/cn-compare-golden/golden");
const target = resolve(caseDir, "golden.json");

function findGolden(dir, depth) {
  if (depth < 0 || !existsSync(dir)) return null;
  for (const name of readdirSync(dir)) {
    const abs = resolve(dir, name);
    if (statSync(abs).isFile() && name === "golden.json") return abs;
  }
  for (const name of readdirSync(dir)) {
    const abs = resolve(dir, name);
    if (statSync(abs).isDirectory()) {
      const hit = findGolden(abs, depth - 1);
      if (hit !== null) return hit;
    }
  }
  return null;
}

const found = findGolden(outRoot, 3);
if (found === null) {
  console.error("freeze: out 下找不到 golden.json：" + outRoot);
  process.exit(2);
}
mkdirSync(resolve(caseDir), { recursive: true });
copyFileSync(found, target);
console.log(JSON.stringify({ ok: true, from: found, to: target }));
