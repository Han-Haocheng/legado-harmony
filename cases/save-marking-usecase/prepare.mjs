import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = refsIdx >= 0 ? args[refsIdx + 1] : (process.env.ARKTS_PORT_CASE_REFS ?? "/mnt/d/Project/legado-with-MD3/.refs");
const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "b1/save-marking-usecase/closure-min");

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
console.log(JSON.stringify({ ok: true, closure, harness: "Main.kt", stubsInClosure: false, removedFromClosure: removed, storeOnly: true }));
