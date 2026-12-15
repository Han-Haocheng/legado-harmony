#!/usr/bin/env node
/**
 * prepare.mjs —— 案例自举：闭包就位 → harness 就位 → store-only 落盘 → 生成物一致性校验。
 *
 * 闭包不入库（上游源码在 modules/book，本仓不 vendored 上游）；这里按需调用 extract-closure 重建，
 * 使 case.ts 只要给对 --refs 就能从零跑通。
 *
 * 用法：node cases/umd-reader/prepare.mjs --refs <refsRoot>
 */
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { dirname, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { assertUpstreamPin, assertUpstreamPinForExtraction } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(dirname(fileURLToPath(import.meta.url)));
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
const APK2HAP_BIN = process.env.APK2HAP_BIN ?? resolve(process.env.HOME ?? "", ".local/bin/apk2hap");
if (!existsSync(APK2HAP_BIN)) { console.error("prepare: 找不到 apk2hap CLI：" + APK2HAP_BIN + "（安装 npm i -g apk2hap-cli，或设 APK2HAP_BIN）"); process.exit(2); }
const closure = resolve(refs, "umd-reader/closure");
const entryRel = "modules/book/src/main/java/me/ag2s/umdlib/umd/UmdReader.java";
const entryAbs = resolve(closure, entryRel);

// 0) 上游 pin gate（issue #8 / gh#21）：必须在**本文件第一个写操作之前**。
//    旧位置在 mkdirSync 之后：脏 upstream 会先建 refs 目录/产物再 rc=3。
//    这里用只校「UPSTREAM.lock files: 清单」的静态校验（无 HEAD 要求）：HEAD 漂移但被读文件逐字节一致时仍放行。
assertUpstreamPin(repoRoot);

// 0b) 产品依赖显式钉（#459 分片 A）：钉形①跨行写法（路径一行、sha 下一行），判据脚本
//      scripts/check-case-pin-drift.mjs；断言实现单源 scripts/case-product-pin.mjs。
//      UmdStore.ets 与 src/store.ts 逐字节相同（同一条 sha256 断言两侧）；UmdBookParser.ets 按
//      agents/test-map.json 的 case↔产品映射一并钉住（无镜像，只断言产品侧）。
assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  pins: [
    ['entry/src/main/ets/lib/umd/UmdStore.ets',
     '94f03b20b31f9608f764578178218e523978d3a58bee954969f7721bdf6e382e'],
    ['entry/src/main/ets/lib/umd/UmdBookParser.ets',
     '3aad5e71cb94a5d988de4a475c53052375bae43871d8a1f7e6f9deab2d865c6b'],
  ],
  mirrors: { 'entry/src/main/ets/lib/umd/UmdStore.ets': 'src/store.ts' },
});

mkdirSync(refs, { recursive: true });
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });

// ---- 1. 闭包：缺失则按同一入口重建（extract-closure 的 --out 必须在可写目录）----
if (!existsSync(entryAbs)) {
  // 独立仓（issue #8）：extract-closure 按整棵上游树重抽闭包，文件清单管不住 → 必须核对上游 HEAD == pin。
  // gh#21：HEAD 严格校验留在自举路径内，但要先于本分支第一个写操作（--out 落盘 / mkdir）。
  assertUpstreamPinForExtraction(repoRoot, entryRel);
  const out = spawnSync(
    APK2HAP_BIN,
    [
      "extract-closure",
      "--root", repoRoot,
      "--entry", entryRel,
      "--out", closure,
      "--allow-out-in-root",
      "--json",
    ],
    { cwd: repoRoot, encoding: "utf8" },
  );
  if (out.status !== 0) {
    console.error("extract-closure 失败：" + String(out.status) + "\n" + String(out.stderr).slice(-2000));
    process.exit(1);
  }
  if (!existsSync(entryAbs)) {
    console.error("extract-closure 成功但闭包里没有入口：" + entryAbs);
    process.exit(1);
  }
}

// ---- 2. harness 就位：Main.java + Fixtures.java（闭包保持干净，不带 stub）----
mkdirSync(resolve(closure, "stubs"), { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.java"), resolve(closure, "Main.java"));
cpSync(resolve(caseDir, "harness/Fixtures.java"), resolve(closure, "Fixtures.java"));

// ---- 3. store-only：adapt-arkts 的输入只放 store（不含 replay 的 node 依赖）----
cpSync(resolve(caseDir, "src/store.ts"), resolve(caseDir, "src/store-only/store.ts"));

// ---- 4. 防漂移：Fixtures.java 与 src/fixtures.ts 必须来自同一次 build-fixtures ----
const javaText = readFileSync(resolve(caseDir, "harness/Fixtures.java"), "utf8");
const tsText = readFileSync(resolve(caseDir, "src/fixtures.ts"), "utf8");
const hexOf = (text) => {
  const rows = [];
  const re = /"([0-9A-F]{10,})"/g;
  let m = re.exec(text);
  while (m !== null) {
    rows.push(m[1]);
    m = re.exec(text);
  }
  return rows;
};
const javaHex = hexOf(javaText);
const tsHex = hexOf(tsText);
if (javaHex.length !== tsHex.length || javaHex.some((h, i) => h !== tsHex[i])) {
  console.error("夹具漂移：harness/Fixtures.java 与 src/fixtures.ts 不一致，请重跑 node harness/build-fixtures.mjs");
  process.exit(1);
}
if (javaHex.length === 0) {
  console.error("夹具为空：先跑 node harness/build-fixtures.mjs");
  process.exit(1);
}

// ---- 5. 边界剥离清单自检：4 条 replacements 都指向真实存在的闭包文件 ----
const manual = JSON.parse(readFileSync(resolve(caseDir, "manual-extractions.json"), "utf8"));
for (const item of manual.replacements) {
  if (!existsSync(resolve(closure, item.file))) {
    console.error("manual-extractions 指向的闭包文件不存在：" + item.file);
    process.exit(1);
  }
}

// 报告本身入库（refs/umd-reader/prepare-report.json 受 git 跟踪），所以只写**仓内相对路径**：
// 绝对路径随工作树/机器漂移，会让同一 case 在任何车道跑完都把入库文件变成 M（repo-friction，gh#27）。
// 目前没有消费方读这个文件；保留它是为了留一份「闭包 / 夹具 / 边界剥离」的可读记录。
const repoRootForReport = resolve(caseDir, "../..");
const relFromRepo = (absPath) => {
  const rel = relative(repoRootForReport, absPath).split(sep).join("/");
  // 外部 refs（--refs 指到仓外）时相对路径会带 ..，那本身不可跨树复用，只能写回绝对路径。
  return rel.startsWith("..") ? absPath : rel;
};
writeFileSync(
  resolve(refs, "umd-reader/prepare-report.json"),
  JSON.stringify({
    closure: relFromRepo(closure),
    fixtures: javaHex.length,
    replacements: manual.replacements.length,
    storeOnly: relFromRepo(resolve(caseDir, "src/store-only/store.ts")),
  }, null, 2) + "\n",
  "utf8",
);

console.log(JSON.stringify({
  ok: true,
  closure,
  entry: entryAbs,
  fixtures: javaHex.length,
  replacements: manual.replacements.length,
}, null, 2));
