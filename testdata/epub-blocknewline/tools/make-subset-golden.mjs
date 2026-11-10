// 从全量 247 场景 golden 生成可随仓库分发的子集（synth + adv 共 62 场景），
// 并为被裁掉的 185 个真实书场景生成 sha256/长度清单（golden-real-manifest.json）。
//
// 用法：node tools/make-subset-golden.mjs <full-golden.json> [outDir]
//   full-golden.json 由 .refs/epub-blocknewline-case 的 gen-golden 产出；
//   outDir 默认本模块目录。
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const outDir = resolve(process.argv[3] ?? join(here, ".."));
const fullPath = process.argv[2];
if (fullPath === undefined) {
  console.error("用法：node tools/make-subset-golden.mjs <full-golden.json> [outDir]");
  process.exit(2);
}

const all = JSON.parse(readFileSync(fullPath, "utf8"));
const isSmall = (entry) => /^(synth|adv)\//.test(entry.scenario);
const small = all.filter(isSmall);
const real = all.filter((entry) => !isSmall(entry));

const sha256 = (text) => createHash("sha256").update(Buffer.from(text, "utf8")).digest("hex");
const manifest = real.map((entry) => {
  const page = entry.pages[0];
  return {
    scenario: entry.scenario,
    textBytes: Buffer.byteLength(page.text, "utf8"),
    textSha256: sha256(page.text),
    prettyBytes: Buffer.byteLength(page.pretty ?? "", "utf8"),
    prettySha256: sha256(page.pretty ?? ""),
  };
});

writeFileSync(join(outDir, "golden.json"), JSON.stringify(small) + "\n", "utf8");
writeFileSync(join(outDir, "golden-real-manifest.json"), JSON.stringify(manifest, null, 2) + "\n", "utf8");
console.log("golden: " + small.length + "/" + all.length + " 场景；manifest: " + manifest.length + " 场景");
