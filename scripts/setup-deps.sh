#!/usr/bin/env bash
# 安装 harmony/entry 的 ohpm 依赖 —— 没有 ohpm CLI 时的等价替代。
#
# 背景：harmony/.gitignore 忽略 **/oh_modules，依赖不入库；新 checkout 或本机
# 没有 ohpm CLI 时无法直接安装。本脚本从 ohpm registry 下载每个依赖的 HAR，
# 解到 entry/oh_modules，并为只有 package.json 的 npm 镜像包补上 hvigor 需要
# 的 oh-package.json5（GeneratePkgContextInfo 只认 oh-package.json5，缺了会报
# "Failed to resolve OhmUrl"）。
#
# 依赖：bash、curl、tar、node（>= 18）。
# 环境变量：
#   OHPM_REGISTRY   registry 前缀，默认 https://ohpm.openharmony.cn/ohpm
#   OHPM_CACHE_DIR  HAR 缓存目录，默认 ${XDG_CACHE_HOME:-$HOME/.cache}/legado-ohpm-har
set -euo pipefail

HARMONY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENTRY_DIR="${ENTRY_DIR:-$HARMONY_DIR/entry}"
MANIFEST="$ENTRY_DIR/oh-package.json5"
MODULES="$ENTRY_DIR/oh_modules"
CACHE_DIR="${OHPM_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/legado-ohpm-har}"
REGISTRY="${OHPM_REGISTRY:-https://ohpm.openharmony.cn/ohpm}"

FORCE=0
TOTAL=0
INSTALLED=0
SKIPPED=0

usage() {
  cat <<'EOF'
用法: bash harmony/scripts/setup-deps.sh [--force]

  (无参数)  按 entry/oh-package.json5 安装缺失依赖；已装且版本一致的跳过
  --force   忽略已装目录与 HAR 缓存，全部重新下载安装
EOF
}

die() {
  printf '错误: %s\n' "$*" >&2
  exit 1
}

# JSON5 子集（注释、尾逗号、双引号键/字符串）读写小工具。
# 子命令：deps <manifest> | probe <pkg-dir> | synth <pkg-dir>
json5() {
  node - "$@" <<'NODE'
'use strict';
const fs = require('fs');
const path = require('path');
const [cmd, ...rest] = process.argv.slice(2);

function stripJson5(text) {
  let out = '';
  let i = 0;
  const n = text.length;
  let inStr = false;
  while (i < n) {
    const c = text[i];
    if (inStr) {
      out += c;
      if (c === '\\') { out += text[i + 1] || ''; i += 2; continue; }
      if (c === '"') inStr = false;
      i++;
      continue;
    }
    if (c === '"') { inStr = true; out += c; i++; continue; }
    if (c === '/' && text[i + 1] === '/') { while (i < n && text[i] !== '\n') i++; continue; }
    if (c === '/' && text[i + 1] === '*') {
      i += 2;
      while (i < n && !(text[i] === '*' && text[i + 1] === '/')) i++;
      i += 2;
      continue;
    }
    out += c;
    i++;
  }
  return out.replace(/,(\s*[}\]])/g, '$1');
}

function readJson5(file) {
  const raw = fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '');
  return JSON.parse(stripJson5(raw));
}

function die(message) {
  console.error(message);
  process.exit(1);
}

if (cmd === 'deps') {
  const file = rest[0];
  let manifest;
  try {
    manifest = readJson5(file);
  } catch (e) {
    die('无法解析 ' + file + ': ' + e.message);
  }
  const deps = manifest.dependencies || {};
  for (const name of Object.keys(deps)) {
    console.log(name + '\t' + deps[name]);
  }
  process.exit(0);
}

if (cmd === 'probe') {
  const dir = rest[0];
  const ohPath = path.join(dir, 'oh-package.json5');
  const pjPath = path.join(dir, 'package.json');
  const hasOh = fs.existsSync(ohPath);
  let info = null;
  if (hasOh) {
    try { info = readJson5(ohPath); } catch (e) { info = null; }
  }
  if (!info && fs.existsSync(pjPath)) {
    try { info = readJson5(pjPath); } catch (e) { info = null; }
  }
  if (!info) process.exit(2);
  const main = info.main || '';
  const mainPath = main ? path.join(dir, main) : '';
  const mainOk = !mainPath || fs.existsSync(mainPath) || fs.existsSync(mainPath + '.js');
  const flags = [mainOk ? 'main-ok' : 'main-missing', hasOh ? 'has-oh-package' : 'no-oh-package'];
  console.log(String(info.version || '') + '\t' + flags.join(' '));
  process.exit(0);
}

if (cmd === 'synth') {
  const dir = rest[0];
  const ohPath = path.join(dir, 'oh-package.json5');
  if (fs.existsSync(ohPath)) {
    console.log('保留 registry 自带的 oh-package.json5');
    process.exit(0);
  }
  const pjPath = path.join(dir, 'package.json');
  if (!fs.existsSync(pjPath)) die('缺少 ' + pjPath + '，无法生成 oh-package.json5');
  let pj;
  try {
    pj = readJson5(pjPath);
  } catch (e) {
    die('无法解析 ' + pjPath + ': ' + e.message);
  }
  const oh = {
    name: pj.name || '',
    version: pj.version || '',
    description: pj.description || '',
    main: pj.module || pj.main || 'index.js',
    types: pj.types || '',
    license: pj.license || 'MIT',
    dependencies: pj.dependencies || {}
  };
  fs.writeFileSync(ohPath, JSON.stringify(oh, null, 2) + '\n');
  console.log('补写 oh-package.json5（main=' + oh.main + ', types=' + (oh.types || '无') + '）');
  process.exit(0);
}

die('未知子命令: ' + cmd);
NODE
}

for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "未知参数: $arg（--help 查看用法）" ;;
  esac
done

for cmd in curl tar node; do
  command -v "$cmd" >/dev/null 2>&1 || die "缺少命令: $cmd"
done
[ -f "$MANIFEST" ] || die "找不到依赖清单: $MANIFEST"

if [ -z "${OHPM_CACHE_DIR:-}" ] && ! mkdir -p "$CACHE_DIR" 2>/dev/null; then
  CACHE_DIR="${TMPDIR:-/tmp}/legado-ohpm-har"
  printf '提示: 默认缓存目录不可写，改用 %s\n' "$CACHE_DIR" >&2
fi
mkdir -p "$CACHE_DIR" || die "无法创建缓存目录: $CACHE_DIR"
EXTRACT_DIR="$(mktemp -d "$CACHE_DIR/.extract.XXXXXX")" || die "无法创建临时目录: $CACHE_DIR"
cleanup() { rm -rf "$EXTRACT_DIR"; }
trap cleanup EXIT

deps="$(json5 deps "$MANIFEST")" || die "读取依赖清单失败: $MANIFEST"
[ -n "$deps" ] || die "依赖清单里没有 dependencies: $MANIFEST"

printf '==> 依赖清单: %s\n' "$MANIFEST"
printf '==> 安装目录: %s\n' "$MODULES"
printf '==> HAR 缓存: %s\n\n' "$CACHE_DIR"

while IFS=$'\t' read -r name spec; do
  [ -n "$name" ] || continue
  TOTAL=$((TOTAL + 1))

  if [[ ! "$name" =~ ^(@[A-Za-z0-9._-]+/)?[A-Za-z0-9._-]+$ ]] || [[ "$name" == *..* ]]; then
    die "依赖名不合法: $name"
  fi
  # file: 依赖是仓库内的本地 HAR（@legado/jsengine = lib/quickjs），由脚本末尾的镜像步骤处理
  if [[ "$spec" == file:* ]]; then
    printf '  [本地] %-26s %s\n' "$name" "$spec"
    SKIPPED=$((SKIPPED + 1))
    continue
  fi
  if [[ ! "$spec" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][A-Za-z0-9._-]+)?$ ]]; then
    die "不支持非精确版本: $name@$spec（本脚本按精确版本下载，请在 $MANIFEST 固定版本）"
  fi

  dest="$MODULES/$name"
  installed_ver=""
  installed_flags=""
  if [ -d "$dest" ] && [ "$FORCE" = 0 ]; then
    probe="$(json5 probe "$dest" || true)"
    IFS=$'\t' read -r installed_ver installed_flags <<< "$probe"
    if [ "$installed_ver" = "$spec" ] && [[ "$installed_flags" == *main-ok* ]] && [[ "$installed_flags" == *has-oh-package* ]]; then
      printf '  [跳过] %-26s %s（已安装）\n' "$name" "$spec"
      SKIPPED=$((SKIPPED + 1))
      continue
    fi
  fi

  base="${name##*/}"
  cache_name="$(printf '%s' "$name" | tr '/@' '__')"
  har="$CACHE_DIR/$cache_name-$spec.har"
  if [ "$FORCE" = 1 ] || [ ! -s "$har" ]; then
    url="$REGISTRY/$name/-/$base-$spec.har"
    part="$har.part"
    errfile="$EXTRACT_DIR/curl.err"
    rm -f "$part"
    code=""
    if ! code="$(curl -sSL --connect-timeout 30 --max-time 300 \
        -o "$part" -w '%{http_code}' "$url" 2>"$errfile")"; then
      code="${code:-000}"
    fi
    [ -n "$code" ] || code=000
    if [ "$code" != "200" ]; then
      detail="$(tr -d '\r' <"$errfile" 2>/dev/null | tr '\n' ' ' || true)"
      [ -n "$detail" ] || detail="$(LC_ALL=C head -c 200 "$part" 2>/dev/null | tr '\n' ' ' || true)"
      rm -f "$part"
      die "下载失败: $name@$spec（HTTP $code）$url${detail:+；详情: $detail}"
    fi
    if ! tar tzf "$part" >/dev/null 2>&1; then
      rm -f "$part"
      die "下载内容不是合法 HAR: $name@$spec（HTTP $code）$url"
    fi
    mv -f "$part" "$har"
  fi

  rm -rf "$EXTRACT_DIR"
  mkdir -p "$EXTRACT_DIR"
  tar xzf "$har" -C "$EXTRACT_DIR" || die "解包失败: $name@$spec（$har）"

  if [ -d "$EXTRACT_DIR/package" ]; then
    src="$EXTRACT_DIR/package"
  elif [ -f "$EXTRACT_DIR/package.json" ] || [ -f "$EXTRACT_DIR/oh-package.json5" ]; then
    src="$EXTRACT_DIR"
  else
    die "HAR 结构异常（没有 package/ 也没有 package.json）: $name@$spec"
  fi

  rm -rf "$dest"
  mkdir -p "$(dirname "$dest")"
  cp -a "$src" "$dest" || die "复制失败: $name@$spec -> $dest"

  synth_note="$(json5 synth "$dest")" || die "生成 oh-package.json5 失败: $name@$spec"
  printf '  [安装] %-26s %-8s %s\n' "$name" "$spec" "$synth_note"
  INSTALLED=$((INSTALLED + 1))
done <<< "$deps"

# 本地 HAR：lib/quickjs 是 @legado/jsengine（QuickJS NAPI 桥），不是 ohpm 包，
# 需要手工镜像进 oh_modules（等价 ohpm 的 file: 依赖）。改了 lib/quickjs 后重跑本脚本。
LOCAL_HAR_SRC="$HARMONY_DIR/lib/quickjs"
LOCAL_HAR_DEST="$MODULES/@legado/jsengine"
if [ -f "$LOCAL_HAR_SRC/build-profile.json5" ]; then
  printf '\n==> 镜像本地 HAR lib/quickjs -> @legado/jsengine\n'
  # ohpm install 会把 file: 依赖装成软链；直接 tar 进软链会写回源目录，先摘掉链接
  if [ -L "$LOCAL_HAR_DEST" ]; then rm -f "$LOCAL_HAR_DEST"; fi
  mkdir -p "$LOCAL_HAR_DEST"
  tar -C "$LOCAL_HAR_SRC" \
    --exclude=build --exclude=.hvigor --exclude=oh_modules --exclude=native/obj \
    -cf - . | tar -C "$LOCAL_HAR_DEST" -xf -
  printf '  ok   %-26s %s\n' "@legado/jsengine" "本地 HAR"
fi

printf '\n==> 校验 %s\n' "$MODULES"
failed=0
while IFS=$'\t' read -r name spec; do
  [ -n "$name" ] || continue
  # file: 本地 HAR 由镜像步骤负责，不按 ohpm 版本校验
  if [[ "$spec" == file:* ]]; then
    if [ -f "$MODULES/$name/build-profile.json5" ]; then
      printf '  ok   %-26s %s\n' "$name" "本地 HAR"
    else
      printf '  FAIL %-26s 本地 HAR 未镜像\n' "$name"
      failed=$((failed + 1))
    fi
    continue
  fi
  dest="$MODULES/$name"
  probe="$(json5 probe "$dest" || true)"
  IFS=$'\t' read -r installed_ver installed_flags <<< "$probe"
  if [ "$installed_ver" = "$spec" ] && [[ "$installed_flags" == *main-ok* ]] && [[ "$installed_flags" == *has-oh-package* ]]; then
    printf '  ok   %-26s %s\n' "$name" "$installed_ver"
  else
    printf '  FAIL %-26s 期望 %s，实际 %s（%s）\n' "$name" "$spec" "${installed_ver:-缺失}" "${installed_flags:-无}"
    failed=$((failed + 1))
  fi
done <<< "$deps"

if [ "$failed" -ne 0 ]; then
  die "$failed 个依赖校验失败，详见上面输出"
fi
