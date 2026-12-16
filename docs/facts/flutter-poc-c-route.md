# Flutter-OH「C 路线」PoC 实测证据（书架屏 FlutterPage）

- 日期：2026-12-16（Asia/Shanghai）｜分支：`poc/flutterpage-shelf`（**实验分支，不得 automerge**）
- 基线：`origin/main` = `cc78cfc`｜工作树：`.agents/worktrees/poc-flutter`
- 上游工具链：AtomGit `CPF-Flutter/flutter_flutter` tag **`3.44.9+ohos-1.0.0`**
  （注意：`oh-3.44.9-release` 是**分支**不是 tag；引擎产物由 flutter 工具从
  `FLUTTER_OHOS_STORAGE_BASE_URL`（默认 `https://flutter-ohos.obs.cn-south-1.myhuaweicloud.com`）自动拉取）
- 结论：**C 路线不通过**。四项判据 (a)(b)(d) FAIL、(c) PASS，读数与根因见下。

## Lead 终裁（2026-12-16）：**C 路线归档（不迁移）**

| 判据 | 结果 | 归档理由 |
|---|---|---|
| (a) 共存能装能跑 | FAIL | ① `libflutter.so` 在**纯 HAR 消费者宿主**的 native wiring 无解：官方 app 靠 `flutter-hvigor-plugin` 注入，本仓只消费 har、不跑该插件；照 `libquickjsbridge.so` 先例补声明后错误一字不变 |
| (b) 书架屏 FlutterPage 化 | FAIL | 被 (a) 阻断 |
| (c) 实测开销 | PASS | ③ **HAP +137 %（71.5 MB → 169.5 MB）**：`libflutter.so` 39.6 MB + `kernel_blob.bin`（debug JIT）43.0 MB —— 与「包太大」这一换 Flutter 的动机**正面冲突** |
| (d) 双 FlutterPage 并存 | 未到达 | 上游 ohos 版多页/多 viewId 边界无公开方案 |

**理由②**：`EntryAbility extends FlutterAbility` 让引擎在 `onCreate` **无条件**初始化，正常书库入口
同样每次冷启即崩；正式迁移必须先做「懒初始化 + 首帧后挂载」改造，成本另计。

**触发重启 C 路线的条件（三者任一）**：
1. `flutter-hvigor-plugin` 的 native wiring 出现**公开方案**（纯 HAR 消费者宿主无需接插件即可加载 `libflutter.so`）；
2. 出现**引擎懒初始化**的官方/公开样例（不在 `onCreate` 无条件建引擎）；
3. 上游 ohos 版解决**多页 / 多 viewId 边界**。

**归档形态**：本证据页单独入库（分支 `docs/flutter-poc-c-route-archive`）。
实验代码（`scripts/poc-flutter/`、`entry/src/main/ets/ui/poc/FlutterShelfPage.ets`、entry 最小接入改动）
留在本地分支 `poc/flutterpage-shelf` @ `bac06df` 归档、**不入库** —— 未通过验证的挂载代码进产品树只会变死码并被误用。

## 0 可搭建性（第一项验证：**PASS**）

工具链从零搭到 `flutter build har --debug` 成功；全过程命令与两个必踩的坑固化在
`scripts/poc-flutter/build-poc-flutter.sh`（本文件不复制命令，单源）。

实测产出（`flutter build har --debug`）：

| har | 大小 |
|---|---|
| `flutter_embedding_debug.har` | 294,574 B |
| `arm64_v8a_debug.har` | 15,009,294 B |
| `flutter_module.har` | 17,655,950 B |

两个环境坑（都不是本项目能改的）：

1. **$HOME 只读**（本沙箱 EROFS）→ `pub upgrade` 直接 `errno 30`。必须把 `HOME`/`PUB_CACHE`
   重定向到可写目录。同理 `ohpm install` 也要换 `HOME`。
2. **`OhosSdk` 在 `OHOS_SDK_HOME` 无效时会 `whichAll('hdc')` 扫到 `/usr/bin/hdc` → `dir='/'` →
   扫 `/lost+found/toolchains` 抛 `FileSystemException` 崩掉**；且 `HmosSdk` 的
   `if/else if` 让 `DEVECO_SDK_HOME` 一旦被设置就**遮蔽** `HOS_SDK_HOME`。
   解法：造一个「数字版本目录 + toolchains」的合法 SDK 根喂 `OHOS_SDK_HOME`，并且**只**设
   `HOS_SDK_HOME=/opt/deveco-sdk/HarmonySDK`。

## 1 四项判据

### (a) 共存能装能跑 —— **FAIL**

| 步骤 | 结果 |
|---|---|
| 构建 | PASS：`BUILD SUCCESSFUL`，HAP 169,488,324 B（含 `libkn.so`/`libquickjsbridge.so`/KMP） |
| 装机 | PASS：`install bundle successfully`（`hdc -t 127.0.0.1:5555 install -r`） |
| 启动 | **FAIL：每次启动（带/不带 `pocFlutter` 参数）都在 `EntryAbility.onCreate` 崩** |

原始 hilog（`12-16 13:44:24`，同一进程 14288）：

```
A000ff/Flutter: FlutterAbility --> this.context.config.fontSizeScale = 1
A000ff/Flutter: FlutterAbilityDelegate --> No preferred FlutterEngine was provided. Creating a new FlutterEngine for this FlutterAbility.
C03f00/ArkCompiler: TypeError: Cannot read property nativeInit of undefined
    at init (entry|@ohos/flutter_ohos|1.0.0-71a5438a6d9|src/main/ets/embedding/engine/FlutterNapi.ts:160:43)
    at ensureInitializationComplete (…/loader/FlutterLoader.ts:298:26)
    at checkLoader (…/engine/FlutterEngineGroup.ts:40:20)
    at setupFlutterEngine (…/ohos/FlutterAbilityAndEntryDelegate.ts:250:19)
    at onAttach (…/ohos/FlutterAbilityAndEntryDelegate.ts:76:18)
    at onCreate (…/ohos/FlutterAbility.ts:85:25)
C01317/AppKit: io.legato.kazusa is about to exit due to RuntimeError
C01317/AppKit: Error message:Cannot read property nativeInit of undefined
```

jscrash（设备）：`/data/log/faultlog/faultlogger/jscrash-io.legato.kazusa-20020065-*`，本次 PoC 当日新增多条。

**根因**：`@ohos/flutter_ohos` 的 `FlutterNapi.ets` 用
`import flutter from 'libflutter.so'`，在**纯 HAR 消费者**宿主里解析为 `undefined`。
官方 app 工程靠 `flutter-hvigor-plugin`（源码 `packages/flutter_tools/hvigor/`，由
`hvigor_utils.dart:installHvigorPlugin()` 写入宿主 `package.json` + `hvigorfile.ts`）做
native 模块/wiring；legado-harmony 只是 har 消费者，不跑该插件，所以缺这一环。
这正是任务书预告的「公开样例缺口」的下半截。

**已试且无效**：照 `libquickjsbridge.so` 先例在 `entry/oh-package.json5` 加
`"libflutter.so": "file:./libs/flutter/types/libflutter"`、并在 `entry/build-profile.json5` 的
`runtimeOnly.packages` 加 `libflutter.so`（`ohpm install --all` 成功、HAP 重打、装机重试）——
错误完全不变。

**路线代价（独立于上面这个 bug）**：`EntryAbility extends FlutterAbility` 会让引擎在
`onCreate` **无条件**初始化，于是正常书库入口也一起崩。就算把 `libflutter.so` 修好，
正式迁移也必须改成懒初始化/首帧后挂载，否则等于给每次冷启动加一段不可控成本。

### (b) 书架屏 FlutterPage 化 —— **FAIL（被 (a) 阻断）**

已落地但**未验证**：

- 宿主页 `entry/src/main/ets/ui/poc/FlutterShelfPage.ets`（`@Entry(storage)` +
  `@LocalStorageLink('viewId')` + `FlutterPage({ viewId })`，官方样例口径）
- 隐藏路由：`EntryAbility.pagePath()` 读启动参数 `pocFlutter`，返回
  `ui/poc/FlutterShelfPage`（已注册进 `main_pages.json`），**不动正式入口** `pages/Index`
- 桥：Dart `MethodChannel('poc/bookshelf')` 调 `queryBooks`；ArkTS 侧
  `queryShelfBooks() → AppModule.init + AppModule.books.getAll()` 回真实书列表（书名/作者/封面/最新章节）
- Dart 侧 Material 3 书架列表（AppBar + 状态条 + Card/ListTile），源码在
  `.tmp-work/flutter-oh/poc_shelf/lib/main.dart`（工具链目录，gitignored）

阻断证据：引擎在 `onCreate` 就死 → 页面从未装载。hilog 无 `PocFlutterShelf`、无
`PoC MethodChannel poc/bookshelf registered`；`uitest dumpLayout` 落到
`com.ohos.sceneboard`（进程已退），`pagePath` 为空。

### (c) 实测开销 —— **PASS**

同树、同命令、唯一变量＝是否接入 flutter har（用 `git stash push -- <4 个接入文件>` 打基线）：

| | HAP |
|---|---|
| 基线（`cc78cfc` + 本机前置物） | 71,507,513 B |
| 接入 flutter | 169,488,324 B |
| **增量** | **+97,980,811 B（+137.0 %）** |

增量构成（HAP 内条目、未压缩大小）：

| 条目 | 大小 |
|---|---|
| `libs/arm64-v8a/libflutter.so` | 39,577,808 B |
| `resources/rawfile/flutter_assets/kernel_blob.bin`（debug JIT） | 43,042,424 B |
| `resources/rawfile/flutter_assets/isolate_snapshot_data` | 11,096,299 B |
| `flutter_assets/fonts/MaterialIcons-Regular.otf` | 1,645,184 B |
| `flutter_assets/packages/cupertino_icons/assets/CupertinoIcons.ttf` | 257,628 B |
| `flutter_assets/NOTICES.Z` | 103,468 B |
| 两个 shader + manifests + vm_snapshot_data | ≈ 53,451 B |
| 合计 | ≈ 95.8 MB |

**冷启 TTFD：不可得**——接入版在 `onCreate` 即崩，永远到不了首帧。可给的替代读数（同一 hdc/hilog 口径）：

- 基线版：`loadContent succeeded` 13:47:08.945 → `AppModule initialized` 13:47:09.623（**678 ms**，ArkTS 自举）
- 接入版：`FlutterAbility` 首行 13:44:24.041 → 进程退出 13:44:24.233（**192 ms** 即崩）
- 引擎自报：`FlutterNapi initTimeMillis=126`（首启）/ `23`（再启）

**口径警告**：`kernel_blob.bin` 是 debug JIT 产物，release 走 AOT 会显著变小；
**本增量不能直接外推 release**，release 增量需另测。

### (d) 双 FlutterPage 并存 —— **未到达（被 (a) 阻断）**

`FlutterShelfPage` 已实现 `pocFlutter=dual` 分支（同屏两个 `FlutterPage({ viewId })`，同一 viewId，
左右各半屏），用于验证「单 engine 单 viewId」边界；但同 (b) 从未装载，**无读数**。

## 2 未解决项（**不要据此直接换**）

1. **libflutter.so 在纯 HAR 消费者宿主里的 native 模块 wiring 未打通**。候选路线：
   (i) 宿主接 `flutter-hvigor-plugin`（根 `hvigorfile.ts` + `package.json` + `include_flutter.ts`，
   `flutterProjectPath` 指向 flutter module）；(ii) 找 DevEco 对 `libflutter.so` 的正确
   `oh-package.json5`/`build-profile.json5` 声明形态；(iii) 提上游 issue 问「har 消费者如何脱离插件加载 libflutter.so」。
2. `EntryAbility extends FlutterAbility` 把引擎绑死在 `onCreate`；正式迁移必须懒初始化 + 首帧后挂载。
3. 本卡**未验证**：MethodChannel 双向通信、双 FlutterPage 边界、release 增量、TTFD、内存。

## 3 复现

```bash
# 1) 工具链（从零到 har，env 细节与两个坑都在脚本里）
bash scripts/poc-flutter/build-poc-flutter.sh
# 2) 接入后装依赖 + 打 HAP
export HOME=<可写目录> DEVECO_SDK_HOME=/opt/deveco-sdk
/opt/deveco-sdk/cmdline-tools/ohpm/bin/ohpm install --all
bash scripts/build.sh debug
# 3) 装机 + 隐藏路由（实验入口）
hdc -t 127.0.0.1:5555 install -r entry/build/default/outputs/default/entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b io.legato.kazusa --ps pocFlutter single
# dual 形态：--ps pocFlutter dual
```

**分支可用性声明**：`entry/oh-package.json5` / 根 `oh-package.json5` 指向
`entry/libs/flutter/**`（`.gitignore` 忽略，不入库）。克隆本分支后必须先跑上面第 1 步生成 har，
否则 `ohpm install` 会失败。**实验分支，禁 automerge、禁直接合并。**

[![](https://img.shields.io/badge/powered_by-dsh-4D6BFE?style=flat-square&logo=deepseek&logoColor=white)](https://github.com/deepseek-ai/deepseek-harness)

