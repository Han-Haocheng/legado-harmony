# 通用组件库移植清单（ui/widget）

上游：`app/src/main/java/io/legado/app/ui/widget/`，**36,895 行 / 约 170 个文件**（UI 层最大隐性成本）。
本端：`harmony/entry/src/main/ets/ui/widget/`，本轮 **16 个组件文件 + 主题令牌 + 自检页**，
约 2,260 行。基线提交 cac41d19d。

## 0. 盘点方法

引用数 = 全工程（`app/src/main/java`，排除 ui/widget 自身）里 **import 了该文件导出符号** 的
非 widget 页面/组件文件数，按符号归属回文件统计。命令见本文件末尾 §5。

## 1. 本轮实现（按引用数排序）

| 上游组件（文件） | 引用页面数 | 本端组件 | 文件 | 状态 |
| --- | --- | --- | --- | --- |
| AppText（text/AppText.kt） | 137 | AppText | components/AppText.ets | ✅ |
| AppModalBottomSheet（modalBottomSheet/AppModalBottomSheet.kt） | 88 | AppModalBottomSheet | components/AppModalBottomSheet.ets | ✅ 浮层版 |
| GlassCard / NormalCard（card/GlassCard.kt） | 82 | GlassCard / NormalCard | components/Cards.ets | ✅ 无玻璃材质 |
| AppAlertDialog（alert/AppAlertDialog.kt） | 77 | AppAlertDialog | components/AppAlertDialog.ets | ✅ 浮层版 |
| AppScaffold（AppScaffold.kt） | 69 | AppScaffold | components/AppScaffold.ets | ✅ 骨架版 |
| TopBarNavigationButton / TopBarActionButton / TopBarTextActionButton（topbar/TopBarButton.kt） | 68 | 同名三个组件 | components/TopBar.ets | ✅ |
| GlassMediumFlexibleTopAppBar（topbar/GlassMediumFlexibleTopAppBar.kt） | 64 | GlassMediumFlexibleTopAppBar | components/TopBar.ets | ✅ 无玻璃 |
| MediumTonalButton（button/series/MediumTonalButton.kt） | 63 | MediumTonalButton | components/Buttons.ets | ✅ |
| RoundDropdownMenuItem（menuItem/RoundDropdownMenuItem.kt） | 57 | RoundDropdownMenuItem / RoundDropdownMenuItemView | components/RoundDropdownMenu.ets | ✅（数据类 + 自绘行） |
| AppTextField（AppTextField.kt） | 56 | AppTextField | components/AppTextField.ets | ✅ 常用参数子集 |
| AppIcons（icon/AppIcons.kt） | 47 | AppIcons（字符图标表） | components/AppIcon.ets | ✅ 字符替身 |
| RoundDropdownMenu（menuItem/RoundDropdownMenu.kt） | 47 | roundMenuElements / roundMenuElement → ArkUI bindMenu | components/RoundDropdownMenu.ets | ✅ 映射到系统菜单 |
| AppIcon（icon/AppIcon.kt） | 41 | AppIcon | components/AppIcon.ets | ✅ |
| SmallPlainButton（button/series/SmallPlainButton.kt） | 33 | SmallPlainButton | components/Buttons.ets | ✅ |
| TextCard（card/TextCard.kt） | 32 | TextCard | components/Cards.ets | ✅ |
| SplicedColumnGroup（SplicedColumnGroup.kt） | 30 | SplicedColumnGroup + SettingItemDivider | components/SplicedColumnGroup.ets | ✅ |
| EmptyMessage（EmptyMessage.kt） | 30 | EmptyMessage | components/EmptyMessage.ets | ✅ |
| ClickableSettingItem（settingItem/ClickableSettingItem.kt） | 28 | **再导出** ui/config 的实现 | components/SettingItems.ets | ✅ 见 §3 |
| AppCircularProgressIndicator（progressIndicator/） | 28 | AppCircularProgressIndicator / AppLinearProgressIndicator / AppContainedLoadingIndicator | components/ProgressIndicators.ets | ✅ |
| CoilBookCover（image/cover/CoilBookCover.kt） | 23 | BookCoverView | components/BookCoverView.ets | ✅ 简化 |
| SmallTonalButton（button/series/SmallTonalButton.kt） | 20 | SmallTonalButton | components/Buttons.ets | ✅ |
| SwitchSettingItem（settingItem/SwitchSettingItem.kt） | 20 | **再导出** ui/config 的实现 | components/SettingItems.ets | ✅ 见 §3 |
| AppTabRow（tabRow/AppTabRow.kt） | 19 | AppTabRow | components/AppTabRow.ets | ✅ |
| SettingItem（settingItem/SettingItem.kt） | — | SettingItem | components/SettingItems.ets | ✅ 补通用行 |
| InputSettingItem（settingItem/InputSettingItem.kt） | — | InputSettingItem | components/SettingItems.ets | ✅ |
| ActionChip（button/ActionChip.kt） | — | ActionChip | components/Buttons.ets | ✅ |
| AppIconButton（button/AppIconButton.kt） | — | AppIconButton | components/Buttons.ets | ✅ |
| MediumPlainButton / MediumOutlinedButton | — | 同名 | components/Buttons.ets | ✅ |
| InfoCard（card/InfoCard.kt） | — | InfoCard | components/Cards.ets | ✅ |
| 设计令牌 LegadoTheme.colorScheme / typography / shape | — | WidgetColors / WidgetTypography / WidgetMetrics | WidgetTheme.ets | ✅ 最小集 |

### 第二批（2026-11-21 追加）

| 上游组件（文件） | 引用页面数 | 本端组件 | 文件 | 状态 |
| --- | --- | --- | --- | --- |
| TinySettingItems（settingItem/TinySettingItems.kt，879 行） | 39 | TinySettingItem / TinyClickableSettingItem / TinySwitchSettingItem / TinyDropdownSettingItem / TinySliderSettingItem / TinyColorSettingItem | components/TinySettingItems.ets | ✅ 6/8（颜色模式与背景图三个未移植，见 §2） |
| AppFloatingActionButton（260 行） | 26 | AppFloatingActionButton | components/AppFloatingActionButton.ets | ✅ 不自带定位 |
| ListUiState / ListScaffold（list/） | 25 / — | ListUiState / SelectableItem / InteractionState / ListScaffold | components/ListScaffold.ets | ⚠ 骨架版，无多选模式（见 §2） |
| LoadMoreFooter（324 行） | — | LoadMoreFooter | components/LoadMoreFooter.ets | ✅ autoLoad 用 onVisibleAreaChange 映射 |
| AppSearchBar / SearchBar / CompactSearchField | — | 同名三个组件 | components/SearchBars.ets | ✅ |
| AppCheckbox / AppTriStateCheckbox / CheckboxItem / CheckboxGroupContainer | — | AppCheckbox（含 indeterminate） / AppCheckboxItem / CheckboxGroupContainer | components/AppCheckbox.ets | ✅ |

### 第三批（批 A + 批 B，2026-11-21 追加）

| 上游组件（文件） | 页面侧调用点 | 本端组件 | 文件 | 状态 |
| --- | --- | --- | --- | --- |
| CompactSwitchSettingItem（settingItem/CompactSettingItems.kt） | 45 | CompactSwitchSettingItem | components/CompactSettingItems.ets | ✅ |
| CompactClickableSettingItem（同上） | 14 | CompactClickableSettingItem | 同上 | ✅ |
| CompactDropdownSettingItem（同上） | 21 | CompactDropdownSettingItem | 同上 | ✅ |
| CompactSliderSettingItem（同上） | 19 | CompactSliderSettingItem（点行展开滑杆） | 同上 | ✅ |
| SectionTitle（components/SectionTitle.kt，23 行） | 45 | SectionTitle | components/SectionBits.ets | ✅ |
| PillDivider（components/divider/PillDivider.kt，59 行） | 19 | PillDivider | 同上 | ✅ |
| MenuItemIcon（menuItem/RoundDropdownMenuItem.kt 内） | 48 | MenuItemIcon | components/RoundDropdownMenu.ets | ✅ |

批 A + 批 B 合计 **约 211 处 / 上游约 470 行**，本端 ~360 行。批 C（SelectionItemCard / AnimatedTextLine /
ConfirmDismissButtonsRow / ToggleChip / SmallOutlinedButton）按 Lead 决定**不排期，页面用到时再做**。

合计 **约 47 个组件符号 / 26 个文件**，覆盖引用数前 20 名的全部核心件 + 列表/搜索/复选/紧凑设置族。

## 1.1 agent-12 普查 top20 对照（2026-11-21）

口径：94 页组件需求普查，未映射组件 267 种 / 1,178 处调用；top20 合计 716 处（60.8%）。

| # | 上游组件 | 频次 | 本端组件 | 状态 |
| --- | --- | --- | --- | --- |
| 1 | SearchableSetting | 165 | SearchableSetting（components/SearchableSetting.ets） | ✅ 本轮新增 |
| 2 | ClickableSettingItem | 105 | 再导出 ui/config 实现 | ✅ 第一批 |
| 3 | SwitchSettingItem | 89 | 再导出 ui/config 实现 | ✅ 第一批 |
| 4 | AppAlertDialog | 69 | AppAlertDialog | ✅ 第一批 |
| 5 | SettingSearchTarget | 42 | SettingSearchTarget | ✅ 本轮新增 |
| 6 | DropdownListSettingItem | 38 | DropdownListSettingItem（components/SettingRows.ets） | ✅ 本轮新增 |
| 7 | AppTextField | 24 | AppTextField | ✅ 第一批 |
| 8 | SliderSettingItem | 24 | SliderSettingItem（components/SettingRows.ets） | ✅ 本轮新增 |
| 9 | AppModalBottomSheet | 20 | AppModalBottomSheet | ✅ 第一批 |
| 10 | FilePickerSheet | 16 | — | ⏸ 跳过（依赖系统文件选择器，等平台能力确认） |
| 11 | EmptyMessage | 14 | EmptyMessage | ✅ 第一批 |
| 12 | TinyClickableSettingItem | 14 | TinyClickableSettingItem | ✅ 第二批 |
| 13 | AnimatedVisibility | 14 | — | ⏸ 跳过（动画件，语义与 ArkUI transition 不同，后置） |
| 14 | SearchableSettingsList | 14 | SearchableSettingsList | ✅ 本轮新增 |
| 15 | SettingItem | 13 | SettingItem | ✅ 第一批 |
| 16 | InputSettingItem | 12 | InputSettingItem | ✅ 第一批 |
| 17 | CustomColorSettingItem | 12 | CustomColorSettingItem（components/SettingRows.ets） | ✅ 本轮新增（上游是页面私有件，这里提升为共享件；取色面板由 ui/theme 波次提供） |
| 18 | GlassCard | 11 | GlassCard | ✅ 第一批 |
| 19 | FastScrollLazyColumn | 10 | — | ⏸ 跳过（性能件，ArkUI List 自带回收） |
| 20 | KnowledgeEditFieldCard | 10 | — | ⏸ 后置（AI 知识域，依赖 BookKnowledge 实体与编辑流程） |

**覆盖率：16/20 个组件、652/716 处 top20 调用点（91%）；占全部未映射调用点 1178 处的 55.3%。**
剩 4 个跳过件里，3 个是能力/平台判断（FilePickerSheet / AnimatedVisibility / FastScrollLazyColumn），
只有 KnowledgeEditFieldCard 是缺件，但它属 AI 知识域的页面组件而非通用控件，建议随 AI 波次做。

## 2. 未实现（按引用数，下一批候选）

| 上游组件 | 引用页面数 | 说明 |
| --- | --- | --- |
| ColorPickerSheet（dialog/ColorPickerSheet.kt） | 18 | **已派给 ui/theme 波次**（`ui/theme/ColorPickerSheet.ets`），本库不重复造，落地后由组件库引用 |
| FilePickerSheet | 16 | 需要系统文件选择器 |
| TinyColorModeSettingItem / TinyClearColorModeSettingItem / TinyBgImageModeSettingItem | — | 依赖取色面板与背景图模式，等 ui/theme 波次 |
| DynamicTopAppBar / SelectionBottomBar / SelectionActions | — | ListScaffold 的多选模式依赖它们，落地后补 |
| TopFloatingStickyItem | — | 吸顶条目，随列表优化补 |
| SeriesIconButton / Animated* 按钮系列 | 91（SeriesIconButton） | 带按下动效的按钮核 |
| GlassSmallTopAppBar / GlassTopAppBar / DynamicTopAppBar | — | 顶栏其余形态 |
| AppFloatingActionButton / SelectionBottomBar / FloatingBottomBar | — | 浮动操作与底部工具条 |
| effect/*（BgEffectPainter 等 7 文件 929 行） | — | 背景特效引擎 |
| heatmap/ privacy/ reader/ player/ importComponents/ | — | 业务域组件，随各自波次 |
| MarkdownBlock / HtmlContent / AnnotatedString 版 AppText | — | 富文本渲染（需 Web/Span 方案） |

## 3. 结构与约定（使用时必读）

1. **主题口径**：所有组件用 `@StorageProp('readTheme')` 跟随 `AppStorage` 里的 ReadTheme，
   颜色/字号统一从 `WidgetTheme.ets` 取。页面上不要再自己写色值；等主题引擎（ui/theme）落地后
   只需替换 `WidgetColors.of()`，组件签名不变。
2. **浮层组件放置**：`AppModalBottomSheet` / `AppAlertDialog` 是页面根 `Stack` 的**最后一个子节点**，
   自身撑满并负责遮罩；`show=false` 时宽高为 0、不拦事件。没有用 bindSheet，理由见各自文件头。
3. **BuilderParam 显式开关**：ArkUI 无法探测 `@BuilderParam` 是否传入，`AppScaffold` 需要调用方
   同时传 `withTopBar/withBottomBar`，`GlassMediumFlexibleTopAppBar` 需要 `showNavigation`。
4. **再导出的两个设置项**：`ClickableSettingItem` / `SwitchSettingItem` 的实现目前在
   `ui/config/components/SettingItems.ets`（设置体系波次的临时版）。组件库用
   `export { ... } from` 再导出，保证「一份实现 + 一个导入路径」。
   ⚠ ArkUI 的 @Component 按名字**全局注册**，同名结构体在别的文件里再定义一次会直接编译失败
   （表现是 `CustomComponent` 基类属性不兼容，很难查）。设置波次把它们搬进本文件时，
   把 export 行换成真实实现即可，**不要在两处同时定义**。
5. **菜单**：ArkUI 有原生 `bindMenu`，不要自绘浮层。用 `roundMenuElements(items)` 把上游
   RoundDropdownMenuItem 列表转成 `MenuElement[]`，挂到锚点组件上。
6. **命名禁区（踩过两次的坑）**：`@Component struct` 的成员名**不能与 ArkUI 组件属性同名**，
   否则报 `Property 'xxx' in type 'Yyy' is not assignable to the same property in base type
   'CustomComponent'`，而且错误在探针报告里**没有文件路径**（只有 message），极难定位。
   已实测撞车过的名字：`enabled` / `size` / `backgroundColor` / `borderColor` / `onClick` /
   `tabIndex` / `id`（SearchableSetting 踩的，最终改名 `settingId`）。
   本库的统一改名映射（调用方按本端名传参）：

   | 上游参数名 | 本端参数名 | 组件 |
   | --- | --- | --- |
   | enabled | isEnabled | 所有按钮 / AppTextField / TextCard / SettingItem / TopBar*ActionButton |
   | size | iconSize / buttonSize / indicatorSize | AppIcon / AppIconButton / AppCircularProgressIndicator |
   | backgroundColor | containerColor | AppScaffold / GlassCard / NormalCard |
   | borderColor | strokeColor | NormalCard |
   | onClick | onTap | 全部组件（`onClick` 是基类成员） |

   另：设置体系波次的 `SwitchSettingItem` 早前也踩过这个坑，W2 已改成 `@Prop switchEnabled`
   （`ui/config/components/SettingItems.ets:288`，注释里写了原因），所以本库的再导出是干净的。
7. **设置搜索定位（SearchableSetting / SettingSearchTarget / SearchableSettingsList）**：
   **索引只有 W2 一套**（`ui/config/search/SettingSpec.ets` + 各屏 `XXX_SETTING_SPECS` +
   `SettingsSearchCatalog`），组件库不建任何索引表、不存标题文案。组件库只提供「跳转后定位」：
   搜索页在 `ConfigNav.push(route)` 之前调 `SettingsSearchJump.request(spec.id)`，目标页把设置行包进
   `SearchableSetting({ settingId: spec.id })`，命中即闪 1.2s（对齐上游 keyframes）并回调 `onLocated`。
   ArkUI 没有 BringIntoViewRequester 等价物，所以「滚动到该行」由页面用 `onLocated` + 自己的
   `Scroller` 完成，组件只负责高亮与语义。
8. **文本入参统一用 ResourceStr（字符串资源波次后）**：组件库所有展示型文本参数都是
   `ResourceStr`（= string | Resource），调用方可以直接 `title: $r('app.string.xxx')`，不需要查表也不需要
   预先把资源解析成字符串（agent-12 的 4,255 条资源 key 与上游 `R.string.*` 恒等映射）。
   配套工具在 `ui/widget/WidgetText.ets`：`hasText(v)` 非空判断、`a11yText(a, b)` 无障碍拼接、
   `prefixed(p, v)` 前缀拼接。
   **例外**：ArkUI 的 `accessibilityText()` 只接受 `string`，所以无障碍描述类的参数（description /
   clearDescription / locatedDescription / navigationDescription）仍是 `string`；要本地化就用 `a11yText()` 组装。
9. **相对导入深度**：`ui/widget/components/X.ets` → 公共模块是三个点
   （`../../../common/Constants`、`../../../utils/AppLog`），到 `ui/config` 是 `../../config/...`。
   反过来从 `ui/config/search/` 引组件库是 `../../widget/components/...`（两个点）。
   本轮给 agent-3 的接入说明里我写成三个点被它当场纠正过，别再写错。
10. **@BuilderParam 的传法（同样踩过）**：槽位只能传 **@Builder 方法引用**（`content: this.myBuilder`）
   或**尾随闭包**（`MyCard() { ... }`）；**不能**传里面写 UI 语句的箭头函数。写成
   `content: () => { Scroll() { ... } }` 会得到一堆 `';' expected` /
   `Using this inside stand-alone functions is not supported`，从错误信息完全看不出根因。
   可编译的完整样例见 `WidgetGalleryScreen.ets`（每个组件各实例化一次的自检页）。

## 4. 已知差异（上游行为未复刻本端）

- **材质**：玻璃（GlassCard / GlassTopAppBar / liquid glass / haze 模糊）全部退化为纯色 + 圆角；
  上游 AppScaffold 的三引擎（Material/Miuix/Mochi）与背景图采样未移植。
- **图标**：上游是 ImageVector 常量表；本端沿用工程既有约定用字符代替（AppIcons 注释里写了替换方式）。
- **底部导航图标（AppBottomBar）**：**本 SDK（26.0.0）没有 rss / feed 图标** —— `sysResource.js` symbol 段
  3382–7410 行内 grep `rss` / `feed` 均命中 0，「订阅」页签改用 `sys.symbol.dot_radiowaves_left_and_right`
  代替上游的 `RssFeed`；`bookshelf` 与它都没有 `_fill` 实心变体（只有 `bookshelf_badge_*_fill`），
  这两个页签的选中态只靠主题色（`HosColors.emphasize`）区分，其余三个用 `house_fill` / `discover_fill` /
  `person_fill` 实心变体。
- **动效**：SeriesIconButton / Animated* 按钮的按下动效、AppModalBottomSheet 的拖拽与高度动画、
  AppAlertDialog 的进出场动画，本轮都用静态实现。
- **AppTextField**：上游 TextFieldState 版与 outputTransformation/lineLimits 等高级参数未移植。
- **CoilBookCover**：封面缓存目录、模糊背景、共享元素键未移植（BookCoverView 只做
  「网络地址 / 本地路径 / 色块首字」三段回退）。
- **ListScaffold**：多选模式（选择态标题、底部选择条、批量动作）未移植；当前只提供
  「顶栏 + 内容 + 底部」的列表骨架。
- **LoadMoreFooter**：上游 autoLoad 是 LaunchedEffect 幂等触发，本端用
  onVisibleAreaChange([0,1]) 近似；两者在「首屏不足一屏」时行为一致，快速来回滑动时本端可能多触发一次，
  调用方需自己按 isLoading 去重（上游同样要求调用方去重）。

## 5. 盘点脚本

```bash
# 统计每个 widget 文件被多少外部文件 import（按符号归属回文件）
node -e '...见本次提交的会话记录...'
```
（脚本逻辑：扫 `app/src/main/java` 全部 .kt，建「顶层声明符号 → 所属 widget 文件」表，
再统计非 widget 文件里 `import io.legado.app.ui.widget.*.Symbol` 的行，按文件聚合去重计数。）
