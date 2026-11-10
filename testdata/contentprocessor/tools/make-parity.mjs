// 把 ts/ 整棵树复制成 ets-parity/，再用 ets/ 的文本替换两个交付文件（补齐 .ts 后缀），
// 这样 replay.ts 可以用同一份 golden 重放 .ets 的文本：
//   - 证明 ArkTS 版与 TS 版语义相同；
//   - 顺带让 Node 的「可擦除语法」类型剥离做一次语法检查。
//
// 放在 tools/ 而不是 ets-parity/ 里：脚本必须活过自己产物的清理步骤（上一次自删过一次）。
import { copyFileSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const caseRoot = join(here, "..");
const tsDir = join(caseRoot, "ts");
const etsDir = join(caseRoot, "ets");
const outDir = join(caseRoot, "ets-parity");

rmSync(outDir, { recursive: true, force: true });
mkdirSync(outDir, { recursive: true });

function copyTree(from, to) {
  mkdirSync(to, { recursive: true });
  for (const name of readdirSync(from)) {
    const src = join(from, name);
    const dst = join(to, name);
    if (statSync(src).isDirectory()) copyTree(src, dst);
    else copyFileSync(src, dst);
  }
}

copyTree(tsDir, outDir);

const files = [
  { from: "service/ContentProcessor.ets", to: "service/ContentProcessor.ts" },
  { from: "service/MixedContentSegments.ets", to: "service/MixedContentSegments.ts" },
];

let patched = 0;
for (const f of files) {
  const source = readFileSync(join(etsDir, f.from), "utf8");
  const fixed = source.replace(/from "(\.[^"]+)"/g, (whole, specifier) => {
    patched++;
    return whole.endsWith('.ts"') ? whole : 'from "' + specifier + '.ts"';
  });
  writeFileSync(join(outDir, f.to), fixed, "utf8");
  console.log("parity: " + f.from + " -> " + f.to);
}
console.log("parity: 相对 import 补后缀 " + patched + " 处");
