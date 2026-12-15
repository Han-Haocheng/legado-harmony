import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { cpSync, mkdirSync, rmSync, writeFileSync, readFileSync, existsSync } from "node:fs";
import { resolve, dirname } from "node:path";
import { spawnSync } from "node:child_process";
import { assertUpstreamPin, assertUpstreamPinForExtraction } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

// cast-markers 切片的 prepare：干净检出即可自举（缺闭包就地重建），不依赖事先手工跑过 extract-closure。
// 参数与 case.json 的 upstream.note 一致：
//   extract-closure --root <repo>/app --entry src/main/java/io/legado/app/feature/reader/core/cast/CastMarkers.kt
//                   --out ${refs}/b2/cast-markers/closure-min --report ${refs}/b2/cast-markers/closure.json
// 缩根到 app/ 的依据：闭包 2 文件（CastMarkers.kt 267 行 + CastSyntax.kt 108 行 = includeLoc 375），
// unresolved 0、manualExtractions 0、boundaries 0，没有跨模块 internal 符号；
// 本切片不消费 modules:book / modules:rhino。
// fail-closed：闭包缺期望文件、出现 kind=internal、或混进 tools/ 路径，一律 rc=2。

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
const APK2HAP_BIN = process.env.APK2HAP_BIN ?? resolve(process.env.HOME ?? "", ".local/bin/apk2hap");
if (!existsSync(APK2HAP_BIN)) { console.error("prepare: 找不到 apk2hap CLI：" + APK2HAP_BIN + "（安装 npm i -g apk2hap-cli，或设 APK2HAP_BIN）"); process.exit(2); }
const appRoot = resolve(repoRoot, "app");
const closure = resolve(refs, "b2/cast-markers/closure-min");
const closureReport = resolve(refs, "b2/cast-markers/closure.json");
const entryRel = "src/main/java/io/legado/app/feature/reader/core/cast/CastMarkers.kt";
const EXPECTED_CLOSURE_FILES = [
  "src/main/java/io/legado/app/feature/reader/core/cast/CastMarkers.kt",
  "src/main/java/io/legado/app/feature/reader/core/cast/CastSyntax.kt",
];

// 0) 上游 pin gate（issue #8 / gh#21）：必须在**本文件第一个写操作之前**。
//    旧位置在 mkdirSync/cpSync 之后：脏 upstream 时会先覆写 refs 产物再 rc=3（save-marking 实测脏标记被抹掉）。
//    这里用只校「UPSTREAM.lock files: 清单」的静态校验（无 HEAD 要求）：上游 HEAD 漂移但被读文件逐字节一致时仍放行；
//    把 HEAD 严格的 ForExtraction 提前到无条件位置会让 9 个 case 在缓存闭包路径上误红（实测），故分工如上。
assertUpstreamPin(repoRoot);

// 0b) 产品依赖显式钉（#459 分片 A）：钉形①跨行写法（路径一行、sha 下一行），判据脚本
//      scripts/check-case-pin-drift.mjs；断言实现单源 scripts/case-product-pin.mjs。
//      src/castMarkers.ts 与产品真身逐字节相同，故同一条 sha256 同时断言产品文件与 case 镜像。
assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  pins: [
    ['entry/src/main/ets/feature/reader/core/cast/CastMarkers.ets',
     '19446f00f722ddc253c2c2e48c1aed3722b755f474f36112db170bc24f144dc6'],
  ],
  mirrors: { 'entry/src/main/ets/feature/reader/core/cast/CastMarkers.ets': 'src/castMarkers.ts' },
});

// 1) 闭包：缺了就自举（参数写死在这里，与 case.json 的 note 同源）
let closureSource = "reused";
if (!existsSync(resolve(closure, entryRel))) {
  if (!existsSync(appRoot)) {
    console.error("上游源码缺失：" + appRoot + "（本 case 需要 <repo>/app 的上游 Kotlin 树）");
    process.exit(2);
  }
  // 独立仓（issue #8）：extract-closure 按整棵上游树重抽闭包，文件清单管不住 → 必须核对上游 HEAD == pin。
  // gh#21：HEAD 严格校验留在自举路径内，但要先于本分支第一个写操作（mkdirSync）。
  assertUpstreamPinForExtraction(repoRoot, entryRel);
  mkdirSync(dirname(closure), { recursive: true });
  const bootstrap = spawnSync(APK2HAP_BIN, [
    "extract-closure",
    "--root", appRoot,
    "--entry", entryRel,
    "--out", closure,
    "--report", closureReport,
    "--json",
  ], { cwd: repoRoot, encoding: "utf8" });
  if (bootstrap.status !== 0) {
    console.error("extract-closure 自举失败：rc=" + bootstrap.status + "\n" + (bootstrap.stdout ?? "") + (bootstrap.stderr ?? ""));
    process.exit(2);
  }
  closureSource = "extracted";
}

// 2) 闭包体检：缩根必须成立（期望 2 文件、无 internal 未解析、无工具实体化路径）
let includeLoc = -1;
let files = 0;
if (!existsSync(closureReport)) {
  console.error("闭包报告缺失（没有它无法 fail-closed 判定缩根）：" + closureReport);
  process.exit(2);
}
{
  const report = JSON.parse(readFileSync(closureReport, "utf8"));
  includeLoc = report.effectiveIncludeLoc ?? -1;
  const list = report.files ?? [];
  files = list.length;
  if (includeLoc <= 0) {
    console.error("闭包报告 effectiveIncludeLoc 非法：" + JSON.stringify(report.effectiveIncludeLoc));
    process.exit(2);
  }
  const paths = list.map((item) => String(item.path).split(String.fromCharCode(92)).join("/"));
  const missing = EXPECTED_CLOSURE_FILES.filter((expected) => !paths.some((actual) => actual.endsWith(expected)));
  if (missing.length > 0) {
    console.error("闭包与期望不符，缺：" + missing.join(", ") + "（实测 " + paths.join(", ") + "）");
    process.exit(2);
  }
  if (paths.some((actual) => actual.split("/").includes("tools"))) {
    console.error("闭包内出现工具实体化路径（3b 去污染未过）：" + paths.join(", "));
    process.exit(2);
  }
  const internal = (report.unresolved ?? []).filter((item) => item.kind === "internal");
  if (internal.length > 0) {
    console.error("闭包出现跨模块 internal 未解析符号 " + internal.length + " 个；不能缩根到 app/，需回退 --root <repo>：" +
      internal.slice(0, 5).map((item) => item.symbol).join(", "));
    process.exit(2);
  }
}

// 3) stubs 单一来源：manual-extractions.json 的 stubs[].content 才是 gen-golden 的真实输入，
//    cases/cast-markers/stubs/ 由这里派生重写（本切片 0 个 stub，循环体为空）。
const manualPath = resolve(caseDir, "manual-extractions.json");
const manual = JSON.parse(readFileSync(manualPath, "utf8"));
let stubsWritten = 0;
for (const stub of manual.stubs ?? []) {
  const dest = resolve(caseDir, stub.path);
  mkdirSync(dirname(dest), { recursive: true });
  writeFileSync(dest, stub.content);
  stubsWritten++;
}

// 4) harness 进闭包（闭包本身必须干净：不带 stubs/，否则 gen-golden 直接 exit 2 拒绝覆盖）
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// 5) adapt 输入同步（store-only 是 src 的副本，禁把 replay/harness 喂给 adapt）
const srcTs = resolve(caseDir, "src/castMarkers.ts");
let storeOnly = false;
if (existsSync(srcTs)) {
  writeFileSync(resolve(caseDir, "src/store-only/castMarkers.ts"), readFileSync(srcTs, "utf8"));
  storeOnly = true;
} else {
  console.log(JSON.stringify({ ok: true, warn: "src/castMarkers.ts 尚未落盘；store-only 暂不可用" }));
}

console.log(JSON.stringify({
  ok: true,
  closure,
  closureSource,
  includeLoc,
  files,
  stubsWritten,
  harness: "Main.kt",
  stubsInClosure: false,
  storeOnly,
}));
