import { copyFileSync, existsSync, readdirSync, statSync } from "node:fs";
import { resolve } from "node:path";

const CASE_ID = "book-source-repository";
const caseDir = resolve(import.meta.dirname, ".");
const outRoot = resolve(caseDir, "../../out/case/" + CASE_ID + "/golden");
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
copyFileSync(found, target);
console.log(JSON.stringify({ ok: true, from: found, to: target }));
