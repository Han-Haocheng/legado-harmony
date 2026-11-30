#!/usr/bin/env node
// 上游 pin 校验（issue #8）：UPSTREAM.lock 的 commit + 被读上游文件清单（同文件 files: 块）逐文件 sha256。
//
// 为什么需要它：cases/ 里 27 个 prepare.mjs 会读「本机某个上游工作副本」。UPSTREAM.lock 只声明了 commit，
// 但读文件时没人核对，于是同一 case 在「上游副本停在 pin 上」和「上游副本停在三天后」两台机器上会静默产出
// 不同 golden，且 sha 校验只会报「golden 变了」，不会告诉你是源换了。本脚本把「读了哪些文件、每个文件该是多少
// 字节」钉成清单，任何一处漂移都 fail-closed。
//
// 两种校验强度：
//   1) 静态读：清单逐文件 sha256（sha256 取自 UPSTREAM.lock 的 commit，即 pin 的 blob 内容）——不需要 git。
//   2) 动态读：extract-closure 会按上游整棵树重抽闭包，清单管不到 → 要求「上游工作副本 HEAD == lock commit」，
//      否则拒绝在漂移基线上重建闭包。
//
// 退出码：0 一致；3 输入未 pin（与 apk2hap 的 EXIT_NOT_READY 同义：外部前置未就绪，不是工具故障）；
//         2 用法错误。
//
// 用法：
//   node scripts/upstream-pin.mjs [--json]
//   node scripts/upstream-pin.mjs --require-commit <entry>   # 动态读前用：HEAD 必须等于 pin
//   bash scripts/check-upstream-pin.sh                       # 同上，薄包装
//
// 库用法（prepare.mjs）：
//   import { assertUpstreamPin, assertUpstreamPinForExtraction } from "../../scripts/upstream-pin.mjs";
//   assertUpstreamPin(repoRoot);                              // 静态读上游文件前
//   assertUpstreamPinForExtraction(repoRoot, entryRel);       // spawn extract-closure 前
import { createHash } from "node:crypto";
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, statSync } from "node:fs";
import { join, resolve } from "node:path";

const REPO_ROOT = resolve(import.meta.dirname, "..");
const LOCK_PATH = resolve(REPO_ROOT, "UPSTREAM.lock");
const EXIT_OK = 0;
const EXIT_USAGE = 2;
const EXIT_NOT_PINNED = 3;
const DEFAULT_LOCAL_PATH = "/mnt/d/Project/legado-with-MD3";

/** 解析 UPSTREAM.lock：key: value 逐行；缩进行属于上一个空值键（files: 块）。未知键忽略。 */
export function readUpstreamLock(lockPath = LOCK_PATH) {
  const raw = readFileSync(lockPath, "utf8");
  const lock = { files: [] };
  let blockKey = null;
  for (const line of raw.split("\n")) {
    if (line.trim() === "" || line.trimStart().startsWith("#")) continue;
    const indented = /^[ \t]/.test(line);
    if (indented && blockKey) {
      const entry = parseFileEntry(line);
      if (entry) lock[blockKey].push(entry);
      continue;
    }
    const m = line.match(/^([A-Za-z][A-Za-z0-9_-]*)\s*:\s*(.*)$/);
    if (!m) continue;
    const [, key, value] = m;
    if (value === "") {
      blockKey = key;
      lock[key] = [];
    } else {
      blockKey = null;
      lock[key] = value;
    }
  }
  if (!lock.repo || !lock.commit) {
    throw new Error("UPSTREAM.lock 缺 repo 或 commit（缺任一项一律显式报错，不静默跑空）：" + lockPath);
  }
  if (lock.files.length === 0) {
    throw new Error("UPSTREAM.lock 的 files: 块为空（被读上游文件清单是 pin 的一部分）：" + lockPath);
  }
  return lock;
}

function parseFileEntry(line) {
  const m = line.trim().match(/^([0-9a-f]{64})\s+(\S.*)$/);
  if (!m) return null;
  return { sha256: m[1], path: m[2].trim() };
}

/** 上游根解析顺序：APK2HAP_UPSTREAM_ROOT > UPSTREAM.lock localPath > 缺省 /mnt/d/Project/legado-with-MD3。 */
export function resolveUpstreamRoot(lock = readUpstreamLock(), env = process.env) {
  const fromEnv = env.APK2HAP_UPSTREAM_ROOT;
  const root = fromEnv && fromEnv !== "" ? fromEnv : (lock.localPath && lock.localPath !== "" ? lock.localPath : DEFAULT_LOCAL_PATH);
  return resolve(root);
}

function sha256File(abs) {
  return createHash("sha256").update(readFileSync(abs)).digest("hex");
}

function git(root, args, input) {
  return spawnSync("git", ["-C", root, ...args], { encoding: "utf8", input });
}

/** 静态读校验：清单逐文件 sha256。返回 {ok, checked, errors[]}，不退出进程。 */
export function verifyUpstreamFiles({ root, lock = readUpstreamLock() } = {}) {
  const errors = [];
  let checked = 0;
  if (!root || !existsSync(root) || !statSync(root).isDirectory()) {
    errors.push("上游工作副本不存在：" + root + "（用 APK2HAP_UPSTREAM_ROOT 指向它，或看 UPSTREAM.lock 的 localPath）");
    return { ok: false, checked: 0, errors, head: null };
  }
  for (const entry of lock.files) {
    const abs = join(root, entry.path);
    checked += 1;
    if (!existsSync(abs)) {
      errors.push("被读上游文件缺失：" + entry.path + "（上游根 " + root + "）");
      continue;
    }
    const actual = sha256File(abs);
    if (actual !== entry.sha256) {
      errors.push("被读上游文件与 pin 不一致：" + entry.path + " 期望 sha256=" + entry.sha256 + " 实际 sha256=" + actual);
    }
  }
  return { ok: errors.length === 0, checked, errors, head: headOf(root) };
}

function gitToplevel(root) {
  const r = git(root, ["rev-parse", "--show-toplevel"]);
  return r.status === 0 ? String(r.stdout).trim() : null;
}

export function headOf(root) {
  if (!existsSync(root)) return null;
  const top = gitToplevel(root);
  // 上游根必须是它自己 git 工作树的顶层：否则 .git 属于外层仓（例如 .tmp-work 下的副本），
  // 拿到的 HEAD 不是上游的，核对会变成假红/假绿。
  if (top === null || resolve(top) !== resolve(root)) return null;
  const r = git(root, ["rev-parse", "HEAD"]);
  return r.status === 0 ? String(r.stdout).trim() : null;
}

function reportErrors(errors, prefix) {
  process.stderr.write(prefix + "：上游输入未 pin 一致，拒绝继续（fail-closed）\n");
  for (const e of errors) process.stderr.write("  - " + e + "\n");
  process.stderr.write("  修法：把上游工作副本 checkout 到 UPSTREAM.lock 的 commit，或用 APK2HAP_UPSTREAM_ROOT 指向 pin 上的副本；\n");
  process.stderr.write("  若确认 pin 该推进：bash scripts/sync-upstream.sh --pin <sha> --write 后重生成 files: 块。\n");
}

/** prepare 静态读上游文件前调用；不一致直接 exit 3（不返回）。 */
export function assertUpstreamPin(root, { label = "upstream-pin" } = {}) {
  const result = verifyUpstreamFiles({ root });
  if (!result.ok) {
    reportErrors(result.errors, label);
    process.exit(EXIT_NOT_PINNED);
  }
  return result;
}

/** spawn extract-closure 前调用：动态读整棵上游树，清单管不住，必须 HEAD == pin。 */
export function assertUpstreamPinForExtraction(root, entry, { label = "upstream-pin" } = {}) {
  const lock = readUpstreamLock();
  const result = verifyUpstreamFiles({ root, lock });
  const errors = [...result.errors];
  const head = result.head;
  if (head === null) {
    errors.push("上游根不是 git 工作副本，无法核对 HEAD：" + root + "（extract-closure 需要按 pin 的 commit 抽闭包）");
  } else if (head !== lock.commit) {
    errors.push(
      "上游工作副本 HEAD=" + head + " ≠ UPSTREAM.lock commit=" + lock.commit +
      "；本 case 需要 extract-closure 按上游树重建闭包（entry " + entry + "），拒绝在漂移基线上重建",
    );
  }
  if (errors.length > 0) {
    reportErrors(errors, label + "(" + (entry || "extract-closure") + ")");
    process.exit(EXIT_NOT_PINNED);
  }
  return result;
}

/** CLI：清单 + 「清单是否真的来自 pin commit」+ HEAD 漂移提示。 */
function main(argv) {
  const json = argv.includes("--json");
  const idx = argv.indexOf("--require-commit");
  const requireCommit = idx >= 0 ? argv[idx + 1] : null;
  if (idx >= 0 && !requireCommit) {
    process.stderr.write("用法：node scripts/upstream-pin.mjs [--json] [--require-commit <entry>]\n");
    process.exit(EXIT_USAGE);
  }
  let lock;
  let root;
  try {
    lock = readUpstreamLock();
    root = resolveUpstreamRoot(lock);
  } catch (error) {
    process.stderr.write("upstream-pin：" + (error instanceof Error ? error.message : String(error)) + "\n");
    process.exit(EXIT_USAGE);
  }
  const result = verifyUpstreamFiles({ root, lock });
  const errors = [...result.errors];
  const warnings = [];

  // 清单必须真的来自 pin 的 commit：否则「换 pin 但没重生成清单」会变成新的静默换源。
  const head = result.head;
  if (head === null) {
    warnings.push("上游根不是它自己的 git 工作副本顶层（" + root + "）：只做了清单 sha256 校验，未核对清单是否来自 pin commit");
  } else {
    const hasPin = git(root, ["cat-file", "-e", lock.commit + "^{commit}"]).status === 0;
    if (!hasPin) {
      warnings.push("pin commit 不在本机上游仓里，跳过「清单是否来自 pin」核对：" + lock.commit);
    } else {
      const blobCheck = git(root, ["cat-file", "--batch-check"], lock.files.map((f) => lock.commit + ":" + f.path).join("\n") + "\n");
      if (blobCheck.status === 0) {
        const lines = String(blobCheck.stdout).split("\n").filter((l) => l !== "");
        lock.files.forEach((entry, i) => {
          const line = lines[i] ?? "";
          if (!/^[0-9a-f]{40} blob \d+$/.test(line)) {
            errors.push("清单条目不在 pin commit 里：" + entry.path + "（pin " + lock.commit + "）");
          }
        });
      } else {
        warnings.push("git cat-file 读取 pin commit 失败，跳过「清单是否来自 pin」核对：" + lock.commit);
      }
    }
    if (head !== lock.commit) {
      warnings.push("上游工作副本 HEAD=" + head + " ≠ pin " + lock.commit + "：被读文件逐字节一致时 golden 不受影响，但上游不是 pin 状态");
    }
  }

  if (requireCommit && head !== lock.commit) {
    errors.push(
      "上游工作副本 HEAD=" + head + " ≠ UPSTREAM.lock commit=" + lock.commit +
      "；extract-closure 按整棵上游树重建闭包（entry " + requireCommit + "），拒绝在漂移基线上重建",
    );
  }

  const ok = errors.length === 0;
  if (json) {
    process.stdout.write(JSON.stringify({ ok, root, pin: lock.commit, head, checked: result.checked, errors, warnings }, null, 2) + "\n");
  } else {
    for (const w of warnings) process.stdout.write("WARN " + w + "\n");
    for (const e of errors) process.stdout.write("ERROR " + e + "\n");
    process.stdout.write(
      (ok ? "OK " : "FAIL ") + "upstream-pin：" + result.checked + " 个被读上游文件" +
      (ok ? "与 pin 逐字节一致" : "未通过校验") + "（pin " + lock.commit + "，root " + root + "）\n",
    );
  }
  process.exit(ok ? EXIT_OK : EXIT_NOT_PINNED);
}

// 只有被当脚本执行时才跑 CLI；prepare.mjs import 本模块时不得触发主流程。
const invokedDirectly = process.argv[1] !== undefined && resolve(process.argv[1]) === resolve(import.meta.filename ?? "");
if (invokedDirectly) main(process.argv.slice(2));
