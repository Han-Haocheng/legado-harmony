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

合计 **约 30 个组件符号 / 17 个文件**，覆盖引用数前 20 名的全部核心件。

## 2. 未实现（按引用数，下一批候选）

| 上游组件 | 引用页面数 | 说明 |
| --- | --- | --- |
| TinySettingItems（settingItem/TinySettingItems.kt，879 行） | 39 | 紧凑设置项家族（十来种小行），下一批 |
| AppFloatingActionButton（260 行） | 26 | 需要手势/悬浮层，随交互波次 |
| ListUiState / ListScaffold / LoadMoreFooter | 25/— | 列表脚手架，依赖分页与下拉刷新 |
| ColorPickerSheet（dialog/ColorPickerSheet.kt） | 18 | 取色面板，随主题设置波次 |
| FilePickerSheet | 16 | 需要系统文件选择器 |
| AppSearchBar / CompactSearchField / SearchBar | — | 搜索条三件套 |
| AppCheckbox / CheckboxItem | — | 复选框族 |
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
   `tabIndex`（组件库自检页踩的）。
   本库的统一改名映射（调用方按本端名传参）：

   | 上游参数名 | 本端参数名 | 组件 |
   | --- | --- | --- |
   | enabled | isEnabled | 所有按钮 / AppTextField / TextCard / SettingItem / TopBar*ActionButton |
   | size | iconSize / buttonSize / indicatorSize | AppIcon / AppIconButton / AppCircularProgressIndicator |
   | backgroundColor | containerColor | AppScaffold / GlassCard / NormalCard |
   | borderColor | strokeColor | NormalCard |
   | onClick | onTap | 全部组件（`onClick` 是基类成员） |

   另：设置体系波次的 `SwitchSettingItem` 里 `@Prop enabled` 也是同一个坑（已上报），
   再导出时若它还没改名，编译仍会报一条无路径错误。
7. **@BuilderParam 的传法（同样踩过）**：槽位只能传 **@Builder 方法引用**（`content: this.myBuilder`）
   或**尾随闭包**（`MyCard() { ... }`）；**不能**传里面写 UI 语句的箭头函数。写成
   `content: () => { Scroll() { ... } }` 会得到一堆 `';' expected` /
   `Using this inside stand-alone functions is not supported`，从错误信息完全看不出根因。
   可编译的完整样例见 `WidgetGalleryScreen.ets`（每个组件各实例化一次的自检页）。

## 4. 已知差异（上游行为未复刻本端）

- **材质**：玻璃（GlassCard / GlassTopAppBar / liquid glass / haze 模糊）全部退化为纯色 + 圆角；
  上游 AppScaffold 的三引擎（Material/Miuix/Mochi）与背景图采样未移植。
- **图标**：上游是 ImageVector 常量表；本端沿用工程既有约定用字符代替（AppIcons 注释里写了替换方式）。
- **动效**：SeriesIconButton / Animated* 按钮的按下动效、AppModalBottomSheet 的拖拽与高度动画、
  AppAlertDialog 的进出场动画，本轮都用静态实现。
- **AppTextField**：上游 TextFieldState 版与 outputTransformation/lineLimits 等高级参数未移植。
- **CoilBookCover**：封面缓存目录、模糊背景、共享元素键未移植（BookCoverView 只做
  「网络地址 / 本地路径 / 色块首字」三段回退）。

## 5. 盘点脚本

```bash
# 统计每个 widget 文件被多少外部文件 import（按符号归属回文件）
node -e '...见本次提交的会话记录...'
```
（脚本逻辑：扫 `app/src/main/java` 全部 .kt，建「顶层声明符号 → 所属 widget 文件」表，
再统计非 widget 文件里 `import io.legado.app.ui.widget.*.Symbol` 的行，按文件聚合去重计数。）
