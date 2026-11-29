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
## 8. 附：2026-11-29 L3 复跑记录（设备不可用 → `SKIPPED-ENV`）

- 树 sha：`harmony/feat-m1 @ 3b8d955a8`（分支 `harmony/feat-m1`，即将并入 `harmony/ohos7`）
- 命令：`bash harmony/scripts/test-tier.sh l3` → `rc=2`，输出原文：

```text
[L3] 设备点检：模拟器 127.0.0.1:5555（3–5 分钟）
[L3] 失败：连不上 127.0.0.1:5555（hdc list targets: [Empty]）
[l3] FAIL rc=2
```

判定：**`SKIPPED-ENV`，不计通过、不算失败**。L1（52/52）+ L2（`arktsErrors=0`）已绿，L3 因无设备未能执行。

当晚尝试自行拉起模拟器，四条路径都不成立（证据 `harmony/.tmp-work/reports/emulator.log`）：

| 尝试 | 结果 |
|---|---|
| `Emulator -avd Small_Phone -no-window` | `Unknown options: avd, no-window, no-audio, gpu` —— 这不是 Android 的 `emulator`，不吃 AVD 参数 |
| `Emulator -start Small_Phone` | `"Small_Phone" is not found. Please create the device(folder)` —— 实例名不是 AVD 名 |
| `Emulator -start Pura90Pro` / `-instancePath …` | 同上，提示建目录 `…/DevEcoStudio26.0/Pura90Pro` |
| `Emulator -start "Pura 90 Pro" -noWindow` | 报 `KVM is supported and accessible` 后崩：`GLib: g_hash_table_remove_all: assertion 'hash_table != NULL' failed` ×3，3 分钟无 hdc target；已 `pkill` |

**Emulator CLI 契约（实测）**：

- 实例名带空格：`Emulator -list` 输出 `Pura 90 Pro`（不是目录名、不是 `-list -details` 里的 `deviceModel`）。
- `-start` 只认实例名；`-noWindow` 是本代 CLI 的 headless 参数（旧写法 `-no-window` 无效）。
- 本机 `~/.config/Huawei/DevEcoStudio26.0/emulator/data2/` 只有 `material`，**实例数据不在这个路径下**；`~/.android/avd/Small_Phone.avd` 是 Android 镜像（`target=android-37.1`），与 HarmonyOS 模拟器无关。

结论：**L3 需要用户在 DevEco Studio GUI 里手动启动模拟器**（昨天 2026-11-28 的 §3 数字就是在 GUI 起来的实例上测的）。CLI 冷启动在这台机器上不可用，不要把它写进脚本当默认路径。
（2026-11-29 晚已验证这条路可行：用户在 GUI 启动 `Pura 90 Pro` 后设备在线并完成点检，见 §9；注：本会话沙箱内 `/dev/kvm` 仍不可见，`ls /dev/kvm` → ENOENT。）

启动后复跑：`bash harmony/scripts/test-tier.sh l3`；脚本会复用 `scripts/l3-install.sh` 的签名链与 11 步点检。
**更正（2026-11-29 晚静态核对）**：`test-tier.sh` L165–175 只有在 `scripts/device-check.sh`（或 `.mjs`）存在时才跑真点检；
该文件当前不存在，所以 `bash scripts/test-tier.sh l3` 实际只做「连接 + `bm get -u`」，输出 `[l3] OK` **不等于点检**（见 §9.5）。

## 9. 附：2026-11-29 晚 L3 真机点检（模拟器在线，三档结论）

- 代码快照：`harmony/feat-m1 @ b0f07de4e`；`harmony/ohos7` 已自 `f4b00a7f0` 基线对本分支做**单次** `--no-ff` 合并，两 ref 树相同；其后只余 `docs/facts/*.md` 文档改动（不参与同名配对），合并提交 sha 见 `git log --first-parent harmony/ohos7 -1`。
- 设备：`Pura 90 Pro` 模拟器，由用户在本机 **DevEco Studio GUI** 启动后在线（`hdc list targets` 不再 `[Empty]`）。
- 本会话沙箱内 `/dev/kvm` **仍不可见**（`ls /dev/kvm` → `没有那个文件或目录`）；即「L3 能跑」来自 GUI 侧启动，
  与沙箱是否看得见 KVM 无关，勿把 §8 的 KVM 推断当成本轮结论。
- 交付：`device-smoke` 子代理；证据目录 `harmony/.tmp-work/device-smoke/`（本节引用均为其中相对路径）。
- 状态：**实测**（安装/启动、首屏 dump、EPUB 取值链二次导入）；**阅读链路未验证**。

### 9.1 安装/启动：`hdc install -r` 退出码 0 却是假成功（新坑）

- 首次安装 `hdc install -r` **rc=0**，但 `logs/install.log` 原文：
  `msg:error: failed to install bundle. code:9568332 error: install sign info inconsistent` ——
  设备上已有 13:34 用另一套证书装的同一个 bundle，签名信息不一致，**退出码却报成功**。
- 处置：`hdc uninstall io.legato.kazusa` 后重装 → `logs/install2.log`：`msg:install bundle successfully`。
- 复核（`logs/bm-after2.json`，`bm dump` 输出）：`versionCode 32625`、`versionName 3.26.25`、
  `installTime 1795948393019`（= 2026-11-29 18:33:13）。`aa start` 后进程 pid `21111`（`logs/hilog2.txt` L428 起）。
- 取证边界：`aa start` 的原始 stdout 未单独落盘（`device-check.sh` 第 90 行以 `grep -q "start ability successfully"` 断言）；
  交付口述的「冷启 26967」在本目录任何文件里都搜不到，**不要引用**。

### 9.2 首屏渲染：通过

- `uitest dumpLayout` → `layout-home2.json`（58 433 B），文本节点含 `书架/导入/更多/全部/+/列表/排序`，
  底栏含 `首页/书架/发现/订阅/我的`（上述关键词逐个命中）。
- 截图 `screen-home2.jpeg`：1256×2760（`file` 读数）。

### 9.3 EPUB 取值链：**二次导入**通过；首次导入回退文件名

- 样本 `.tmp-work/import/book.epub`，其 OPF 为 `dc:title=橘子小姐，从恋爱养成游戏开始`、`dc:creator=' 往月_'`（含前导空格）。
- 首次导入（`logs/hilog-import3.txt` L1400）：`补解析目录为空(0 章): book book.epub` → 书名落成**文件名**。
- 同一文件二次导入（同文件 L2163）：`补解析目录为空(0 章): 橘子小姐，从恋爱养成游戏开始 book.epub` → 书名取到 OPF 的 `dc:title`。
- 拉库复核 `db/legado.db` 的 `books` 行：`name=橘子小姐，从恋爱养成游戏开始`、`author=往月_`（前导空格已 trim）、
  `origin_name=book.epub`、`cover_url=/data/storage/el2/base/haps/entry/cache/covers/2775bcfb.jpg`（非空 ⇒ 封面已落盘）、
  `intro` 起首「穿越者苏柚子，私立惠群园学院二年级生。」。
- 取证边界：`books` 表**没有 `has_cover` 列**（封面列名是 `cover_url`/`cover_path`），封面有无以 `cover_url` 非空为准。

### 9.4 未通过 / 未验证

- `chapters` 表 **0 行**（`select count(*) from chapters` → `0`）：目录补解析为空，**阅读链路（翻页/正文渲染）未验证**。
- 未验证：真实书源网络、跨 API 版本兼容、首页之外其余页面在本次构建下的渲染。

### 9.5 `test-tier.sh l3` 的 `OK` ≠ 点检

- 代码位：`scripts/test-tier.sh` L165–175 —— 只有 `scripts/device-check.sh`（或 `.mjs`）存在时才跑真点检；
  当前 `scripts/device-check.sh` **不存在**，于是走 L173 兜底：打印「未配置 device-check.sh/.mjs：只做连接与 target 校验
  （完整点检脚本仍是缺口）」，再跑一条 `bm get -u` 就 `return`，最终由 L192 打印 `[l3] OK`。
- 所以 `[l3] OK` 只等于「连得上」。本轮点检结论全部来自 `device-smoke` 的 dump / 截图 / hilog / 拉库证据；
  该代理写的 `device-check.sh`（6 241 B）在 `harmony/.tmp-work/device-smoke/` 里，**尚未**装到 `scripts/` ——
  要让 `test-tier.sh l3` 自己出真结论，需把它放进 `scripts/`（本轮未动，避免改门禁形态）。

### 9.6 安装包指纹

- `io.legato.kazusa-signed.hap`：**62 719 749 B**，sha256 `4b58e9ea9c70c6642b8a02f55aefe1418c0687c738af84023f3c454db4f317f2`。
- 解包 `hapchk/ets/modules.abc`：**12 005 284 B**、mtime **2026-11-29 13:34**，含 `authorOf`/`readMetadata`/`epubUpBookInfo`（各 2 处命中）
  ⇒ 装的确为 13:34 那批产物（对应 `599bf50e9`）。
- 取证边界：`entry-default-unsigned.hap` 现已不在树上，无法用其 mtime（交付口述的 13:34:44）取证；以 `modules.abc` 的 mtime 与符号为准。

