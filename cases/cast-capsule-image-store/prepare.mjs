import { cpSync, mkdirSync, rmSync, existsSync } from "node:fs";
import { resolve } from "node:path";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "b2/cast-capsule-image-store/closure-min");
const gsonFile = resolve(closure, "src/main/java/io/legado/app/utils/GsonExtensions.kt");

if (!existsSync(closure)) {
  console.error("closure 缺失：" + closure + "（先跑 apk2hap extract-closure --root <repo>/app --entry src/main/java/io/legado/app/help/readaloud/cast/CastCapsuleStyleStore.kt）");
  process.exit(2);
}
mkdirSync(closure, { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
// GsonExtensions.kt 是 gson 商业服从的巨型文件（Gson/GsonBuilder/TypeToken/…），
// gen-golden 的 kotlinc classpath 不含外部 jar，无法编译；它只被 Store 的 prefs 读写用到，
// 而本 case 的 11 个场景都不碰序列化。剔除后由 manual-extractions 的内联桩提供 io.legado.app.utils.GSON。
const gsonRemoved = existsSync(gsonFile);
if (gsonRemoved) rmSync(gsonFile);
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));
console.log(JSON.stringify({ ok: true, closure, harness: "Main.kt", gsonExtensionsRemoved: gsonRemoved, stubsInClosure: false }));
