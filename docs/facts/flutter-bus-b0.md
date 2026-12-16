# Flutter 桥接总线 B0（issue #511）实测证据

- 日期：2026-12-16（Asia/Shanghai）｜分支 `feat/issue-511-flutter-bus-b0`｜基线 `origin/main` = `555fcf0`
- 状态：**实测**（读数均为本机复跑；未验证项单列见文末）
- 工具链 pin 真源：`FLUTTER.lock`（tag `3.44.9+ohos-1.0.0`、frameworkRevision `fda3a43…`、engineRevision `5a2a6a4…`、embedding HAR `1.0.0-71a5438a6d9`）

## 1 资产落位 (i)：登记 + injectNativeModules（不再需要 PoC 手补 rawfile）

宿主侧 4 处改动（`build.sh` 时序 = 先 flutter 后 hvigor）：

| 文件 | 动作 |
|---|---|
| `build-profile.json5` | `modules[]` 增 `flutter_module`（srcPath `./flutter_module/.ohos/flutter_module`） |
| `hvigorconfig.ts`（新增） | `injectFlutterModules()` → 官方 `includeNode` 口径 |
| `hvigorfile.ts` | `plugins: flutterPlugins()`（`flutter-hvigor-plugin`，缺失时返回空数组，不炸 ArkTS 构建） |
| `entry/oh-package.json5` | 增 `"@ohos/flutter_module": ""`（官方 Consuming the Module 第 4 步） |
| `oh-package.json5`（仓根） | 静态 `overrides` → `libs/flutter/*.har`（由 `scripts/prepare-flutter-har.sh` 落位） |

**AdaptorError 00303038 未复现**：登记 `flutter_module` + `injectNativeModules` 同时在场时 hvigor 接受该节点；
PoC 阶段三把它记作「includeNode 被拒」的**假设**，本轮实测推翻（PoC 当时的真实缺口是 entry 未声明 `@ohos/flutter_module`）。

实测读数（`bash scripts/build.sh debug`）：

```
> hvigor BUILD SUCCESSFUL in 13 s 11 ms
Flutter 资产断言：kernel_blob=1（mode=debug）
```

- 断言实现：`scripts/build.sh` 后置步 `unzip -l entry-default-unsigned.hap | grep -c 'flutter_assets/kernel_blob.bin'`，期望 1，否则 exit 1（过渡性 fail-closed 守卫，卡面口径 (i) 稳定后摘除）。
- 反证（同轮实测）：`entry/oh-package.json5` 缺 `@ohos/flutter_module` 时同一条命令计数 = **0**，断言如期判红。
- `flutter build har --debug` 产物：`flutter_module/build/ohos/har/debug/{flutter_embedding_debug,arm64_v8a_debug,flutter_module}.har`；
  节点 rawfile `flutter_assets` 条目 = 11（含 `kernel_blob.bin`）。

## 2 桥接总线（单通道 + 三态信封 + 唯一注册表）

| 文件 | 作用 |
|---|---|
| `entry/src/main/ets/bridge/BusSpec.ets` | 类型 + 信封构造/解析 + 参数取值助手（`arktsCode` 原样带 `BusinessError.code`） |
| `entry/src/main/ets/bridge/CapabilityBus.ets` | `register()` 唯一注册表（同名二次注册直接抛）+ `capabilities()` 自省 + 分派 |
| `entry/src/main/ets/bridge/BusChannels.ets` | `MethodChannel('legado/bus')` + `EventChannel('legado/bus/events')`；EntryAbility 只调 `attach(engine)` |
| `entry/src/main/ets/bridge/BusSubscriptions.ets` | 单 EventSink + topic 复用（14 类现有事件常量，含 `sourceChanged`） |
| `entry/src/main/ets/bridge/BusBootState.ets` | boot 门状态（`app.bootstrap.status` 的唯一数据源） |
| `entry/src/main/ets/bridge/methods/*.ets` | 18 点 + 内建方法的薄适配（无业务逻辑） |

注册表条目数（生成器解析 = 运行时注册表同一份数组）：**23**（内建 2 + RPC 订阅 2 + shelf 8 + settings 10 + app 1）。

## 3 Dart typed client 生成器

`node scripts/gen-flutter-bus.mjs`（`--check` 为漂移门禁）：解析 `bridge/methods/*.ets` 的
`{ name, params, returns, handler }` 字面量，产出 `flutter_module/lib/bus/bus_registry.g.dart` 与 `bus_typed.g.dart`。

```
$ node scripts/gen-flutter-bus.mjs
[gen-flutter-bus] wrote registry=23 methods
```

## 4 单 FlutterPage 容器 + boot 门

- `entry/src/main/ets/pages/FlutterHostPage.ets`：单 `FlutterPage({viewId})` + 读数句柄（`id=flutterHostReadout`）+
  `AppConfigBootstrap.ready → AppModule.init → BusBootState.markReady()`。
- `EntryAbility extends FlutterAbility`；`onWindowStageCreate` 只 `super` + 窗口底色（不二次 loadContent）；
  `configureFlutterEngine` 只一行 `BusChannels.attach(engine)`。
- 容器为 **opt-in**：默认路由仍是 `pages/Index`（`pagePath()` 读启动参数 `flutterHost=1` 才进容器）——B0 不改既有 ArkTS 入口行为。

## 5 门禁读数

| 项 | 命令 | 读数 |
|---|---|---|
| ⑤ 产品树可达 | `node scripts/gate-harmony-reach.mjs --product-tree --json` | **PASS**：`arktsErrors=0`、`hvigorExitCode=0`（依赖包内 2 条单列 `dependencyArktsErrors`，见 §7） |
| ⑥ golden 抽样 3 | `node scripts/gate-harmony-slice.mjs --case {ai-chat-repository,book-knowledge-repository,reader-session} --json` | `pass=true` ×3，rc=0 |
| ⑦ 脚本语法 | `node --check scripts/gen-flutter-bus.mjs`、`bash -n` 四个 shell | rc=0 |
| ⑧ 重复实现 | `node scripts/check-no-dup.mjs` | PASS（29 族均未上涨） |

## 6 环境坑（本轮新增，已落进脚本单一实现）

- `scripts/_flutter-toolchain.sh`（新增，唯一实现）：HOME/PUB_CACHE 重定向、`OHOS_SDK_HOME` 指向「数字版本目录 + toolchains」的假 SDK 根、`HOS_SDK_HOME=/opt/deveco-sdk/HarmonySDK`。
- `scripts/_deveco-toolchain.sh` 末尾追加同一处导出（`build.sh` 与 `gate-harmony-reach.mjs` 同源）——否则 hvigor 内嵌的 FlutterTask 报 `Flutter failed to check for directory existence at "/lost+found/toolchains"`。
- ohpm 只认 `HOME`（`OHPM_HOME` 无效），本机 `$HOME/.ohpm` 为 EROFS：不重定向 HOME 时 hvigor 报 `00640001 System Error / EROFS`（实测）。

## 7 未解决项（未验证 / 判红）

1. **⑤ 产品树可达判红 → 已修（2026-12-16 收口）**：根因是派生副本缺 `node_modules/flutter-hvigor-plugin`
   （实测该路径不存在）→ `flutterPlugins()` 空数组、`injectFlutterModules()` 直接 return → 副本里 flutter 依赖
   既无 entry 依赖注入、也无与实际安装 spec 一致的 overrides → 941 条 `Failed to resolve OhmUrl` + `hvigorExitCode=255`。
   `scripts/gate-harmony-reach.mjs` 派生副本机制三处改动：
   - 派生副本轮 Flutter 运行时环境：spawn `scripts/_flutter-toolchain.sh` 取 `env -0` 灌进探针子进程（与工具链脚本同源，不抄第二套默认值）；
     （插件到场后 hvigor 会真跑 `ohpm install`，不重定向 HOME 就撞本机 `$HOME/.ohpm` 的 EROFS）
   - **等效路径**把插件指给副本：`FLUTTER_HVIGOR_PLUGIN=<工具链>/flutter_flutter/packages/flutter_tools/hvigor`（不锚软链，符合 AGENTS.md §7）；
   - 副本 `overrides` 与锁文件里那次安装的 spec 对齐（`alignFlutterOverridesWithLock`）。
   实测：`pass=true`、`arktsErrors=0`、`hvigorExitCode=0`（`bash scripts/build.sh debug` 同轮不回归：BUILD SUCCESSFUL + `kernel_blob=1`）。
   **口径说明（待裁决）**：探针把可达图文件全部当项目文件注入，flutter_ohos 包内 `Any.ets` / `TextInputChannel.ets`
   报 2 条 `arkts-limited-esobj`；同两文件在本机真实构建里是 WARN。判据据此把 `oh_modules` 内的错误单列为
   `dependencyArktsErrors`（JSON 字段 + 摘要行照常打印，不阻塞），阻塞只看产品树文件；分类**严格按路径**：只有
   `/oh_modules/.ohpm/` 解析面内的文件计入单列，任何产品树路径一律进阻塞 `arktsErrors`。
   2026-12-16 Lead 裁定：定性为**门禁误报修正**（同两文件在真实构建里是 WARN，先例 #333/#445/#477），不判放宽。
   登记：`docs/known-deviations.md`「环境与工具链」节同名条目（两份文档互相指针）。实测 `pass=true / arktsErrors=0 /
   dependencyArktsErrors=2 / arktsErrorsRaw=2 / hvigorExitCode=0`。
2. 设备侧未跑（首帧出图 / 书架页经 bus 读书列表 / `bus.capabilities` 与注册表逐项比对）：本卡只做到构建 + 静态读数。
3. `scripts/gen-flutter-bus.mjs --check` 尚未接进 CI（只在本机手跑）。

[![](https://img.shields.io/badge/powered_by_dsh-4D6BFE?style=flat-square&logo=deepseek&logoColor=white)](https://github.com/deepseek-ai/deepseek-harness)
