import { cpSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { resolve } from "node:path";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "b2/help-bubble-directory-transaction/closure-min");
if (!existsSync(closure)) {
  console.error("closure 缺失：" + closure);
  process.exit(2);
}
mkdirSync(closure, { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));
console.log(JSON.stringify({ ok: true, closure, harness: "Main.kt", stubsInClosure: false }));
