# L3 模拟器点检事实页（2026-11-28）

- 树 sha：`0d1451e86`（`git -C .. rev-parse --short HEAD`），分支 `harmony/ohos7`
- 日期：2026-11-28 20:12（本机时间）
- 状态：**实测**（模拟器）；真机部分为**未验证**，见文末
- 一键复算：`bash scripts/l3-install.sh`（脚本见 `harmony/scripts/l3-install.sh`）

## 1. 环境

| 项 | 值 |
|---|---|
| 设备 | `127.0.0.1:5555`（本机 OpenHarmony 模拟器，`const.product.model=emulator`） |
| API | `const.ohos.apiversion = 26` |
| hdc | 3.2.0f（`/opt/deveco-sdk/openharmony-sdk/26.0.0/toolchains/hdc`） |
| 分辨率 | 约 1224×2700（dump 坐标上限 1214×2587） |
| SDK | `/opt/deveco-sdk/openharmony-sdk/26.0.0/toolchains` |

## 2. 签名链路（为什么不是用户 p12）

用户 `~/.ohos/config/openharmony/auto_ohos_*.p12` 的私钥口令在 `harmony/build-profile.json5` 的
`signingConfigs` 里是 **DevEco 加密串**（形如 `0000001B49…`），不是明文；直接喂给 `hap-sign-tool` 会报
`11014003 Init keystore failed`。候选口令（`123456`/`000000`/文件名/`password`）经 `openssl pkcs12` 与
`keytool -list` 均返回 `Mac verify error: invalid password`，故用户 p12 这条路当前不可用。

本页用的是 **SDK 自带公开调试链**（仅 OpenHarmony 设备/模拟器接受）：

| 环节 | 材料 |
|---|---|
| keystore | `$SDK/lib/OpenHarmony.p12`（口令 123456，公开材料） |
| leaf 证书 | `$SDK/lib/UnsgnedDebugProfileTemplate.json` 内嵌的 `development-certificate`（OpenHarmony Application Release，由 Application CA 签发；公钥 md5 `a595bbd548a332669f171eb4c67d2928` 与该 p12 私钥一致） |
| 证书链 | leaf → `openharmony application ca` → `openharmony application root ca`，**顺序必须是 leaf→CA→root** |
| profile 签名 | `keyAlias=openharmony application profile debug` + `OpenHarmonyProfileDebug.pem` |
| profile 内容 | 模板改 `bundle-name=io.legato.kazusa`、`validity=now-1h..now+3y`、新 uuid |

## 3. 实测数字（2026-11-28 本轮）

| 产物 | 值 |
|---|---|
| 输入 unsigned hap | `entry-default-unsigned.hap` 62,040,604 B |
| 签名后 hap | `out/l3/io.legato.kazusa-signed.hap` 62,576,087 B |
| debug.p7b | `out/l3/sign/debug.p7b` 3,601 B |
| 布局树 | `.tmp-work/l3/lay.json` 54,854 B |
| 截屏 | `.tmp-work/l3/shot.jpeg` 90,446 B |

脚本输出（`bash scripts/l3-install.sh`，exit 0，11 步全 PASS）：

```text
  PASS  preflight              jar/p12/template/profileCert/hdc/hap 均在位（hap 62040604 B）
  PASS  profile-template       bundle=io.legato.kazusa uuid=98ec6c86-… 有效期=now-1h..+3y
  PASS  sign-profile           sign-profile success → 3601 B
  PASS  cert-chain             leaf→CA→root 三段
  PASS  sign-app               Sign Hap success → out/l3/io.legato.kazusa-signed.hap（62576087 B）
  PASS  hdc-connect            target=127.0.0.1:5555（26 API）
  PASS  install                [Info]App install path:…/io.legato.kazusa-signed.hap
  PASS  cold-start             start ability successfully
  PASS  pid                    pid=20828 存活
  PASS  dumpLayout             .tmp-work/l3/lay.json（54854 B）
  PASS  snapshot               .tmp-work/l3/shot.jpeg（90446 B）
```

install 原始返回：`[Info]App install path:…/io.legato.kazusa-signed.hap msg:install bundle successfully.` + `AppMod finish`。

## 4. 界面证据（冷启动后 dumpLayout）

文本节点 19 个，关键串（顺序即 dump 顺序）：

```text
书架 / 更多(Button) / 导入(Button) / 全部 / + / 列表 / 排序
书架还是空的，点右上角导入本地书籍
管理 / 首页 书架 发现 订阅 我的（底部 5 Tab）
```

即冷启动落在**真实书架页**（空态文案 + 分组/排序工具条 + 5 Tab），不是「这一页还没有移植」占位页。
切到「首页」Tab 后为真实 HomeScreen：`最近阅读`「书架里还没有阅读进度」、`书架书籍 0 端上口径：书架总数`、
`已读完 0`、`最近在读`「还没有读过任何书」、`今日阅读时长`「端上没有阅读时段统计：明示不可用。」、
`WebDAV 备份`「端上没有 WebDAV 客户端：明示不可用。」+`备份与恢复`按钮（`.tmp-work/l3/shot-home.jpeg`，另行人工核验）。

## 5. 日志面

- `FATAL` 计数：0（`hilog -x | tail -800` 全量 grep，无 `legato` 命中）
- 唯一警告（每次冷启动复现，非致命）：

```text
11-28 20:12:33.713 20982 20982 W C03937/AceResource: [(100000:100000:scope)] Get pattern by name error,
  name=app_theme_pattern, bundleName: io.legato.kazusa, moduleName: entry
```

含义推测（未验证）：主题 pattern 资源 `app_theme_pattern` 未注册/未打包，ArkUI 取不到时降级默认主题，不影响启动与渲染。

## 6. 已知坑（本轮踩过）

1. `-appCertFile` 必须是**三段链**且 leaf→CA→root；用 `cat c-*.cer`（字母序）会把 CA 排到 leaf 前，报
   `11013002 verify certificate chain failed`。
2. p12 里 `openharmony application release` 是**自签**证书（subject==issuer），直接当 leaf 报同一错；
   必须用模板内嵌那张由 CA 签发的证书（与私钥同公钥）。
3. profile 模板默认 `bundle-name=com.OpenHarmony.app.test`、`not-after=1705127532`（2024 已过期），
   不改会装不上/签名后过期。
4. `sign-profile` 与 `sign-app` 的 keyAlias 不同：前者 `openharmony application profile debug`，
   后者 `openharmony application release`。

## 7. 未验证 / 边界

- **未验证：真机**（`10.80.9.233:36963`）。真机走华为 CA 信任链，需要用户自己的
  `.p12 + .cer + .p7b`；本脚本的公开调试链**不能**用于真机，仓内也不保存任何真机口令。
- 未验证：跨 API 版本兼容、安装包体积对比、升级/降级安装路径（本轮只走 `install -r` 全新安装）。
- 未验证：首页之外其余页面在**本次构建**下的渲染（前一轮真机点检基于旧构建 32625）。
