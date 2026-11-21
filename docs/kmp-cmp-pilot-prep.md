# CMP 试点前置调研（静态，不含实现）

> 来源：`gitcode.com/CPF-KMP-CMP/kmp-cmp-example` 分支 **cmp-example**（Compose 版本）+ `@cpf-kmp-cmp/compose` HAR 1.9.2-1.3.0（已下载解包）+ docs 仓库。
> 未安装任何工具、未构建、未写代码。本地副本：`.refs/kmp-eval/`。

## 0. 结论摘要

| 问题 | 结论 |
| --- | --- |
| CMP 能不能跑 | 能。示例是标准 DevEco 工程 + `Compose({controller})` 组件 + 已发布 ohpm/Maven 制品 |
| 是否必须用 Android Studio 插件 | **不必**。CMP 构建是纯 Gradle（示例未用任何 cpf 插件），插件只做工程模板/同步/调试体验 |
| 与现有 hvigor 的关系 | **无集成**：Gradle 只产 `libkn.so` + 头文件 + 资源，用 Copy 任务塞进 `harmonyApp`，HAP 仍由 hvigor 出 |
| 与我们的 Navigation 对接 | 可行（Compose 是普通 ArkUI 组件，可放进 NavDestination），但**返回键必须显式转发** |
| 体积 | 实测 HAR 1.17 MB / 解包 2.7 MB；Skia 静态链进 libkn.so（skiko klib 25.8 MB，产物未实测）。预估 HAP 从 17.1 MB → **26–33 MB** |
| 建议 | 试点可做；单页面不值这个体积，只有在「CMP 成为主要 UI 栈」时才划算 |

## 1. 在我们仓库要加什么

### 1.1 新增 Gradle 工程（建议 `harmony/cmp/`，与 ArkTS 工程并列）

| 文件 | 作用 | 来源 |
| --- | --- | --- |
| `settings.gradle.kts` | 仓库指向他们的 Maven + plugin portal | 抄 `cmp-example/settings.gradle.kts`，去掉 `include(":composeApp")` 改 `:shared` |
| `build.gradle.kts` | 四个 plugin alias（kmp/compose/composeCompiler，可去掉 androidApplication） | 抄根 `build.gradle.kts` |
| `gradle.properties` | `kotlin.native.cacheKind=none`、`rendererBackend=skia`、`ohosSkikoVersion=0.9.22.2-1.3.0` | 抄 `cmp-example/gradle.properties` |
| `gradle/libs.versions.toml` | kotlin **2.2.21-1.3.0**、composeMultiplatform **1.9.2-1.3.0**、agp 8.6（仅当保留 androidTarget） | 抄 `gradle/libs.versions.toml` 裁剪 |
| `gradle/wrapper/gradle-wrapper.properties` | Gradle 8.9 | 抄（distributionUrl 用的是腾讯镜像） |
| `gradlew`, `gradlew.bat` | wrapper | 抄 |
| `shared/build.gradle.kts` | `ohosArm64()`/`ohosX64()` + `binaries.sharedLib { baseName="kn"; export(compose.export) }` + fusion 的 11 个 `-l` + cinterop `resource.def` + `publish*BinariesToHarmonyApp` | 抄 `composeApp/build.gradle.kts` 裁剪 |
| `shared/src/ohosMain/kotlin/.../MainArkUIViewController.kt` | 导出 `MainArkUIViewController(env)` 给 ArkTS | 抄 `composeApp/src/ohosMain` |
| `shared/src/ohosMain/cinterop/resource.def` + `include/` | 资源 cinterop | 抄同名文件 |
| `shared/src/commonMain/...` | 试点页面 Kotlin 源码 | 新写（试点本体） |

### 1.2 修改现有 ArkTS 工程

| 文件 | 改动 | 来源/依据 |
| --- | --- | --- |
| `harmony/entry/oh-package.json5` | 加依赖 `"@cpf-kmp-cmp/compose": "1.9.2-1.3.0"` | HAR 的 oh-package.json5 |
| `harmony/entry/src/main/cpp/CMakeLists.txt` | 新增：`find_package(compose)` + 链接 libkn.so，产出 libentry.so | 抄 `harmonyApp/entry/src/main/cpp/CMakeLists.txt` |
| `harmony/entry/src/main/cpp/napi_init.cpp` | 新增：`#include "libkn_api.h"` + `androidx_compose_ui_arkui_init` + 注册 `MainArkUIViewController`（约 50 行） | 抄 `napi_init.cpp` |
| `harmony/entry/src/main/cpp/types/libentry/{Index.d.ts,oh-package.json5}` | NAPI 声明包 | 抄 |
| `harmony/entry/build-profile.json5` | 加 `externalNativeOptions`（cmake path + abiFilters arm64-v8a） | 抄 `harmonyApp/entry/build-profile.json5` |
| `harmony/entry/src/main/ets/entryability/EntryAbility.ets` | `onCreate` 里调 `initResourceManager(this.context.resourceManager)` | HAR README 明确要求 |
| `harmony/entry/libs/{arm64-v8a,x86_64}/libkn.so` + `cpp/include/*/libkn_api.h` | Gradle publish 生成（**不入库**） | publish 任务输出 |

### 1.3 依赖制品（全部公开可取）

| 类型 | 坐标 | 版本 | 备注 |
| --- | --- | --- | --- |
| ohpm | `@cpf-kmp-cmp/compose` | 1.9.2-1.3.0 | HAR 1,167,815 B；含 `libskikobridge.so`(78 KB) + `libc++_shared.so`(1.26 MB) × 2 ABI；compatibleSdkVersion 12 / HarmonyOS |
| Maven | `org.jetbrains.kotlin:kotlin-gradle-plugin` | 2.2.21-1.3.0 | 来自 `maven.eazytec-cloud.com` |
| Maven | `org.jetbrains.compose`（composeMultiplatform 插件） | 1.9.2-1.3.0 | 同上 |
| Maven | `org.jetbrains.compose.export:export` | 1.9.2-1.3.0 | sharedLib 必须 export |
| Maven | `org.jetbrains.skiko:*` | 0.9.22.2-1.3.0 | `skiko-ohosarm64` klib **25.8 MB**（编译期） |

### 1.4 构建步骤（在现有 `assembleHap` 之外新增）

```bash
cd harmony/cmp && ./gradlew :shared:publishDebugBinariesToHarmonyApp   # 产 libkn.so + 头文件 + composeResources
cd harmony && ./hvigorw assembleHap                                    # 现有流程不变
```

> 两步之间**只有文件拷贝**（Copy 任务），没有 Gradle↔hvigor 集成，所以不会和现有门禁冲突；但门禁要变成「先 Gradle 后 hvigor」两段。

## 2. 工具链可行性初判

### (a) Gradle 8.9 + AGP 8.6 + JDK17 vs 我们 JDK21 / hvigor

- Gradle 8.9 支持 JDK **17–22**，我们 JDK 21 可用；AGP 8.6 也要求 17+，同样可用。**不冲突**。
- 更省事的做法：试点**不保留 androidTarget**（我们不做 Android），删掉 `androidApplication`/`android` 块 → 不需要 Android SDK、不需要 AGP，只要 JVM + Gradle + 他们的 Kotlin 插件。
- 风险：首次构建要下载 Kotlin/Native 工具链（konan，几百 MB）；`kotlin.native.cacheKind=none` 意味着每次全量编译，慢。
- hvigor 与 Gradle 是两套进程/两套缓存，互不影响（hvigor 用 node，我们已确认它不参与 Kotlin 编译）。

### (b) 离线 Android Studio 插件（KMP OHOS Support 1.1.0）是必须的吗

**不是必须的。** 证据：

1. `cmp-example/composeApp/build.gradle.kts` 的 plugins 只有 `kotlinMultiplatform` / `androidApplication` / `composeMultiplatform` / `composeCompiler` —— **没有任何 cpf 插件**；
2. 文档 `工具链介绍.md` 列的插件功能是：工程初始化、鸿蒙工程同步、设备识别、一键运行、断点调试、ArkTS 支持 —— 都是 IDE 体验；
3. README 的鸿蒙流程就是命令行两步：`./gradlew :composeApp:publishDebugBinariesToHarmonyApp` → DevEco 打开 harmonyApp 编译运行。
   → **无头/CI 可行**（JDK17+、Gradle 8.9、能访问他们 Maven；签名仍用 DevEco 或我们的 `.refs/sign-hap.sh`）。
- 唯一与 IDE 版本挂钩的是 **akinterop 的 ArkTS 注解路线**（要 DevEco 6.1.1.280+），CMP 页面不走那条路。

### (c) `publishDebugBinariesToHarmonyApp` 的输入输出（读源码确认）

- 定义：`composeApp/build.gradle.kts` 末尾，用 `tasks.register<Copy>` 生成 debug/release 两版。
- 输入：`build/bin/ohosArm64/{debug|release}Shared/libkn.so`、`libkn_api.h`（x64 同）；`src/commonMain/composeResources/**`
- 输出：
  - `harmonyApp/entry/libs/{arm64-v8a,x86_64}/libkn.so`
  - `harmonyApp/entry/src/main/cpp/include/{arm64-v8a,x86_64}/libkn_api.h`
  - `harmonyApp/entry/src/main/resources/rawfile/composeResources/<rootProject>.<module>.generated.resources/`
- 依赖任务：`link{Debug|Release}SharedOhosArm64`、`link...OhosX64`。
- 注意：这是**普通 Copy 任务**，失败模式简单（缺文件就报 Copy 失败），不会隐藏状态。

## 3. 试点页面候选

筛选条件：0 覆盖 / 纯 Compose / 不依赖 Android 特有能力 / 500–1500 行 / 视觉可独立验证。
扫描方式：对 `@Composable` 文件逐个 grep android/Context/ActivityResult/coil/WebView 等。

| # | 上游文件 | 行数 | @Composable | 非 compose 依赖（关键） | R. 引用 | 平台特化 | 改造量评估 |
| --- | --- | ---: | ---: | --- | ---: | ---: | --- |
| 1 | `ui/book/read/sheet/ThemeListContent.kt` | 883 | 2 | ReadStyleResolver / READ_STYLE_PRESET_COUNT / SelectionBottomBar | 26 | 2（insets/scaffold） | **中**：主题数据源做成 stub，即可纯 UI 跑通；视觉最可验证（封面/配色网格） |
| 2 | `ui/book/read/sheet/TextProcessingSheet.kt` | 602 | 8 | ContentProcessConfigUiState / ReplaceRule / ConfigListEntry | 30 | 0（CLEAN） | **中低**：数据类是纯 data class；R→常量即可；无图片无手势 |
| 3 | `ui/book/read/MarkingSelectionMenu.kt` | 593 | 6 | ColorPickerSheet / AppTextField / NormalCard / MarkingPresetColors | 4 | 3 | **中高**：R 最少但要一起带 4 个 widget 组件；颜色拾取交互要重做 |
| 4 | `ui/book/read/sheet/MoreConfigSheet.kt` | 475 | 4 | ReadPreferences / ReadSettings / Tiny*SettingItem | 62 | 0（CLEAN） | **机械量大**：逻辑最简单，但 62 处 R 全是字符串，要建 62 个常量/资源 |

**推荐**：第一试点选 **#1 ThemeListContent**（视觉可独立判断对错，数据可 stub），第二试点选 **#2 TextProcessingSheet**（数据最干净、无图片）。
**不推荐**本批做：`ui/dict/DictSheet.kt`（用 Android WebView，无法移植）、`ReadBookRouteScreen/ReadBookScreen`（依赖 Activity/Context/ActivityResult 太多）、任何 `*MenuBar*`（Context+coil+insets 三件套）。

## 4. 技术点 ①：`Compose` 组件与我们 Navigation 的对接

### 组件能力（读 `Index.d.ets`）

```ts
@Component
declare struct Compose {
  componentId: string; controller: ArkUIViewController | undefined; composeUUID: string;
  libraryName: string | undefined; onBackPressed: (() => boolean) | undefined;
  @Prop rotationParticipant: boolean; @Prop rotationSnapshotEnabled: boolean;
  nestedScrollInnerAxis: string | undefined; @Prop private bgColor: any;
  aboutToAppear(): void; build(): void;
}
```

- **没有 `modifier` 参数** → 尺寸/布局由父容器决定（放进 NavDestination 内容区即可，全屏）。
- 另有 `FusionRendererCompose` / `SkiaRenderCompose` / `ComposeNodeController` / `PreCompose` 等导出，说明还能做**节点级嵌入**（非整页）。

### 放进 navDestination 的结论：可行，但返回键必须转发

1. 生命周期：宿主页面在 `onPageShow/onPageHide` 调 `controller.onPageShow()/onPageHide()`（示例 `Index.ets` 就是这么写的）。我们的 `NavDestination` 有 `onShown/onHidden` → 在里面对应转发即可。
2. 返回键：示例把返回交给 `onBackPressed` 回调 → `controller.onBackPress()`。我们要在 `NavDestination` 的返回路径上先问 CMP：`if (controller.onBackPress()) true else 交给 NavPathStack`。
3. **风险（试点必须先验证）**：
   - 系统侧滑/返回手势由 ArkUI Navigation 处理，CMP 看不到；若 CMP 内部有自己的页面栈，会出现「手势直接退出整个 CMP 页面」而不退 CMP 内部页。
   - 因此**第一试点选单页无内部导航的页面**（ThemeListContent/TextProcessingSheet 正好满足），把这块风险推迟。
4. 还有一条硬要求：`initResourceManager(this.context.resourceManager)` 必须在 `EntryAbility.onCreate` 调用，否则 CMP 取不到 rawfile 资源（README 明写）。

## 5. 技术点 ②：包体积（实测 + 估算）

| 项 | 实测/来源 | 大小 |
| --- | --- | ---: |
| `@cpf-kmp-cmp/compose` HAR（下载） | ohpm | 1,167,815 B ≈ 1.1 MB |
| HAR 内 `libs/`（两个 ABI） | 解包 | 2.7 MB |
| ├ `libskikobridge.so` | 解包 | 78 KB / ABI |
| └ `libc++_shared.so` | 解包 | 1.26 MB / ABI |
| HAR 内 `ets/`（modules.abc） | 解包 | 412 KB |
| `skiko-ohosarm64` klib | Maven content-length | 27,036,042 B ≈ 25.8 MB（**编译期**，不是产物） |
| 我们当前 HAP | `entry-default-unsigned.hap` | 17,895,062 B ≈ 17.1 MB |

- **Skia 本体不进 HAR**：以 klib 形式参与链接，静态打进 `libkn.so`（`libskikobridge.so` 的 NEEDED 只有 libEGL/libGLESv3/libnative_vsync/libuv/libace_ndk 等**系统**库）。
- 参考：无 Compose 的 kmp-example 的 `libkn.so` = 4.1 MB；带 Skia 的 `libkn.so` **未实测**，按 klib 规模与常见 CMP 产物体积估计 **8–15 MB**。
- 估算：只出 arm64-v8a 时，HAP ≈ 17.1 + 8~15 + 1.3（libc++，可能系统已有可去重）+ 0.08 ≈ **26–33 MB**。
- 统一渲染（fusion-renderer）：不额外捆绑绘制库（用系统 ArkUI C-API），但 skiko fusionrenderer klib 同样 ~26 MB，`libkn.so` 体积同类；**额外要求 HarmonyOS 6.0.0.45+**。
- 判断：**一个页面换 9–16 MB 不划算**；如果 CMP 后面承载 30%+ 的 UI，才值得。试点必须实测 `build/bin/ohosArm64/debugShared/libkn.so` 与最终 HAP 的确切大小。

## 6. 其它风险与未验证项

1. **runtimeOS 差异**：示例 `runtimeOS: "HarmonyOS"` + compatible 5.0.5(17)；我们 `runtimeOS: "OpenHarmony"` + 26.0.0。HAR 元数据写的是 `compatibleSdkType: "HarmonyOS"`, `compatibleSdkVersion: 12`。能否装进 OpenHarmony runtime 的 HAP，**只能实测**。
2. **原生编译首次进入我们的 hvigor 构建**：我们目前 `entry` 没有 `cpp/`（QuickJS 是预编译 .so）。宿主已装 `/usr/bin/cmake`、`ninja`，SDK 里有 `ohos.toolchain.cmake`（`.ohos-sdk/linux/26.0.0/native/build/cmake`），但 hvigor 是否接受 `externalNativeOptions` 需实测；备选做法是用脚本自编 `libentry.so` 入库（同 `lib/quickjs/build-native.sh` 模式）。
3. **未验证**：没有实际构建/运行；`libkn.so` 真实体积、帧率、手势返回、HAP 装机均为空。
4. 版本锁定在社区 fork（Kotlin 2.2.21-1.3.0 / CMP 1.9.2-1.3.0 / skiko 0.9.22.2-1.3.0）与第三方 Maven（`maven.eazytec-cloud.com`）。

## 7. 试点最小闭环（建议的验收条件）

1. `harmony/cmp` 能 `./gradlew :shared:publishDebugBinariesToHarmonyApp` 成功，产出 arm64 `libkn.so`。
2. `harmony` 能 `hvigorw assembleHap` 成功，HAP 内含 `libkn.so` + `libentry.so`。
3. 真机（API 26 / 7.0.0.111）装上，能进到试点页面并交互一次，返回键正确。
4. 记录：`libkn.so` 大小、HAP 大小、首帧时间（用 ArkUI 侧打点，不强求 FPS）。
5. 交付一份「接入成本清单」：新增文件数、新增构建步骤、CI 改动点。
