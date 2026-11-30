#!/usr/bin/env bash
# test-tier.sh —— Harmony 测试四档入口。固定顺序 L0 → L1 → L2 → L3：先便宜后贵，
# 避免在贵档（reach/设备）上才发现低级错误。
#
# ── 何时该用哪档 ────────────────────────────────────────────────────────────
# L0  只编译（约 30s）  改了产品 .ets（entry/src/main/ets/**）时的第一道兜底。
#                      只改 cases/** 不要跑（语料不产生 HAP 产物）。
# L1  受影响切片        日常提交前的默认档（≈10–30s/条，看条数）。按 select-tests 选中的
#                      case 跑 gate --changed；带结果缓存，没变的 case 记 SKIPPED_CACHED。
#                      默认复用热 refs（.tmp-work/refs），不每次重建闭包/golden。
# L2  产品可达（40–60s）改了产品树、build-profile.json5、entry/oh-package.json5 时跑；
#                      合并前必跑（gate-harmony-reach --product-tree，判据 arktsErrors===0）。
# L3  设备点检（3–5min）改了 UI/数据链路，或收口验收时跑；模拟器 127.0.0.1:5555。
#
# ── 口径 ────────────────────────────────────────────────────────────────────
# 日常：只跑 L1（改了产品再补 L2）。
# 合并前：L1 + L2 + L3（L0 已被 L2 的产品树编译覆盖，单跑 L0 只在想快速看编译错误时用）。
# 同一改动反复跑：第二次起 L1 会走缓存；只想重跑上次红项加 --rerun-failed。
# 验证「prepare 自举」：L1 加 --cold（临时空 refs，方案是每条重跑 extract-closure/gen-golden，慢）。
#
# 用法：
#   bash scripts/test-tier.sh <l0|l1|l2|l3|all> [选项]
# 选项：
#   --cold          L1 用临时空 refs（验 prepare 自举；默认热 refs）
#   --base <ref>    L1 的对比基线（默认读 UPSTREAM.lock 的 commit，比上游 Android 仓）
#   --no-cache      L1 忽略结果缓存，强制全跑（合并前）
#   --rerun-failed  L1 只重跑上次报告里的 FAIL/SKIP
#   --report <f>    L1 报告落盘路径
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = HERE/..（产品树根就是仓根）
REPO_ROOT="$(cd "$HERE/.." && pwd)"
# hvigor shim：apk2hap 的 DEFAULT_HVIGOR 是写死的绝对路径（工具缺陷，已报上游），
# 独立仓必须显式指到本仓 .ohos-tools，否则会静默用到别处的 node_modules 或直接 SKIP。
export HVIGOR_HOME="${HVIGOR_HOME:-$REPO_ROOT/.ohos-tools/node_modules}"
HOT_REFS="$REPO_ROOT/.tmp-work/refs"
CACHE_DIR="$REPO_ROOT/.tmp-work/cache"
REPORTS="$REPO_ROOT/.tmp-work/reports"
HVIGORW="${HVIGORW:-hvigorw}"

TIER="${1:-}"
[ -z "$TIER" ] && { echo "用法: bash scripts/test-tier.sh <l0|l1|l2|l3|all> [--cold] [--base <ref>] [--no-cache] [--rerun-failed]" >&2; exit 2; }
shift || true

COLD=0
L1_ARGS=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --cold) COLD=1; shift ;;
    --no-cache) L1_ARGS+=("--no-cache"); shift ;;
    --rerun-failed) L1_ARGS+=("--rerun-failed"); shift ;;
    --base) L1_ARGS+=("--base" "${2:-}"); shift 2 ;;
    --report) L1_ARGS+=("--report" "${2:-}"); shift 2 ;;
    *) echo "未知参数：$1" >&2; exit 2 ;;
  esac
done

mkdir -p "$REPORTS" "$CACHE_DIR"

tier_l0() {
  # ---------------------------------------------------------------------------
  # L0 口径（2026-11-28 用户裁决，判据写死，不许放宽）：
  #   L0 只回答「能编译 + 能打包」。**签名从来不是 L0 的判据**。
  #   通过条件（三条同时满足）：
  #     a) 日志里 `ArkTS:ERROR` 计数 = 0；
  #     b) 出现 `Finished :entry:default@CompileArkTS`；
  #     c) 出现 `Finished :entry:default@PackageHap`（或等价打包完成行）。
  #   签名豁免（仅此一种）：失败的**只有** `:entry:default@SignHap`，且错误文本命中
  #     `00303107` / `Invalid profile value` / `p7b` → 判 PASS 并打印 `sign=SKIPPED-ENV`。
  #   其它任何失败（CompileArkTS 报错、PackageHap 未完成、OOM/构建锁、其它错误码）一律 FAIL；
  #   不许因为「看见 SignHap」就放过。
  # 为什么：`build-profile.json5` 的 `app.signingConfigs` 是用户本机未提交的个人配置（随历史带入本仓），
  #   缺 `~/.ohos/config/openharmony/auto_ohos_*.p7b` 时 SignHap 必红，而签名与「能不能编译/打包」
  #   无关；把它算进 L0 等于让 L0 永久作废。编译/打包的失败仍由 a/b/c 三条严格兜住。
  # ---------------------------------------------------------------------------
  local log="$REPORTS/l0.log"
  local plain arkts compile package sign_state=ok sign_exempt=0 rc=0
  mkdir -p "$REPORTS"
  echo "[L0] 只编译：$HVIGORW assembleHap --no-daemon（cwd=仓根；日志 $log）"
  ( cd "$REPO_ROOT" && "$HVIGORW" assembleHap --no-daemon ) >"$log" 2>&1 || rc=$?
  plain="$(sed $'s/\x1b\\[[0-9;]*m//g' "$log")"

  arkts="$(printf '%s\n' "$plain" | grep -c 'ArkTS:ERROR' || true)"
  if printf '%s\n' "$plain" | grep -q 'Finished :entry:default@CompileArkTS'; then compile=ok; else compile=missing; fi
  if printf '%s\n' "$plain" | grep -qE 'Finished :entry:default@(PackageHap|Package)'; then package=ok; else package=missing; fi

  if [ "$rc" -ne 0 ]; then
    local only_sign=1 saw_sign=0 failed_tasks task
    failed_tasks="$(printf '%s\n' "$plain" | grep -oE 'Failed :[A-Za-z0-9_:@]+' | sed 's/^Failed ://' | sort -u)"
    if [ -n "$failed_tasks" ]; then
      while IFS= read -r task; do
        [ -z "$task" ] && continue
        case "$task" in
          *@SignHap*) saw_sign=1 ;;
          *) only_sign=0 ;;
        esac
      done <<< "$failed_tasks"
    else
      only_sign=0
    fi
    if [ "$saw_sign" = "1" ] && [ "$only_sign" = "1" ] \
      && printf '%s\n' "$plain" | grep -qE '00303107|Invalid profile value|\.p7b'; then
      sign_exempt=1
      sign_state=SKIPPED-ENV
    fi
  fi

  local reason=""
  [ "$arkts" -eq 0 ] || reason="arktsErrors=$arkts"
  [ "$compile" = "ok" ] || reason="${reason:+$reason,}compile=$compile"
  [ "$package" = "ok" ] || reason="${reason:+$reason,}package=$package"
  { [ "$rc" -eq 0 ] || [ "$sign_exempt" = "1" ]; } || reason="${reason:+$reason,}exit=$rc"

  if [ -z "$reason" ]; then
    echo "[l0] PASS arktsErrors=$arkts compile=$compile package=$package sign=$sign_state"
    return 0
  fi
  echo "[l0] FAIL reason=$reason"
  printf '%s\n' "$plain" | grep -E 'ERROR|error:' | head -5
  echo "[l0] 完整日志：$log"
  return 1
}

tier_l1() {
  local refs
  if [ "$COLD" = "1" ]; then
    refs="$(mktemp -d /tmp/harmony-cold-refs-XXXXXX)"
    echo "[L1] 冷启动 refs（验 prepare 自举）：$refs（每条会重跑 extract-closure/gen-golden）"
  else
    refs="$HOT_REFS"
    mkdir -p "$refs"
    # 热 refs 只补齐缺的 case 子目录（按 case 粒度，不整车道覆盖；已存在的闭包不动）
    seeded=0
    for lane in b1 b2 b3 s1 s2; do
      [ -d "$REPO_ROOT/refs/$lane" ] || continue
      mkdir -p "$refs/$lane"
      for dir in "$REPO_ROOT/refs/$lane"/*; do
        [ -e "$dir" ] || continue
        name="$(basename "$dir")"
        if [ ! -e "$refs/$lane/$name" ]; then cp -a "$dir" "$refs/$lane/$name"; seeded=$((seeded+1)); fi
      done
    done
    [ "$seeded" -gt 0 ] && echo "[L1] 热 refs 补齐 $seeded 个闭包（从入仓 refs/ 按 case 复制，一次性）"
    echo "[L1] 受影响切片：gate --changed --refs $refs（热 refs，命中缓存则跳过）"
  fi
  local rc=0
  node "$HERE/gate-harmony-slice.mjs" --changed --refs "$refs" \
    "${L1_ARGS[@]}" --report "${REPORTS}/l1.json" || rc=$?
  [ "$COLD" = "1" ] && rm -rf "$refs"
  return "$rc"
}

tier_l2() {
  echo "[L2] 产品可达：gate-harmony-reach --product-tree（判据 arktsErrors===0）"
  node "$HERE/gate-harmony-reach.mjs" --product-tree --report "$REPORTS/reach.json"
}

tier_l3() {
  local serial="${HARMONY_DEVICE:-127.0.0.1:5555}"
  echo "[L3] 设备点检：模拟器 $serial（3–5 分钟）"
  hdc tconn "$serial" >/dev/null 2>&1 || true
  local targets
  targets="$(hdc list targets 2>/dev/null || true)"
  if ! printf '%s' "$targets" | grep -q "$serial"; then
    echo "[L3] 失败：连不上 $serial（hdc list targets: $targets）" >&2
    return 2
  fi
  if [ -f "$HERE/device-check.sh" ]; then
    # 真点检实现（issue #2）：判据见 docs/facts/l3-emulator-check.md §9
    bash "$HERE/device-check.sh" "$serial"
    return $?
  fi
  if [ -f "$HERE/device-check.mjs" ]; then
    node "$HERE/device-check.mjs" --serial "$serial"
    return $?
  fi
  # fail-closed（issue #2）：旧实现在这里跑 hdc shell "bm get -u" 后 return $?，
  # 只要设备连得上这条命令必然 exit 0，等于什么都没验却报绿。缺实现必须红。
  echo "[L3] 失败：缺少点检实现——$HERE/device-check.sh 与 $HERE/device-check.mjs 都不存在。" >&2
  echo "[L3] fail-closed：不再用必然 0 的命令冒充点检（issue #2）。" >&2
  return 3
}

rc=0
case "$TIER" in
  l0) tier_l0 || rc=$? ;;
  l1) tier_l1 || rc=$? ;;
  l2) tier_l2 || rc=$? ;;
  l3) tier_l3 || rc=$? ;;
  all)
    tier_l0 || rc=$?
    if [ "$rc" = "0" ]; then tier_l1 || rc=$?; fi
    if [ "$rc" = "0" ]; then tier_l2 || rc=$?; fi
    if [ "$rc" = "0" ]; then tier_l3 || rc=$?; fi
    ;;
  *) echo "未知档位：$TIER（可选 l0|l1|l2|l3|all）" >&2; rc=2 ;;
esac
if [ "$rc" = "0" ]; then echo "[$TIER] OK"; else echo "[$TIER] FAIL rc=$rc" >&2; fi
exit "$rc"
