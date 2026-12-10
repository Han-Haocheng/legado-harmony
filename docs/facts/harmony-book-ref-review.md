# 鸿蒙教材随书源码评估（aqi00/harmony）—— 能用/不能用映射

| 项 | 值 |
|---|---|
| 来源 URL | https://gitee.com/aqi00/harmony/ |
| 作者 / 书名 | 欧阳燊 ·《鸿蒙 HarmonyOS 6 应用开发：从零基础到 App 上线》附录源码（清华大学出版社） |
| **许可证状态** | **未声明（license: null）——禁止复制任何代码进本仓** |
| 克隆 commit | `d2797c5bf320f850d1ce3a3facb8c89cd98162c5`（`--depth 1`，2026-12-03） |
| 克隆位置 | `uikit:.tmp-work/ref-harmony-book`（`.tmp-work/` 被 `.gitignore` 忽略，未入库、未 `git add`） |
| 评估日期 | 2026-12-03 |
| 本仓读数所处树 | `feat/layer-def-recut @ 7775866`（`uikit` 工作树） |
| 状态 | 章节目录/文件行号/许可 = **实测**；ReaderKit 运行时可用性 = **未验证**（见 §7） |
| 体量 | 16 章 3,196 文件 / 157 MB；`chapter17` 单章 18,625 行 `.ets` |

**取证命令**（复算用，全部只读）：

```bash
cd .dsh-ops/worktrees/uikit
git clone --depth 1 https://gitee.com/aqi00/harmony.git .tmp-work/ref-harmony-book
git -C .tmp-work/ref-harmony-book rev-parse HEAD
curl -s https://gitee.com/api/v5/repos/aqi00/harmony | grep -o '"license":[^,]*'   # → "license":null
ls -a .tmp-work/ref-harmony-book | grep -i 'licen\|copying'                        # → 无输出（无 LICENSE 文件）
for d in .tmp-work/ref-harmony-book/chapter*; do echo "$d $(find $d -name '*.ets' | wc -l)"; done
```

## 0. 结论速览

1. **唯一有真正借鉴价值的是 `chapter17`**：它用系统 kit 而不是自己写排版引擎——EPUB/MOBI/AZW3 交给 `@kit.ReaderKit`（`bookParser` + `readerCore` + `ReadPageComponent`），PDF 交给 `@kit.PDFKit`（`pdfService` + `PdfView`）。这正好戳中我们最贵的那块（EPUB 渲染 + 分页断行自研）。
2. **组件级借鉴价值低于我仓现有基线**：`docs/ui-baseline.md:100-114` 的映射表已覆盖且更全；该书 `GridRow` / `SideBarContainer` / `bindContentCover` **0 命中**，`bindSheet` 全仓仅 1 处。
3. **明确不采纳其组织方式**：教学式「一页一 API」+ 旧 `router.pushUrl`（256 处）+ 整页逻辑内联。我们的 1:1 数据层与 ViewModel 契约、`Navigation`+`NavPathStack` 骨架都不该向它靠。

## 1. 章节主题表（chapter02–17）

| 章 | 主题 | 页面数 | 代表页面（`chapterNN/entry/src/main/ets/pages/`） |
|---|---|---|---|
| 02 | 工程骨架 / 入口 | 1 | `Index` |
| 03 | ArkTS 语法：类型、类、接口、控制流 | 11 | `TypeClassPage`、`ControlLoopPage`、`QuoteOtherPage` |
| 04 | 常用组件：Text / Button / 三种布局 | 18 | `TextFontPage`、`LayoutFlexPage`、`LayoutRelativePage` |
| 05 | 页面路由与参数、Emitter 跨页通信 | 17 | `GoLoginPage`、`ParamRequestPage`、`EmitterSendPage` |
| 06 | 表单选择、图片、Picker、登录页 | 20 | `ChooseRadioPage`、`PickerDatePage`、`LoginMainPage` |
| 07 | 文件读写 / `relationalStore` / 首选项 / 应用上下文 | 31 | `DocumentPickerPage`、`DatabaseCreatePage`、`FileWritePage` |
| 08 | 列表 / 网格 / 轮播 / Tabs（**组件密度最高**） | 15 | `ListComplexPage`、`GridIrregularPage`、`TabsBottomPage` |
| 09 | 通知 / 后台任务 / 代理提醒 / 录音震动 | 13 | `NotificationSimplePage`、`LongTaskPage` |
| 10 | 绘制 / 手势 / 导航 / 下拉刷新 | 17 | `NavigationBottomPage`、`GesturePinchPage`、`PullDownRefreshPage` |
| 11 | 属性/帧/关键帧动画、页面转场、共享元素 | 13 | `TransitionPageOnePage`、`TransitionSharedOnePage` |
| 12 | HTTP / Web / WebSocket / socketio / 前端桥 | 14 | `WebScriptPage`、`HttpGetPage`、`WebBridgePage` |
| 13 | 音视频、相机、图片（含泛型 `IDataSource` 包装） | 10 | `AudioPlayPage`、`CameraPhotoPage` |
| 14 | 位置 / 地图 / 传感器 | 14 | `MapBasicPage`、`SensorStepPage` |
| 15 | 扫码、人脸/活体、OCR、语音、图像分类 | 12 | `BarcodeScanPage`、`TextRecognizePage`、`VoiceTTSPage` |
| 16 | 设备信息 / 多语言 / 显示模式 | 4 | `DeviceInfoPage`、`MultiLanguagePage`、`ShowModePage` |
| **17** | **电子书阅读器 App（多格式）** | 17 | `EpubReaderPage`、`PdfReaderPage`、`MdReaderPage`、`MhtReaderPage` |

`chapter17` 的自研解析器目录：`djvu/ docx/ fb2/ md/ mht/ ofd/ pptx/ rtf/ xlsx/` + 独立模块 `chm/`（`src/main/cpp/napi_init.cpp`，Native C++）。

## 2. 可借鉴（借鉴 = 思路与组件写法，不复制代码）

| # | 能力 | 该书出处 | 我们现状 | 建议动作 |
|---|---|---|---|---|
| B1 | **EPUB/MOBI/AZW3 用系统 kits 而非自研引擎**：`bookParser.getDefaultHandler(path)` → `registerBookParser` → `ReadPageComponent` | `chapter17/entry/src/main/ets/pages/EpubReaderPage.ets:1`、`:14`、`:47-58`、`:93-98`；API 面：`getDefaultHandler`(`@hms.core.readerservice.bookParser.d.ts:418`)、`BookInfo.bookTitle`(`:288`)、`getCatalogList`(`:54`)、`getSpineList`(`:67`)、`getResourceContent`(`:102`) | `lib/epublib/Epublib.ets` + `service/epub/*` + 自研断行/分页；`ReaderKit` 全仓 **0 命中** | **值得一次可行性探针卡**（见 §6-①），不并入本轮批量重设计 |
| B2 | **PDF 用 `@kit.PDFKit`（`pdfService.parse` + `PdfView` + `PdfController`）** | `chapter17/.../pages/PdfReaderPage.ets:2`、`:23`、`:27` | `service/localBook/import/ImportPlatform.ets:99` 注释称「SDK 没有 `@ohos.pdfService`/`@kit.PDFKit`」，实测 **SDK 26.0.0 有**（`/opt/deveco-sdk/HarmonySDK/26.0.0/hms/ets/kits/@kit.PDFKit.d.ts`，`@since 5.0.0(12)`） | **纠错**：注释改成「编译期存在，运行期未验证」；不据此改产品逻辑 |
| B3 | **泛型 `IDataSource` 包装 LazyForEach** | `chapter13/entry/src/main/ets/entity/BaseDataSourceWrapper.ets:4-30`（30 行，`list` + `DataChangeListener`） | 已有 4 份手写实现：`ui/main/routes/ListDataSource.ets:7`、`ui/book/readRecord/ReadRecordKeysSource.ets:7`、`ui/book/toc/TocHierarchy.ets:220`、`view/ReaderView.ets:115`（**后两者同名 `TocDataSource`，重复**） | 先按 `AGENTS.md` §5.1 合成一份，再谈借鉴；不要再新增第 5 份 |
| B4 | `Navigation` + `NavPathStack` 的两个坑（**实证注释**） | `chapter10/.../pages/NavigationBottomPage.ets:6`、`:21`、`:35-36`（「预览器观察不了 Navigation 的跳转结果」「必须把 pageInfos 作为构造参数，否则不响应 pushPath」）、`:38` | 基线已强制 `Navigation`+`NavPathStack`（`docs/ui-baseline.md:102`、`:122`），但核对表未含这两条 | 建议由 Lead 决定是否并入 `ui-baseline.md` §5 核对项（**我不改规格文件**） |
| B5 | 多类型行混排列表（`LazyForEach` 内按数据分支出不同 `ListItem`） | `chapter08/.../pages/ListComplexPage.ets:17`；`LazyForEach` 另见 `chapter08/.../business/ClassAppliancesView.ets:11` | 书架/目录/书源列表已有各自实现 | 仅作写法参照（`if/else` 分支 + 子组件拆分） |
| B6 | `Tabs`+`Swiper` 联动（底部 tab 容器） | `chapter08/.../business/DepartmentClassView.ets:10`（`Tabs({ barPosition })`）、`DepartmentHomeView.ets:26`（`Swiper`） | 已有 `AppBottomBar` + `Tabs` 骨架 | 无需采纳；若遇 tab 与横滑冲突可来对读 |
| B7 | `Refresh` 下拉刷新骨架 | `chapter10/.../pages/PullDownRefreshPage.ets:10`（`Refresh({ refreshing: $$... })`） | 基线映射已有（`ui-baseline.md:111`） | 无新增 |
| B8 | `Search` 双向绑定写法 | `chapter06/.../pages/TextSearchPage.ets:13`（`Search({ value: $$this.searchText })`） | 已有检索页 | 无新增 |
| B9 | 手势组合（`PinchGesture`/`PanGesture` 挂在容器上） | `chapter10/.../pages/GesturePinchPage.ets:14`、`GesturePanPage.ets:14` | 阅读器缩放/翻页手势自研 | 仅手势声明式写法参照；**时序判据仍须自己点检**（spec §2.3 渲染核心归前端面） |
| B10 | `pageTransition` / `sharedTransition` 转场 | `chapter11/.../pages/TransitionPageOnePage.ets:23`、`TransitionSharedOnePage.ets:16`、`:28` | 推栈由 `Navigation` 统一管理 | **部分借鉴**：共享元素可用于封面→详情；整页转场我们不需要 |
| B11 | 文件选择器 `DocumentViewPicker` | `chapter07/.../pages/DocumentPickerPage.ets:47-48` | 导入链路已有（`service/localBook/import/`） | 仅对照 URI/权限处理 |
| B12 | `Web` 渲染 HTML（EPUB→HTML 的替代路线） | `chapter12/.../pages/WebLocalPage.ets:13`、`:22`（`onPageEnd`）、`WebScriptPage.ets:32`、`:35`（`javaScriptAccess`）、`chapter17/.../pages/MhtReaderPage.ets:270` | 我们是 ArkUI 组件重排，非 WebView | **先决策再谈**：WebView 与 ArkUI 重排互斥（见 §6-③） |
| B13 | `relationalStore` 建库/写库 | `chapter07/.../pages/DatabaseCreatePage.ets:9`、`:13` | 已是 `@kit.ArkData` 62 处 | 无新增 |

## 3. 不适用（给理由，不是「看着不合适」）

| # | 该书做法 | 出处 | 为什么不适用 |
|---|---|---|---|
| N1 | **旧 `router.pushUrl` 页面跳转（全仓 256 处）** | `chapter05/.../pages/Index.ets:15`、`chapter17/.../pages/Index.ets:1`、`:14-16` | 我仓基线强制 `Navigation`+`NavPathStack`（`ui-baseline.md:102`/`:122`，spec §2.3）；`router` 无栈语义、不支持 NavDestination 生命周期。**照抄即回退** |
| N2 | 教学式「一页一 API」目录（章内 10–31 个演示页） | `chapter03`（11 页）、`chapter04`（18 页）、`chapter08`（15 页） | 它是教材目录，不是产品信息架构。我们按上游功能点重设计，不按它的分页方式组织页面 |
| N3 | 整页逻辑内联（`aboutToAppear` 里串起 init/parse/导航/封面） | `chapter17/.../pages/EpubReaderPage.ets:36-84`（整页 114 行） | 与 1:1 数据层 + `*ViewModel`/`*Contract` 契约冲突；我们是移植而非新建，状态必须来自上游同构的 VM |
| N4 | 阅读设置示例被整段注释 | `chapter17/.../pages/EpubReaderPage.ets:16-32`（`readerSetting` 全注释） | 书里**没有**生产态阅读设置（字号/行距/夜间/翻页模式）的可用范例，不能当我们的设置页参考 |
| N5 | 无任何断言/证据（无 golden、无单测、无 UiTest） | 全仓 `grep -c case.ts\|describe(\|assert` ≈ 0（仅 `@ohos/hypium` devDependency） | 教学源码只证「能跑」，不能作为等价证据；我仓验收必须 golden/点检 |
| N6 | `GridRow`/`GridCol` 响应式断点、`SideBarContainer` 侧栏、`bindContentCover` 全屏浮层 | 全仓 **0 命中**（`grep -rn 'GridRow(\|SideBarContainer\|bindContentCover'` → 空） | 我们平板/全屏浮层需求它覆盖不到，不能拿它当依据 |
| N7 | 每章一套独立 App（各自 `AppScope/entry/hvigor`），工程组织不成体系 | `chapter02..17` 各含完整 `entry`；仅 `chapter12/17` 有子模块 | 我们是单 App 多模块（`entry` + `lib/quickjs` + `cmp`/`kmp`），工程结构不能照它分 |

## 4. 禁止复制（许可证据 + 允许形态）

- **证据**：`curl -s https://gitee.com/api/v5/repos/aqi00/harmony | grep -o '"license":[^,]*'` → **`"license":null`**；仓库根 `ls -a | grep -i 'licen\|copying'` → **无输出**。gitee 项目页 likewise 标注「该仓库未声明开源许可证文件」。
- **后果**：无许可证 = 保留所有权利。任何代码片段（含「就一行」「改写过的」）都不能进 `entry/**`、`cases/**`、`scripts/**`、`docs/**` 正文。本仓上游是 GPL 系（legado），混入无授权代码会污染整条授权链。
- **允许形态**：仅「**链接 + `chapterNN/<路径>:<行>` 行号引用**」写进文档（本页即此形态，无一行代码内联）。
- **禁止形态**：复制 `IDataSource` 包装类、`Navigation` 骨架、阅读器页结构、解析器实现；把它的注释/命名搬进我们代码。

## 5. 对我们视图层 631 文件待重设计的实际影响

读数出处：`docs/facts/conversion-progress.md:49`（**视图 766 文件 / 186,383 行；已同名对应 135 / 50,319；待重设计 631 / 136,064**，树 `42539c3`）。**注**：Lead 口述的「636」与该页实测 631 差 5，按「两个口径不混说」以证据页为准，未在此另造数字。

1. **最贵的一块可能有系统替代（EPUB 渲染）**：`chapter17` 的 114 行 EPUB 页说明「排版引擎由系统提供」，我们却把分页/断行/翻页当作要自研的渲染核心。若 `@kit.ReaderKit` 在本机可用，EPUB 正文这条最贵的重设计可整体绕过；但**它是否可用尚未验证**（见 §7），且 ReaderKit 的能力边界（HTML/CSS 支持度、自定义字体、翻页模式、目录跳转精度）未知。**当前排期不变**，只值一张「1 天可行性探针」卡。
2. **组件写法层面不产生新条目**：`ui-baseline.md:100-114` 已覆盖该书全部有代表性的组件用法，且多出 `GridRow`/`SideBarContainer`/`bindContentCover` 三项（该书 0 命中）。所以 631 个文件的重设计**不需要**为「参考这本书」增加任何工序。
3. **能立刻落地的只有两条纠错，与重设计无关**：①`ImportPlatform.ets:99` 的「SDK 没有 PDFKit」过时注释；②`TocDataSource` 两份重复（`ui/book/toc/TocHierarchy.ets:220` 与 `view/ReaderView.ets:115`）——按 §5.1 合成一份。二者都不该由本次评估直接动手，交 Lead 派卡。

## 6. 未验证项（不得当结论用）

1. **`@kit.ReaderKit` 可用性**：已裁定，见 §6.1（NO-GO，对本仓当前 `runtimeOS` 与验收设备）。
2. **`@kit.PDFKit` 可用性**：同上，见 §6.1（仅 hms 树，运行期同缺）。
3. **该书 Demo 是否能在真机跑通**：未构建（按约束不跑 hvigor），不推断其行为。
4. **`bookParser` 的解析覆盖面**（是否支持未加密 EPUB2/3、CSS 排版、内嵌字体、脚注跳转）：d.ts 只暴露 `getCatalogList/getSpineList/getResourceContent/BookInfo` 等 3 个 `function` 声明，能力边界须实测。
5. **许可状态是时点读数**：若作者后续补 LICENSE，本页结论须重评（无许可证期间依旧禁止复制）。

## 6.1 `@kit.ReaderKit` / `@kit.PDFKit` 可用性裁定（2026-12-03 实测，树 `feat/facts-harmony-ref @ f2a9b1f`）

**裁定：NO-GO（对本仓当前 `runtimeOS: OpenHarmony` 与验收设备 `127.0.0.1:5555`）。** 编译期大概率能过，运行期本机没有 ReaderService 能力；
用它替 `modules/book`（75 文件 / 13,789 行 EPUB 解析）与阅读器视图，产品路径**无点检即无验收**。

1. **SDK 侧归属 = hms 商用树**：`/opt/deveco-sdk/HarmonySDK/26.0.0/hms/ets/kits/@kit.ReaderKit.d.ts`（389 B，头 `@kit ReaderKit`、`@since 5.0.4(16)`，re-export `@hms.core.readerservice.bookParser` 与 `@hms.core.readerservice.readerComponent`）；
   同一文件在 `HarmonySDK/26.0.0/openharmony/ets/kits/` 与 `openharmony-sdk/26.0.0/ets/kits/` **均 No such file**；`@kit.PDFKit` 亦只在 hms 树。
   `hms/ets/api/device-define/api-version/ReaderKit.json` 写 `"OS": "HarmonyOS"`、`syscap: SystemCapability.Reader.ReaderService.BookParser`、`deviceTypes: phone/tablet/2in1`、`isSystemApi: false`。kits 数：hms 56 / openharmony 47。
2. **hms kit 的编译先例存在，但那是编译先例、不是运行先例**：`entry/src/main/ets/help/audio/TtsEnginePort.ets` 引 `@kit.CoreSpeechKit`，该 kit **只在 hms 树**（两棵 openharmony 树 `ls` 均 No such file），而本仓全量构建绿
   → `runtimeOS: OpenHarmony`（`build-profile.json5:9`）**不阻止**解析 hms 树，「ReaderKit 编不过」不成立，问题在运行期。
3. **运行期本机无 ReaderService**：`hdc shell 'hidumper -ls'` 的 43 个 SA 无 readerservice；`hdc shell 'bm dump -a' | grep -iE 'book|read|pdf'` 只命中 `com.huawei.hmos.screenreader`（读屏无障碍，非 ReaderKit）；
   `/system/etc/syscap.json` 192 个组件里 `Reader|BookParser|PDF` 命中 **0**（该文件也不含 `SystemCapability.Image`，故只作旁证、不作唯一判据）。`ls /system/lib64` 与 `sa list` 均 `Permission denied`，运行期 .so 无法直读——三条合起来是「设备未声明该能力」，不等于「已确认库缺失」。
4. **因此不出编译探针**（判据第 4 条：不指向「可能可用」就不造探针、不占构建位）。若将来目标设备改为「真机 HarmonyOS 5.0.4+ 且声明 `SystemCapability.Reader.ReaderService.BookParser`」，
   再按两关走：① 编译探针（`import { bookParser } from '@kit.ReaderKit'` 取一个导出符号，交 Lead 在构建树验）；② 真机点检。两关都过才谈替身。
