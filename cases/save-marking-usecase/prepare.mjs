import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const repoRoot = resolve(caseDir, "../..");
// #459 产品依赖显式钉（钉形① pair，跨行写法；check-case-pin-drift 同源识别）。
// 本 case 的金标准与下列产品文件同源：产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2。
const PRODUCTS = [
  ["entry/src/main/ets/domain/usecase/SaveMarkingUseCase.ets",
   "4326443d589bd91ae0687beb4cadf93cf803db95a66ea0a0fbb76efc5471c01d"],
];
const sha256Hex = (buf) => createHash("sha256").update(buf).digest("hex");
for (const [rel, want] of PRODUCTS) {
  const abs = resolve(repoRoot, rel);
  if (!existsSync(abs)) { console.error("prepare(save-marking-usecase): 产品文件缺失: " + rel); process.exit(2); }
  const got = sha256Hex(readFileSync(abs));
  if (got !== want) { console.error("prepare(save-marking-usecase): 产品文件已变: " + rel + " 实际 " + got + " 期望 " + want); process.exit(2); }
}
const closure = resolve(refs, "b1/save-marking-usecase/closure-min");

// 0) 上游 pin gate：必须早于**本文件第一个写操作**（issue #8 / gh#21）。
//    本 case 的 manual-extractions 桩要从上游原文复制，旧位置在 mkdir/cp/writeFile 之后，
//    脏 upstream 时会先覆写 refs 闭包里的 harness Main.kt 再 rc=3（复核探针：脏标记被抹掉）。
const upstreamRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
assertUpstreamPin(upstreamRoot);

mkdirSync(closure, { recursive: true });
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
// 闭包保持干净：stub 只经 --manual-extractions 落到 out/.../.src-manual（预置进闭包会被判冲突 exit 2）
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
rmSync(resolve(closure, "stubs-gson"), { recursive: true, force: true });
rmSync(resolve(closure, "stubs-hutool"), { recursive: true, force: true });

// 把 harness 放进闭包（--main 必须在 --src 内）
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// 转写面裁定：GsonExtensions.kt 不进转写面，且它的反射反序列化在本机 JVM 不可用（gen-golden 无 --classpath），
// 由 stubs/GsonBridge.kt 边界替身接替（理由见 README §边界 stub）。
const removed = [];
const gsonExt = resolve(closure, "src/main/java/io/legado/app/utils/GsonExtensions.kt");
if (existsSync(gsonExt)) {
  unlinkSync(gsonExt);
  removed.push("src/main/java/io/legado/app/utils/GsonExtensions.kt");
}

writeFileSync(
  resolve(caseDir, "src/store-only/store.ts"),
  readFileSync(resolve(caseDir, "src/store.ts"), "utf8"),
);
// 独立仓（2026-11-29）：上游 Android 源码不在本仓内。manual-extractions.json 里 3 个「上游原文逐字复制」的桩
// 用 ${UPSTREAM_ROOT}/ 前缀占位，这里解析成真实路径，落一份已解析副本到 out/（已由 .gitignore 忽略），
// 供 golden stage 的 --manual-extractions 使用（gen-golden 不做环境变量展开）。缺文件一律 fail-closed 退 2。
// 0) 上游 pin gate 见文件顶部（必须先于 mkdir/cp/writeFile 执行）。
const extracted = JSON.parse(readFileSync(resolve(caseDir, "manual-extractions.json"), "utf8"));
// 已解析副本落在 out/ 下（与原 json 不同目录），所以 stub 一律先绝对化：相对路径按原 json 所在目录解析。
const resolvedStubs = [];
for (const stub of extracted.stubs ?? []) {
  if (typeof stub.stub !== "string") continue;
  const abs = stub.stub.startsWith("${UPSTREAM_ROOT}/")
    ? resolve(upstreamRoot, stub.stub.slice("${UPSTREAM_ROOT}/".length))
    : resolve(caseDir, stub.stub);
  if (!existsSync(abs)) {
    console.error(
      "prepare(save-marking-usecase): stub 不存在：" + abs +
        "（上游桩可用 APK2HAP_UPSTREAM_ROOT 指向上游工作副本，缺省 /mnt/d/Project/legado-with-MD3）",
    );
    process.exit(2);
  }
  stub.stub = abs;
  resolvedStubs.push(abs);
}
const resolvedManualDir = resolve(caseDir, "../../out/case/save-marking-usecase");
mkdirSync(resolvedManualDir, { recursive: true });
const resolvedManual = resolve(resolvedManualDir, "manual-extractions.json");
writeFileSync(resolvedManual, JSON.stringify(extracted, null, 2) + "\n");

console.log(JSON.stringify({ ok: true, closure, harness: "Main.kt", stubsInClosure: false, removedFromClosure: removed, storeOnly: true, upstreamRoot, resolvedStubs: resolvedStubs.length, resolvedManual }));
