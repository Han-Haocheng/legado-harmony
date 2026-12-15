import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { cpSync, mkdirSync, rmSync, readFileSync, existsSync } from "node:fs";
import { resolve, dirname } from "node:path";
import { spawnSync } from "node:child_process";
import { assertUpstreamPin, assertUpstreamPinForExtraction } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

// chinese-line-breaker 的 prepare：干净检出即可自举（缺闭包就地重建），不依赖事先手工跑过 extract-closure。
// 参数与 case.json 的 upstream.note 同源：
//   extract-closure --root <repo>/app --entry src/main/java/io/legado/app/feature/reader/core/layout/ChineseLineBreaker.kt
//                   --out ${refs}/b3/chinese-line-breaker/closure-min
//                   --report ${refs}/b3/chinese-line-breaker/closure.json
// 缩根到 app/ 的依据：unresolved 为空（实测 0 项），闭包只 1 文件，不依赖 modules:book / modules:rhino。
// fail-closed：闭包口径不是 minimal、文件数不是 1、出现未解析符号、或 entry 没进闭包，一律 exit 2。

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
const APK2HAP_BIN = process.env.APK2HAP_BIN ?? resolve(process.env.HOME ?? "", ".local/bin/apk2hap");
if (!existsSync(APK2HAP_BIN)) { console.error("prepare: 找不到 apk2hap CLI：" + APK2HAP_BIN + "（安装 npm i -g apk2hap-cli，或设 APK2HAP_BIN）"); process.exit(2); }
const appRoot = resolve(repoRoot, "app");
const closure = resolve(refs, "b3/chinese-line-breaker/closure-min");
const closureReport = resolve(refs, "b3/chinese-line-breaker/closure.json");
const entryRel = "src/main/java/io/legado/app/feature/reader/core/layout/ChineseLineBreaker.kt";

function fail(message) {
  console.error("prepare(chinese-line-breaker): " + message);
  process.exit(2);
}

// 0a) 产品依赖显式钉（#459 分片 A）：钉形①跨行写法（路径一行、sha 下一行），判据脚本
//      scripts/check-case-pin-drift.mjs；断言实现单源 scripts/case-product-pin.mjs。
//      case 转写主体与产品真身逐字节相同，故同一条 sha256 同时断言产品文件与 case 镜像；只读，不写文件。
assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/feature/reader/core/layout/ChineseLineBreaker.ets',
     '6435d03d8b328f1b57e07c038a557096e13864827592fe103a523ee13599955b'],
  ],
  mirrors: { 'entry/src/main/ets/feature/reader/core/layout/ChineseLineBreaker.ets': 'src/chineseLineBreaker.ts' },
});

// 0) 上游 pin gate（issue #8 / gh#21）：必须在**本文件第一个写操作之前**。
//    旧位置在 mkdirSync/cpSync 之后：脏 upstream 时会先覆写 refs 产物再 rc=3（save-marking 实测脏标记被抹掉）。
//    这里用只校「UPSTREAM.lock files: 清单」的静态校验（无 HEAD 要求）：上游 HEAD 漂移但被读文件逐字节一致时仍放行；
//    把 HEAD 严格的 ForExtraction 提前到无条件位置会让 9 个 case 在缓存闭包路径上误红（实测），故分工如上。
assertUpstreamPin(repoRoot);

// 1) 闭包：缺了就自举（参数写死在这里，与 case.json 的 note 同源）
let closureSource = "reused";
if (!existsSync(resolve(closure, entryRel))) {
  if (!existsSync(appRoot)) {
    fail("上游源码缺失：" + appRoot + "（本 case 需要 <repo>/app 的上游 Kotlin 树）");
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
    fail("extract-closure 自举失败：rc=" + bootstrap.status + "\n" + (bootstrap.stdout ?? "") + (bootstrap.stderr ?? ""));
  }
  closureSource = "extracted";
}

// 2) 闭包体检（fail-closed）：minimal / 1 文件 / 无未解析 / entry 在列
let includeLoc = -1;
let files = -1;
let unresolved = -1;
let closureMode = "<missing>";
if (!existsSync(closureReport)) {
  fail("闭包报告缺失：" + closureReport + "（无法确认缩根与未解析符号，拒绝放行）");
}
const report = JSON.parse(readFileSync(closureReport, "utf8"));
closureMode = report.closureMode ?? "<missing>";
includeLoc = report.effectiveIncludeLoc ?? -1;
files = (report.files ?? []).length;
unresolved = (report.unresolved ?? []).length;
if (closureMode !== "minimal") fail("闭包口径必须是 minimal，实际 " + closureMode);
if (files !== 1) fail("闭包必须只含 entry 1 个文件，实际 " + files + " 个");
if (unresolved !== 0) {
  const internal = (report.unresolved ?? []).filter((item) => item.kind === "internal");
  fail("闭包有未解析符号 " + unresolved + " 个（internal " + internal.length +
    " 个）；不能缩根到 app/，需回退 --root <repo> 并重做 3b。样本：" +
    (report.unresolved ?? []).slice(0, 5).map((item) => String(item.symbol)).join(", "));
}
if (!existsSync(resolve(closure, entryRel))) fail("entry 未落在闭包内：" + resolve(closure, entryRel));

// 3) harness 进闭包（闭包本身必须干净：不带 stubs/）
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// 4) adapt 输入同步（store-only 是 src 的副本，禁把 replay/harness 喂给 adapt）
const srcTs = resolve(caseDir, "src/chineseLineBreaker.ts");
let storeOnly = false;
if (existsSync(srcTs)) {
  cpSync(srcTs, resolve(caseDir, "src/store-only/chineseLineBreaker.ts"));
  storeOnly = true;
} else {
  console.log(JSON.stringify({ ok: true, warn: "src/chineseLineBreaker.ts 尚未落盘；store-only 暂不可用" }));
}

console.log(JSON.stringify({
  ok: true,
  closure,
  closureSource,
  closureMode,
  includeLoc,
  files,
  unresolved,
  harness: "Main.kt",
  stubsInClosure: false,
  storeOnly,
}));
