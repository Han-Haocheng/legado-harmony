# Flutter-OH「C 路线」PoC 实测证据（书架屏 FlutterPage）

- 日期：2026-12-16（Asia/Shanghai）｜本地实验分支：`poc/flutterpage-shelf`（**不入库**，仅本页归档）
- 基线：`origin/main` = `cc78cfc`｜归档 PR：https://github.com/Han-Haocheng/legado-harmony/pull/508
- 上游工具链：AtomGit `CPF-Flutter/flutter_flutter` tag **`3.44.9+ohos-1.0.0`**
  （`oh-3.44.9-release` 是**分支**不是 tag；引擎产物由 flutter 工具从 `FLUTTER_OHOS_STORAGE_BASE_URL` 自动拉取）
- 结论：**阶段一（纯 HAR 消费）= FAIL → 阶段二（flutter-hvigor-plugin + release 体积）= (a) PASS、(b) 部分、(c) PASS、(d) FAIL**
  是否切换 Flutter 的最终裁决由 Lead/用户依本页读数定。

## 0 用户两次纠偏（原话留痕）

1. 「**未试 flutter-hvigor-plugin 就归档过早**」→ 阶段二接入插件后 (a) 由 FAIL 转 **PASS**（`FlutterNapi init code=0`），纠偏成立，阶段一归档结论作废。
2. 「**169.5 是 debug JIT 数字，对等比较应打 release**」→ release 对 release 的真实增量是 **+41,183,418 B（+73.1 %）**，不是 +137 %；同时发现 release HAP 携带**双 ABI 引擎**（见 §3.4），纠偏成立。

## 1 可搭建性（PASS）

从零到 `flutter build har` 全命令固化为 `scripts/poc-flutter/build-poc-flutter.sh`。两个必踩的环境坑：

1. **$HOME 只读（EROFS）** → `pub upgrade` 报 `errno 30`；必须把 `HOME`/`PUB_CACHE` 重定向到可写目录，`ohpm install` 同理。
2. **`OhosSdk` 定位崩**：`OHOS_SDK_HOME` 无效时 `whichAll('hdc')` 扫到 `/usr/bin/hdc` → `dir='/'` →
   扫 `/lost+found/toolchains` 抛 `FileSystemException`；且 `HmosSdk` 的 `if/else if` 让
   `DEVECO_SDK_HOME` **遮蔽** `HOS_SDK_HOME`。解法：造「数字版本目录 + toolchains」的合法 SDK 根喂
   `OHOS_SDK_HOME`，且**只**设 `HOS_SDK_HOME=/opt/deveco-sdk/HarmonySDK`。

## 2 阶段一：纯 HAR 消费（FAIL）

只把三个 har 用 `file:` 依赖 + `overrides` 挂进 entry（未接插件）。构建、装机都 PASS，但**每次冷启都在
`EntryAbility.onCreate` 崩**：

```
C03f00/ArkCompiler: TypeError: Cannot read property nativeInit of undefined
    at init (entry|@ohos/flutter_ohos|1.0.0-71a5438a6d9|src/main/ets/embedding/engine/FlutterNapi.ts:160:43)
    at setupFlutterEngine (…/ohos/FlutterAbilityAndEntryDelegate.ts:250:19)
    at onAttach (…:76:18) → at onCreate (…/FlutterAbility.ts:85:25)
C01317/AppKit: io.legato.kazusa is about to exit due to RuntimeError
```

根因：embedding har 内 `import flutter from 'libflutter.so'` 在纯 HAR 消费者宿主里解析为 `undefined`
（native har 包名 `flutter_native_arm64_v8a` 已核对正确；照 `libquickjsbridge.so` 先例补
`libflutter.so` 依赖 + `runtimeOnly.packages` 后错误一字不变）。

## 3 阶段二：flutter-hvigor-plugin 接入（官方正道）

### 3.1 接入 diff（宿主侧 3 新增 + 3 修改）

| 文件 | 动作 | 内容 |
|---|---|---|
| `package.json`（仓根，新增） | 新增 | `dependencies.flutter-hvigor-plugin = file:./.tmp-work/flutter-oh/flutter_flutter/packages/flutter_tools/hvigor` |
| `include_flutter.ts`（仓根，新增） | 新增 | `getFlutterProjectPath()` → flutter module 工程根（`POC_FLUTTER_MODULE_PATH` 可覆盖） |
| `hvigorfile.ts`（仓根） | 修改 | `plugins: [flutterHvigorPlugin(getFlutterProjectPath(), 1)]`（1 = flutter module） |
| `entry/oh-package.json5` | 修改 | flutter 三依赖回落到插件注入形态（版本 `""`），删手写 `libflutter.so` 依赖 |
| `oh-package.json5`（仓根） | 修改 | 删手写 `overrides`（改由插件 `appContext.setOverrides` 写） |
| `entry/build-profile.json5` | 修改 | `runtimeOnly.packages` 回退为 `["libquickjsbridge.so"]` |

**实操坑**：插件 `package.json` 的 devDependency `@ohos/hvigor@5.2.2` 在 npmjs **404**
（`installHvigorPlugin()` 的 `npm install` 因此装不上），改用
`node_modules/flutter-hvigor-plugin` → 插件源码目录**软链**替代（`node_modules` 已在 .gitignore）。

### 3.2 (a) 共存能装能跑 → **PASS**

接入插件后同一条启动路径：`FlutterNapi --> init code=0, FlutterNapi.hasInit true`、
`nativeShellHolderId=140399387476000`、`init: bundlePath=flutter_assets entrypointFunctionName=main`；
**零崩溃**，正常入口 `pages/Index` 存活（`AppModule initialized`）。含 `libkn.so` / QuickJS / KMP 的工程
与 flutter 引擎同 HAP 共存、可构建、可装、可启。

### 3.3 (b) 书架屏 FlutterPage 化 → **部分**

已达成：隐藏路由 `aa start … --ps pocFlutter single` 命中
`pagePath = ui/poc/FlutterShelfPage`；`PoC MethodChannel poc/bookshelf registered`；
`PocFlutterShelf: AppModule ready for PoC`；XComponent `oh_flutter_1` 全屏挂载；**零崩溃**。

未达成：**Flutter 首帧不出**——截图整屏纯白、无 AppBar/书架列表；Dart 侧 `queryBooks` **从未被调用**
（hilog 无 `PoC queryBooks returned`），说明 widget 树首次 build 未发生。相关异常线索：
`FlutterLoader --> copyResource error: Error: Invalid relative path`、
`can not find buildinfo.json5 file.`、`FlutterViewTag --> tryGetUIContext failed: {"code":1300002}`。
Dart VM 已起来（`The Dart VM service is listening on http://127.0.0.1:41859/…`）**但通道调用未发生**。

### 3.4 (c) 实测开销 → **PASS**（debug / release 双口径，基线在独立干净工作树重测）

基线在 `.agents/worktrees/p2-baseline`（`origin/main` 全新工作树 + 单独 `ohpm install`）重测，
已核对 `libflutter|flutter_assets` 条目数 = **0**（首版基线受本树 `oh_modules` 残留污染，已作废）。

| 口径 | 基线（干净） | 接入 flutter | 增量 |
|---|---|---|---|
| **debug** | 71,507,513 B | 158,588,127 B | **+87,080,614 B（+121.8 %）** |
| **release** | 56,340,892 B | 97,524,310 B | **+41,183,418 B（+73.1 %）** |

release 增量分解（逐条目实测，release HAP）：

| 条目 | 增量 |
|---|---|
| `libs/arm64-v8a/libflutter.so` | +17,048,680 B |
| `libs/x86_64/libflutter.so` | +19,397,608 B |
| `libs/arm64-v8a/libapp.so`（AOT，已确认无 `kernel_blob.bin`） | +3,638,160 B |
| `flutter_assets`（字体子集 / NOTICES / shader / manifest） | ≈ +0.4 MB |
| 其余（ArkTS abc 等） | ≈ +0.7 MB |

**重要发现：release HAP 同时携带 arm64 与 x86_64 两套 `libflutter.so`**（插件 `DEFAULT_PLATFORMS` =
`[ohos-arm64, ohos-x64]`，未传 `-p TARGET_PLATFORM`）。**仅保留 ohos-arm64 可省 ≈19.4 MB，
release 增量约降为 +21.8 MB（+38.7 %）**（*推算，未实测*）。真机为 arm64，x86_64 仅为模拟器所需。

冷启 TTFD：接入版首帧未出，**仍不可得**。

### 3.5 (d) 双 FlutterPage 并存 → **FAIL**

`pocFlutter=dual` 同屏两个 `FlutterPage({ viewId })`（同一 viewId）。`uitest dumpLayout` 实测：
**两个 XComponent 同 id `oh_flutter_1`**，bounds 分别 `[0,137][640,2832]` / `[640,137][1280,2832]`
（左右各半屏）。即「单 engine 单 viewId」边界成立：**同一 viewId 挂两次会撞同名 XComponent id 且均不渲染**
（ArkUI 亦告警 `component id … is duplicate`）。多实例需要多 viewId / 多 engine，属未验证面。

## 4 未解决项

1. **(b) 首帧不出**根因未定；候选：`copyResource` 失败致 assets 未落到 `files/flutter_assets`；
   引擎资源路径 / `res_timestamp` 口径；XComponent onLoad 后 surface 未绑定到引擎。
2. **双 FlutterPage** 需多 viewId/engine 方案，本轮未试。
3. **release 单 ABI 对照**未实测（推算 +38.7 %）。
4. 仍未验证：MethodChannel 双向（ArkTS→Dart 未试）、冷启 TTFD、内存。
5. `flutter-hvigor-plugin` 的 npm 装法（`@ohos/hvigor` 404）需官方口径。

## 5 复现

```bash
bash scripts/poc-flutter/build-poc-flutter.sh          # 工具链 → har
ln -sfn .tmp-work/flutter-oh/flutter_flutter/packages/flutter_tools/hvigor node_modules/flutter-hvigor-plugin
export PATH=/opt/deveco-sdk/cmdline-tools/tool/node/bin:$PATH   # release 必须用自带 node（系统 node 26 报 options.recursive）
export HOME=<可写目录> DEVECO_SDK_HOME=/opt/deveco-sdk
bash scripts/build.sh debug      # 或 release
hdc -t 127.0.0.1:5555 install -r entry/build/default/outputs/default/entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b io.legato.kazusa --ps pocFlutter single   # 或 dual
```

## 6 修订记录

- 2026-12-16 r1：首版结论「C 路线归档（不迁移）」（纯 HAR 消费 FAIL）。
- 2026-12-16 r2：**改判**为「阶段一 FAIL → 阶段二」。(a) 转 PASS；release 对等体积重测；
  用户两次纠偏原话入档；r1 的归档结论作废。本页只归档证据，实验代码留在
  `poc/flutterpage-shelf` 本地分支、不入产品树。

[![](https://img.shields.io/badge/powered_by_dsh-4D6BFE?style=flat-square&logo=deepseek&logoColor=white)](https://github.com/deepseek-ai/deepseek-harness)
