#!/usr/bin/env bash
# l3-install.sh —— 本地签名 + 模拟器安装 + 冷启动冒烟（L3 点检一条命令跑完）
#
# 用途：把 hvigor 产出的 *-unsigned.hap 用本地链路签成可装包，装到模拟器，冷启动一次并抓布局树。
#
# !! 适用范围：仅本机 OpenHarmony 模拟器（默认 127.0.0.1:5555）!!
#    本脚本用 OpenHarmony SDK 自带「公开调试链」：
#      keystore  $SDK/lib/OpenHarmony.p12（口令 123456，公开材料）
#      leaf cert $SDK/lib/UnsgnedDebugProfileTemplate.json 内嵌的 development-certificate
#                （由 OpenHarmony Application CA 签发，公钥与该 p12 的私钥一致）
#      chain     leaf + Application CA + Application Root CA（顺序必须是 leaf→CA→root）
#      profile   由 UnsgnedDebugProfileTemplate.json 改 bundle-name/有效期/uuid 后现签
#    这条链只有 OpenHarmony 设备/模拟器镜像接受。真机（如 10.80.9.233:36963）走华为 CA 信任链，
#    必须换成用户自己的 .p12 + .cer + .p7b；而 build-profile.json5 里 signingConfigs 的
#    keyPassword/storePassword 是 DevEco 加密串（形如 0000001B49…），不能直接喂给 hap-sign-tool，
#    所以真机签名无法由本脚本代劳。
#
# 用法：
#   bash scripts/l3-install.sh
#   bash scripts/l3-install.sh --hap entry/build/default/outputs/default/entry-default-unsigned.hap \
#        --bundle io.legato.kazusa --ability EntryAbility --device 127.0.0.1:5555 \
#        --sdk /opt/deveco-sdk/openharmony-sdk/26.0.0/toolchains
#
# 口令：默认 123456（SDK 公开调试链）；可用环境变量 L3_KEYPWD / L3_STOREPWD 覆盖。脚本不回显口令。
set -euo pipefail

HARMONY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$HARMONY_ROOT/out/l3"
SIGN_DIR="$OUT_DIR/sign"
WORK_DIR="$HARMONY_ROOT/.tmp-work/l3"

# 双包命名（issue #194）：build.sh --source=main 保留旧名 entry-default-unsigned.hap（默认值
# 不变，兼容零改动），另在 out/ 复制 legado-<versionName>-main-<短sha>.hap 副本；
# 要测副本时 --hap out/legado-*.hap 覆盖。--source=subtree 产的是 HAR（库包），不进装机链。
HAP="$HARMONY_ROOT/entry/build/default/outputs/default/entry-default-unsigned.hap"
BUNDLE="io.legato.kazusa"
ABILITY="EntryAbility"
DEVICE="127.0.0.1:5555"
SDK="/opt/deveco-sdk/openharmony-sdk/26.0.0/toolchains"
KEYPWD="${L3_KEYPWD:-123456}"
STOREPWD="${L3_STOREPWD:-123456}"

APP_ALIAS="openharmony application release"
PROFILE_ALIAS="openharmony application profile debug"

usage() { sed -n "2,32p" "${BASH_SOURCE[0]}" | sed "s/^# \{0,1\}//"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --hap) HAP="$2"; shift 2 ;;
    --bundle) BUNDLE="$2"; shift 2 ;;
    --ability) ABILITY="$2"; shift 2 ;;
    --device) DEVICE="$2"; shift 2 ;;
    --sdk) SDK="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数: $1（--help 看用法）" >&2; exit 2 ;;
  esac
done

case "$HAP" in /*) ;; *) HAP="$HARMONY_ROOT/$HAP" ;; esac

JAR="$SDK/lib/hap-sign-tool.jar"
P12="$SDK/lib/OpenHarmony.p12"
TEMPLATE="$SDK/lib/UnsgnedDebugProfileTemplate.json"
PROFILE_CERT="$SDK/lib/OpenHarmonyProfileDebug.pem"
HDC="$SDK/hdc"

ok()   { printf "  PASS  %-22s %s\n" "$1" "$2"; }
bad()  { printf "  FAIL  %-22s %s\n" "$1" "$2"; }
info() { printf "  ..    %-22s %s\n" "$1" "$2"; }
die()  { bad "$1" "$2"; echo "l3-install: 中止于步骤「$1」" >&2; exit 1; }

echo "== L3 本地签名 + 模拟器安装 =="
echo "  hap=$HAP"
echo "  bundle=$BUNDLE ability=$ABILITY device=$DEVICE"
echo "  sdk=$SDK"

# ---- step 1: 前置检查 -------------------------------------------------------
for f in "$JAR" "$P12" "$TEMPLATE" "$PROFILE_CERT" "$HDC" "$HAP"; do
  [ -f "$f" ] || die "preflight" "缺文件: $f"
done
ok "preflight" "jar/p12/template/profileCert/hdc/hap 均在位（hap $(stat -c%s "$HAP") B）"
mkdir -p "$OUT_DIR" "$SIGN_DIR" "$WORK_DIR/logs"

# ---- step 2: 生成 profile 模板（bundle-name / 有效期 / uuid） ----------------
PROFILE_JSON="$SIGN_DIR/profile.json"
UUID="$(python3 - "$TEMPLATE" "$PROFILE_JSON" "$BUNDLE" <<'PY'
import json, sys, time, uuid
template, target, bundle = sys.argv[1], sys.argv[2], sys.argv[3]
data = json.load(open(template, encoding="utf-8"))
now = int(time.time())
data["bundle-info"]["bundle-name"] = bundle
data["validity"] = {"not-before": now - 3600, "not-after": now + 3 * 365 * 86400}
data["uuid"] = uid = str(uuid.uuid4())
json.dump(data, open(target, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(uid)
PY
)" || die "profile-template" "模板生成失败"
ok "profile-template" "bundle=$BUNDLE uuid=$UUID 有效期=now-1h..+3y"

# ---- step 3: sign-profile ---------------------------------------------------
P7B="$SIGN_DIR/debug.p7b"
if ! java -jar "$JAR" sign-profile -mode localSign \
      -keyAlias "$PROFILE_ALIAS" -keyPwd "$KEYPWD" -keystorePwd "$STOREPWD" \
      -keystoreFile "$P12" -signAlg SHA256withECDSA \
      -profileCertFile "$PROFILE_CERT" \
      -inFile "$PROFILE_JSON" -outFile "$P7B" >"$WORK_DIR/logs/sign-profile.log" 2>&1; then
  tail -3 "$WORK_DIR/logs/sign-profile.log" >&2
  die "sign-profile" "见 $WORK_DIR/logs/sign-profile.log"
fi
ok "sign-profile" "$(grep -o "sign-profile success" "$WORK_DIR/logs/sign-profile.log" | tail -1) → $(stat -c%s "$P7B") B"

# ---- step 4: 组三段证书链（leaf→CA→root，顺序不能靠 glob） ------------------
CHAIN="$SIGN_DIR/app-chain.pem"
LEAF="$SIGN_DIR/leaf.cer"; CA="$SIGN_DIR/ca.cer"; ROOT="$SIGN_DIR/root-ca.cer"
python3 - "$TEMPLATE" "$LEAF" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
open(sys.argv[2], "w", encoding="utf-8").write(data["bundle-info"]["development-certificate"])
PY
keytool -exportcert -rfc -alias "openharmony application ca" -keystore "$P12" \
  -storetype PKCS12 -storepass "$STOREPWD" -file "$CA" >/dev/null 2>&1 \
  || die "cert-chain" "导出 Application CA 失败"
keytool -exportcert -rfc -alias "openharmony application root ca" -keystore "$P12" \
  -storetype PKCS12 -storepass "$STOREPWD" -file "$ROOT" >/dev/null 2>&1 \
  || die "cert-chain" "导出 Application Root CA 失败"
cat "$LEAF" "$CA" "$ROOT" >"$CHAIN"
CNT="$(grep -c "BEGIN CERTIFICATE" "$CHAIN" || true)"
[ "$CNT" = "3" ] || die "cert-chain" "链内证书数=$CNT（应为 3）"
ok "cert-chain" "leaf→CA→root 三段（注意：p12 里的 release 证书是自签的，不能当 leaf）"

# ---- step 5: sign-app -------------------------------------------------------
SIGNED="$OUT_DIR/$BUNDLE-signed.hap"
if ! java -jar "$JAR" sign-app -mode localSign \
      -keyAlias "$APP_ALIAS" -keyPwd "$KEYPWD" -keystorePwd "$STOREPWD" \
      -keystoreFile "$P12" -signAlg SHA256withECDSA \
      -appCertFile "$CHAIN" -profileFile "$P7B" \
      -inFile "$HAP" -outFile "$SIGNED" >"$WORK_DIR/logs/sign-app.log" 2>&1; then
  tail -5 "$WORK_DIR/logs/sign-app.log" >&2
  die "sign-app" "见 $WORK_DIR/logs/sign-app.log"
fi
ok "sign-app" "Sign Hap success → $SIGNED（$(stat -c%s "$SIGNED") B）"

# ---- step 6: hdc 连接 -------------------------------------------------------
"$HDC" kill >/dev/null 2>&1 || true
"$HDC" start >/dev/null 2>&1 || true
sleep 2
CONN="$("$HDC" tconn "$DEVICE" 2>&1 || true)"
if ! "$HDC" list targets 2>/dev/null | grep -qx "$DEVICE"; then
  bad "hdc-connect" "$CONN"; echo "hdc list targets:"; "$HDC" list targets; exit 1
fi
ok "hdc-connect" "target=$DEVICE（$("$HDC" -t "$DEVICE" shell param get const.ohos.apiversion 2>/dev/null | tr -d "\r") API）"

# ---- step 7: install --------------------------------------------------------
INSTALL_LOG="$WORK_DIR/logs/install.log"
if ! "$HDC" -t "$DEVICE" install -r "$SIGNED" >"$INSTALL_LOG" 2>&1; then
  tail -5 "$INSTALL_LOG" >&2
  die "install" "见 $INSTALL_LOG"
fi
if grep -qi "install bundle successfully" "$INSTALL_LOG"; then
  ok "install" "$(grep -i "install bundle successfully" "$INSTALL_LOG" | tail -1 | cut -c1-96)"
else
  tail -5 "$INSTALL_LOG" >&2
  die "install" "未见 install bundle successfully"
fi

# ---- step 8: 冷启动 ---------------------------------------------------------
"$HDC" -t "$DEVICE" shell aa force-stop "$BUNDLE" >/dev/null 2>&1 || true
START_OUT="$("$HDC" -t "$DEVICE" shell aa start -a "$ABILITY" -b "$BUNDLE" 2>&1 | tr -d "\r" || true)"
echo "$START_OUT" | grep -q "start ability successfully" \
  || die "cold-start" "$(echo "$START_OUT" | tail -2)"
ok "cold-start" "$(echo "$START_OUT" | grep -o "start ability successfully")"
sleep 4

# ---- step 9: 进程校验 -------------------------------------------------------
PID="$("$HDC" -t "$DEVICE" shell pidof "$BUNDLE" 2>/dev/null | tr -d "\r" | head -1)"
[ -n "$PID" ] || die "pid" "pidof 为空（进程未存活）"
ok "pid" "pid=$PID 存活"

# ---- step 10: 布局树 + 截屏 -------------------------------------------------
LAY_DEV="/data/local/tmp/l3-lay.json"; LAY_LOCAL="$WORK_DIR/lay.json"
SHOT_DEV="/data/local/tmp/l3-shot.jpeg"; SHOT_LOCAL="$WORK_DIR/shot.jpeg"
"$HDC" -t "$DEVICE" shell uitest dumpLayout -p "$LAY_DEV" >/dev/null 2>&1 \
  || die "dumpLayout" "uitest dumpLayout 失败"
"$HDC" -t "$DEVICE" file recv "$LAY_DEV" "$LAY_LOCAL" >/dev/null 2>&1 \
  || die "dumpLayout" "file recv 失败"
[ -s "$LAY_LOCAL" ] || die "dumpLayout" "布局树为空"
ok "dumpLayout" "$LAY_LOCAL（$(stat -c%s "$LAY_LOCAL") B）"
"$HDC" -t "$DEVICE" shell snapshot_display -f "$SHOT_DEV" >/dev/null 2>&1 || true
"$HDC" -t "$DEVICE" file recv "$SHOT_DEV" "$SHOT_LOCAL" >/dev/null 2>&1 || true
[ -s "$SHOT_LOCAL" ] && ok "snapshot" "$SHOT_LOCAL（$(stat -c%s "$SHOT_LOCAL") B）" \
  || info "snapshot" "截图未取到（不影响结论）"

# ---- 收口 ------------------------------------------------------------------
echo
echo "== 完成 =="
echo "  signed: $SIGNED"
echo "  layout: $LAY_LOCAL"
echo "  logs  : $WORK_DIR/logs/"
echo "  提醒  : 本包仅模拟器可装；真机需用户 .p12/.cer/.p7b（见文件头说明）"
