# Flutter-OH「C 路线」PoC 实测证据（书架屏 FlutterPage）

- 日期：2026-12-16（Asia/Shanghai）｜本地实验分支：`poc/flutterpage-shelf`（**不入库**，仅本页归档）
- 基线：`origin/main` = `cc78cfc`｜归档 PR：https://github.com/Han-Haocheng/legado-harmony/pull/508
- 上游工具链：AtomGit `CPF-Flutter/flutter_flutter` tag **`3.44.9+ohos-1.0.0`**
  （`oh-3.44.9-release` 是**分支**不是 tag；引擎产物由 flutter 工具从 `FLUTTER_OHOS_STORAGE_BASE_URL` 自动拉取）
- 最终结论：**(a) PASS、(b) PASS、(c) PASS、(d) FAIL** —— C 路线的四项能力里前三项已在真机/模拟器上走通；
  唯一未通的是「同 viewId 双 FlutterPage」，且其边界已被精确定位。是否迁移由 Lead/用户定。

## 0 三轮纠偏（用户/Lead 原话留痕，均已验证成立）

1. 「**未试 flutter-hvigor-plugin 就归档过早**」→ 接入插件后 (a) 由 FAIL 转 **PASS**。
2. 「**169.5 是 debug JIT 数字，对等比较应打 release**」→ release 对 release 实测 +41,183,418 B（+73.1 %）。
3. 「**首帧问题是嵌入层资源/上下文问题，不是死墙**」→ 三条线索全部定因，首帧修复成功。

## 1 可搭建性（PASS）

全命令固化为 `scripts/poc-flutter/build-poc-flutter.sh`。两个必踩的环境坑：

1. **$HOME 只读（EROFS）** → `pub upgrade` 报 `errno 30`；把 `HOME`/`PUB_CACHE` 重定向到可写目录，`ohpm install` 同理。
2. **`OhosSdk` 定位崩**：`OHOS_SDK_HOME` 无效时 `whichAll('hdc')` 扫到 `/usr/bin/hdc` → `dir='/'` →
   扫 `/lost+found/toolchains` 抛 `FileSystemException`；且 `HmosSdk` 的 `if/else if` 让 `DEVECO_SDK_HOME` **遮蔽** `HOS_SDK_HOME`。
   解法：造「数字版本目录 + toolchains」的合法 SDK 根喂 `OHOS_SDK_HOME`，且**只**设 `HOS_SDK_HOME`。
3. release 构建另需 DevEco 自带 node（系统 node 26 在 `:entry:BuildNativeWithNinja` 报
   `The property 'options.recursive' is no longer supported`）：`/opt/deveco-sdk/cmdline-tools/tool/node/bin`（v24.14.1）。

## 2 阶段一：纯 HAR 消费（FAIL）

三个 har 用 `file:` 依赖 + `overrides` 挂进 entry（未接插件）。构建、装机 PASS，但**每次冷启都在
`EntryAbility.onCreate` 崩**：

```
C03f00/ArkCompiler: TypeError: Cannot read property nativeInit of undefined
    at init (entry|@ohos/flutter_ohos|1.0.0-71a5438a6d9|src/main/ets/embedding/engine/FlutterNapi.ts:160:43)
    at setupFlutterEngine (…/ohos/FlutterAbilityAndEntryDelegate.ts:250:19)
    at onAttach (…:76:18) → at onCreate (…/FlutterAbility.ts:85:25)
C01317/AppKit: io.legato.kazusa is about to exit due to RuntimeError
```

根因：embedding har 内 `import flutter from 'libflutter.so'` 在纯 HAR 消费者宿主里解析为 `undefined`
（native har 包名 `flutter_native_arm64_v8a` 已核对；照 `libquickjsbridge.so` 先例补 `libflutter.so` 依赖 +
`runtimeOnly.packages` 后错误一字不变）。

## 3 阶段二：flutter-hvigor-plugin 接入（官方正道）

### 3.1 接入 diff（宿主侧 3 新增 + 3 修改）

| 文件 | 动作 | 内容 |
|---|---|---|
| `package.json`（仓根，新增） | 新增 | `flutter-hvigor-plugin: file:./.tmp-work/flutter-oh/flutter_flutter/packages/flutter_tools/hvigor` |
| `include_flutter.ts`（仓根，新增） | 新增 | `getFlutterProjectPath()` → flutter module 工程根（`POC_FLUTTER_MODULE_PATH` 可覆盖） |
| `hvigorfile.ts`（仓根） | 修改 | `plugins: [flutterHvigorPlugin(getFlutterProjectPath(), 1)]`（1 = module） |
| `entry/oh-package.json5` | 修改 | flutter 三依赖回落插件注入形态（`""`），删手写 `libflutter.so` 依赖 |
| `oh-package.json5`（仓根） | 修改 | 删手写 `overrides`（改由插件 `appContext.setOverrides` 写） |
| `entry/build-profile.json5` | 修改 | `runtimeOnly.packages` 回退 `["libquickjsbridge.so"]` |

实操坑：插件 devDependency `@ohos/hvigor@5.2.2` 在 npmjs **404**（`installHvigorPlugin()` 的 `npm install` 装不上）→
用 `node_modules/flutter-hvigor-plugin` → 插件源码目录**软链**替代。

### 3.2 (a) 共存能装能跑 → **PASS**

`FlutterNapi --> init code=0, FlutterNapi.hasInit true`、`nativeShellHolderId=…`、
`init: bundlePath=flutter_assets entrypointFunctionName=main`；**零崩溃**，正常入口 `pages/Index` 存活。
含 `libkn.so` / QuickJS / KMP 的工程与 flutter 引擎同 HAP 共存、可构建、可装、可启。

### 3.3 (b) 书架屏 FlutterPage 化 → **PASS**（阶段三修复首帧后）

隐藏路由 `aa start … --ps pocFlutter single` → `pagePath=ui/poc/FlutterShelfPage`；
`PoC MethodChannel poc/bookshelf registered`；XComponent `oh_flutter_1` 全屏挂载；
**首帧截图**为完整 Material 3 书架页（AppBar「书架 · FlutterPage PoC」+ 状态条
「MethodChannel 返回 0 本书」+ 空态文案；ArkTS 侧状态行 `PoC viewId=oh_flutter_1 mode=single boot=ready`）。
通道闭环：`called handlePlatformMessage Channel: poc/bookshelf. Response ID: 8` →
`Received message from Dart over channel 'poc/bookshelf'` → `PoC queryBooks returned 0 books`。
（**0 本**是干净安装后书架库为空的真实结果，属数据状态；非空列表渲染未测。）

### 3.4 (c) 实测开销 → **PASS**（debug / release 双口径，基线在独立干净工作树重测）

基线在 `.agents/worktrees/p2-baseline`（`origin/main` 全新工作树 + 单独 `ohpm install`）重测，
已核对 `libflutter|flutter_assets` 条目数 = **0**（首版基线受本树 `oh_modules` 残留污染，已作废）。

| 口径 | 基线（干净） | 接入 flutter | 增量 |
|---|---|---|---|
| **debug** | 71,507,513 B | **214,384,798 B** | **+142,877,285 B（+199.8 %）** |
| **release** | 56,340,892 B | 97,524,310 B | **+41,183,418 B（+73.1 %）** |

debug 数字曾在阶段二报 158,588,127 B，**该 HAP 缺 Dart 内核（无效读数）**，阶段三补齐资源后更正为
214,384,798 B。release 走 AOT `libapp.so`（已核对：无 `kernel_blob.bin`），不受此影响；**该 release HAP 未在设备验证**。

release 增量分解（逐条目实测）：

| 条目 | 增量 |
|---|---|
| `libs/arm64-v8a/libflutter.so` | +17,048,680 B |
| `libs/x86_64/libflutter.so` | +19,397,608 B |
| `libs/arm64-v8a/libapp.so`（AOT） | +3,638,160 B |
| `flutter_assets`（字体子集 / NOTICES / shader / manifest） | ≈ +0.4 MB |
| 其余（ArkTS abc 等） | ≈ +0.7 MB |

**重要发现：release HAP 同时携带 arm64 与 x86_64 两套 `libflutter.so`**（插件 `DEFAULT_PLATFORMS` =
`[ohos-arm64, ohos-x64]`）。**仅保留 ohos-arm64 可省 ≈19.4 MB，release 增量约降为 +21.8 MB（+38.7 %）**
（*推算，未实测*）。真机为 arm64，x86_64 仅模拟器所需。

冷启 TTFD：首帧已出但未做计时采集，**仍未取得**。

### 3.5 (d) 双 FlutterPage 并存 → **FAIL**

`pocFlutter=dual` 同屏两个 `FlutterPage({ viewId })`（同一 viewId）。`uitest dumpLayout` 与截图实测：
两个 XComponent **同 id `oh_flutter_1`**，bounds `[0,137][640,2832]` / `[640,137][1280,2832]`；
**右半屏正常渲染书架页，左半屏纯黑**（第二个实例只拿到 surface，单引擎不渲染它）。零崩溃。
→ 「单 engine 单 viewId」边界成立：同 viewId 挂两次 = 一渲染一黑屏，**多实例需多 viewId / 多 engine**。

## 4 阶段三：首帧根因攻坚（Lead 点名的三条线索全部定因）

### 线索 1：`copyResource error: Invalid relative path` → **根因，已修复**

`FlutterLoader.startInitialization()` 只在 `isDebugMode` 时调 `copyResource()`，它用
`resourceManager.getRawFileContentSync('flutter_assets/kernel_blob.bin')` 从 **HAP rawfile** 读，
写入 `<filesDir>/flutter_assets/`，engine 参数 `--snapshot-asset-path` 指的就是后者。

**实测：阶段二 HAP 内 `flutter_assets` 只有 8 个小条目**（AssetManifest/FontManifest/fonts/shaders/NOTICES 等），
`kernel_blob.bin` / `vm_snapshot_data` / `isolate_snapshot_data` / `buildinfo.json5` **全部不在包里**
（`unzip -l … | grep -c kernel_blob` = **0**）。故 rawfile 读取必然失败 → 目标目录建不起来 →
**Dart 无内核 → 首帧永不出、`queryBooks` 永不调用**。

该资产本应由 flutter-hvigor-plugin 的 `registerFlutterTask` 从 flutter 工程拷进 module 资源；宿主侧仅
`flutterHvigorPlugin(…)` 不足以触发，官方样例的 `.ohos/hvigorconfig.ts` 还要
`injectNativeModules(__dirname, getFlutterProjectPath(), 1)`。

**已试两条（均未走通，逐条留痕）**：
1. 干净安装（`hdc uninstall` 清数据后重装）→ 仍报同一错 → 「旧 `res_timestamp` 触发 `fs.rmdirSync` 失败」假设**证伪**（空数据目录同样复现）。
2. 仓根补 `hvigorconfig.ts`（照官方样例写 `injectNativeModules(__dirname, getFlutterProjectPath(), 1)`）→
   hvigor 报 `AdaptorError 00303038 Configuration Error`，**构建失败**（`flutter_module` 未登记进仓根
   `build-profile.json5` 的 modules，`includeNode` 被拒）。

**收敛修法（本地 PoC hack，不进仓）**：把预构建 debug `flutter_module.har` 内
`package/src/main/resources/rawfile/flutter_assets/{kernel_blob.bin, vm_snapshot_data, isolate_snapshot_data}`
补进 `<module>/.ohos/flutter_module/src/main/resources/rawfile/flutter_assets/` 后重打 HAP。
验证：HAP 内 `kernel_blob` = 1、`flutter_assets` 条目 8 → 11；`start copyResource` → **`copyResource end`**（不再报错）。

### 线索 2：`can not find buildinfo.json5` → **同源，非首帧主因**

`getBuildInfo()` 从 rawfile 根读 `buildinfo.json5`（`FlutterLoader.ets:131`），缺失只进 catch 并返回空 map；
它只影响 **Impeller / HCPP 开关**（`isEnableImpeller` 缺省 true，但 `deviceInfo.productModel == "emulator"` 时仍走 Skia）。
`flutter build har` 产物内**也确实没有** `buildinfo.json5`（`find` 全树 0 命中），HAP 内 0 条目 —— 与线索 1 同一 rawfile 根缺失，非独立故障。

### 线索 3：`FlutterViewTag tryGetUIContext failed {code:1300002}` → **非阻塞，已被首帧推翻**

`FlutterView.tryGetUIContext()`（`FlutterView.ets:1179`）在 `mainWindow == null` 时直接返回 undefined，
否则 `mainWindow.getUIContext()`；它只被 `getEffectiveDensity()` 用来算窗口密度（`FlutterView.ets:338`），
**失败即回退系统密度**（源码注释明写 fallback）。故该告警不是首帧阻塞项；首帧修复后同一路径不再致命。

## 8 C 路线终判（2026-12-16）

C 路线终判：技术可行（共存/单屏/首帧/桥接四关全通）但工程代价大——三障碍：① 资产落位机制是本地 hack（官方 registerFlutterTask 在既有 ArkTS 宿主 + build-profile 结构下 AdaptorError 00303038，debug HAP 缺 kernel_blob 致首帧不出）；② 体积实锤：debug +199.8%（71.5MB→214.4MB）、release +73.1%（+41.2MB，双 ABI 引擎；单 ABI 推算 +38.7% 未实测）；③ 多实例边界未解（单 engine 不渲染第二 viewId，双 XComponent 同 id 冲突实测）——渐进混合（ArkTS 屏与 Flutter 屏混排）受限，实质接近全量切。**维持 A 现状（ArkTS + HDS）**；触发重启条件：① registerFlutterTask 在既有宿主的官方口径出现 ② 多 viewId/多 engine 官方方案出现 ③ 体积单 ABI 实测可接受。

## 5 未解决项

1. **(d) 多实例**：需多 viewId / 多 engine 方案，本轮只证否了「同 viewId 两次」。
2. **资产落位机制**：正确做法是让宿主触发 `registerFlutterTask`（`hvigorconfig.ts` + 仓根
   `build-profile.json5` 登记 `flutter_module` module，或上游给出「HAR 消费者」口径）；当前 is PoC hack。
3. 仍未验证：冷启 TTFD、内存、MethodChannel 反向（ArkTS→Dart）、非空书列表渲染、release HAP 设备验证。
4. `flutter-hvigor-plugin` 的 npm 正装口径（`@ohos/hvigor` 404）需上游确认。

## 6 复现

```bash
bash scripts/poc-flutter/build-poc-flutter.sh          # 工具链 → har
ln -sfn .tmp-work/flutter-oh/flutter_flutter/packages/flutter_tools/hvigor node_modules/flutter-hvigor-plugin
export PATH=/opt/deveco-sdk/cmdline-tools/tool/node/bin:$PATH   # release 必须用自带 node
export HOME=<可写目录> DEVECO_SDK_HOME=/opt/deveco-sdk
# 阶段三补丁（本地，不进仓）：把 debug flutter_module.har 内的 kernel_blob/vm/isolate 补进
# .tmp-work/flutter-oh/poc_shelf/.ohos/flutter_module/src/main/resources/rawfile/flutter_assets/
bash scripts/build.sh debug
hdc -t 127.0.0.1:5555 install -r entry/build/default/outputs/default/entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b io.legato.kazusa --ps pocFlutter single   # 或 dual
```

## 7 修订记录

- 2026-12-16 r1：结论「C 路线归档（不迁移）」（纯 HAR 消费 FAIL）。
- 2026-12-16 r2：改判「阶段一 FAIL → 阶段二」；(a) 转 PASS；release 对等体积重测；r1 归档结论作废。
- 2026-12-16 r3：**阶段三首帧攻坚成功**。(b) 由「部分」转 **PASS**（首帧 + 通道闭环实测）；
  debug 体积更正为 +199.8 %（r2 的 158.6 MB HAP 缺 Dart 内核，无效）；(d) 精确定位为同 viewId 撞 id。
  实验代码仍在 `poc/flutterpage-shelf` 本地分支，不入产品树。

[![](https://img.shields.io/badge/powered_by_dsh-4D6BFE?style=flat-square&logo=deepseek&logoColor=white)](https://github.com/deepseek-ai/deepseek-harness)
