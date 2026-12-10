#!/usr/bin/env node
// case 的外部证据根（refs）解析（issue #7）。单一真源，prepare.mjs 不许再各写一份缺省。
//
// 为什么：#7 之前 49 个 prepare.mjs 把父仓 /mnt/d/Project/legado-with-MD3/.refs 写死在文件里。走
// "apk2hap case --case <id>" 时 case.json 的 external.refsDefault="refs" 会把 --refs 传进来、盖住这段缺省，
// 所以主路径一直是好的；但**直跑** node cases/<id>/prepare.mjs 就会回落到父仓——本仓是独立仓，新 clone 上没有
// 那个父仓，直接 ENOENT，且报错点离真因很远。
//
// 优先级不变：命令行 --refs > $ARKTS_PORT_CASE_REFS > 本仓 <repo>/refs。
// fail-closed：显式给出的 refs 不存在 → exit 2 并指出路径与来源，**不静默回落到仓内 refs/**。
import { existsSync, statSync } from "node:fs";
import { isAbsolute, resolve } from "node:path";

const REPO_ROOT = resolve(import.meta.dirname, "..");
export const DEFAULT_CASE_REFS = resolve(REPO_ROOT, "refs");
import { EXIT_USAGE } from './_cli.mjs';

export function caseRefs(explicit, options = {}) {
  const repoRoot = options.repoRoot ?? REPO_ROOT;
  let raw;
  let source;
  if (explicit !== undefined && explicit !== null && explicit !== "") {
    const value = String(explicit);
    if (value.startsWith("--")) {
      console.error("case-refs：--refs 缺少取值（下一个参数是 " + value + "）");
      process.exit(EXIT_USAGE);
    }
    raw = value;
    source = "命令行 --refs";
  } else {
    const env = process.env.ARKTS_PORT_CASE_REFS;
    if (env !== undefined && env !== "") {
      raw = env;
      source = "环境变量 ARKTS_PORT_CASE_REFS";
    }
  }
  if (raw === undefined) return resolve(repoRoot, "refs");
  const abs = isAbsolute(raw) ? raw : resolve(repoRoot, raw);
  if (!existsSync(abs) || !statSync(abs).isDirectory()) {
    console.error(
      "case-refs：refs 目录不存在：" + abs + "（来源：" + source + "）；" +
      "显式给出但不存在时一律 fail-closed，不静默回落到本仓 refs/（缺省值是 " + DEFAULT_CASE_REFS + "）",
    );
    process.exit(EXIT_USAGE);
  }
  return abs;
}

// 只有被当脚本执行时才打印解析结果（给「裸跑 prepare 实际读到哪个 refs」留可复算证据）。
const invokedDirectly = process.argv[1] !== undefined && resolve(process.argv[1]) === resolve(import.meta.filename ?? "");
if (invokedDirectly) console.log(caseRefs(process.argv[2]));
