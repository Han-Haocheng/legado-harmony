# UI 基线：套模板、少手写、与上游操作习惯一致

> 状态：**口径**（2026-11-30 用户定）。适用于全部前端面（第二层）。
> 一句话：**能用系统组件就别手拼；起手先套模板；操作习惯照上游。**

## 1. 三条硬规则

1. **先套模板，再填内容**：新页面/改页面都从一个已定型的骨架起手（§3），不要在空文件里从 `Column()` 开始堆。
2. **能用标准组件就不手写**：凡系统提供同名能力的（列表、网格、搜索、分段、弹层、下拉刷新、顶栏菜单、图标），一律用系统组件。
   手写版式只允许出现在"系统组件确实不提供"的地方，且必须在文件头写明理由。
3. **操作习惯与上游一致**：点击/长按/滑动/返回/菜单层级/空态文案，按上游 Compose 屏逐条对齐（§5）。

## 2. 判断"手拼"的唯一办法

`Row`/`Column` 本身不违规（布局总要用）。违规的是**用它们重造系统已提供的形态**。自查命令：

```bash
# 该屏有没有用标准列表/网格/搜索/分段/图标
grep -cE '^\s+(List|Grid|Search|Tabs|SegmentButton|SymbolGlyph)\b' <file>
# 缩进 >= 4 层的 Row/Column 嵌套：>3 处基本就是手拼版式
grep -cE '^\s{12,}(Row|Column)\(' <file>
```

**判据**：一个屏里 `List/Grid/Search/Tabs/SegmentButton` 至少命中与其信息结构对应的那几个；`SymbolGlyph` 用于所有图标位；
深嵌套 `Row/Column` 批次为 0（偶发 1–2 处可接受，需在 PORTING.md 注明原因）。

## 3. 骨架模板（起手复制这几个）

### 3.1 一级页面（底部 tab 目的地）
```ets
Navigation(this.pathStack) {
  Tabs({ barPosition: BarPosition.End }) {
    TabContent() { ShelfPage() }.tabBar(this.tabItem(0))
    // …
  }
}
.mode(NavigationMode.Stack)
.hideTitleBar(true)
```
- 底部导航用 `Tabs` + `TabContent`，**不要**手拼底栏 + 自己管切页。
- 顶栏用 `NavDestination.title()` / `Navigation.title()`，`menus()` 放操作项。

### 3.2 内容网格（书架、封面墙）
```ets
Refresh({ refreshing: $$this.refreshing }) {
  Grid() {
    LazyForEach(this.dataSource, (item: Book) => {
      GridItem() { BookCover(item) }
    }, (item: Book) => item.bookUrl)
  }
  .columnsTemplate('1fr 1fr 1fr')
  .columnsGap(12).rowsGap(16)
  .cachedCount(6)
}
.onRefreshing(() => this.reload())
```
- **禁止**用 `Column` + `ForEach` 拼封面墙（丢自适应列数、丢懒加载）。列数按宽度断点切 `columnsTemplate`。
- 数据源用 `LazyForEach` + 稳定 key（`bookUrl`），不要 `ForEach` + index。

### 3.3 内容列表（目录、书源、设置项）
```ets
List() {
  LazyForEach(this.items, (it: Item) => {
    ListItem() { Row() { /* 内容 */ } }.height(56)
  }, (it: Item) => it.key)
}
.divider({ strokeWidth: 0.5 })
```

- **设置族标题栏分工（#435 裁决③，2026-12-16）**：设置子页（无动作槽）＝ `SecondaryPage` 左对齐；带动作槽的设置根/列表页＝ `AppBar` 居中（`ConfigNavScreen` 不判违例）；系统标题栏仅白名单 3 条（`MainNavGraph.routeUsesSystemTitleBar`）。同屏只许一条标题栏：自绘 `SettingsPage`/`SecondaryPage` 的屏不得再进白名单。

### 3.4 分组/筛选条
```ets
SegmentButton({ options: [...], selectedIndex: $$this.selected })
```
- 上游 `FilterChip`/`TabRow` → `SegmentButton` 或 `Tabs({ barMode: BarMode.Scrollable })`；**不要**自己画圆角按钮当 chip。

### 3.5 搜索
```ets
Search({ value: $$this.keyword, placeholder: '搜索书名或作者' })
  .onChange((v: string) => this.onQuery(v))
```
- **不要**用 `TextInput` 手搭搜索框（丢清除按钮、丢键盘行为、丢无障碍）。

### 3.6 图标
```ets
SymbolGlyph($r('sys.symbol.ellipsis')).fontSize(24).fontColor([$r('sys.color.font_primary')])
```
- 所有图标位优先 `SymbolGlyph`（跟随主题/深色模式）；没有对应系统符号时才用自定义图片资源。

### 3.7 弹层
| 上游 | ArkUI |
|---|---|
| `ModalBottomSheet` | `bindSheet` |
| 全屏浮层 | `bindContentCover` |
| `AlertDialog` | `promptAction.showDialog` / `CustomDialogController` |
| 长按菜单 / 更多菜单 | `bindMenu` |
| `Pager` | `Swiper` |

## 4. 组件映射表（Compose → ArkUI）

| 上游 Compose | ArkUI |
|---|---|
| `Scaffold` + `TopAppBar` | `Navigation` + `NavDestination.title()/menus()` |
| 底部导航 | `Tabs` + `TabContent`（`barPosition: End`）|
| `LazyColumn` / `LazyRow` | `List`/`ListItem` + `LazyForEach` |
| `LazyVerticalGrid` | `Grid`/`GridItem` + `LazyForEach` |
| `SearchBar` / `TextField`(搜索) | `Search` |
| `FilterChip` / `TabRow` | `SegmentButton` / `Tabs` |
| `ModalBottomSheet` | `bindSheet` |
| `Dialog` | `promptAction.showDialog` |
| `SwipeToDismiss` | `ListItem.swipeAction` |
| 下拉刷新 | `Refresh` |
| 表格/多列自适应 | `GridRow`/`GridCol` |
| 侧边栏（平板） | `SideBarContainer` |
| 图标 | `SymbolGlyph` |

## 5. 操作习惯对齐（逐屏核对）

每屏在 `PORTING.md` 勾这几项，缺一项不算通过：

- [ ] 点击主目标 → 与上游相同目的地（不是"点了没反应"）
- [ ] 长按 → 上游有长按菜单的，必须有（`bindMenu`/`Menu`）
- [ ] 返回 → 与上游相同层级回退（`Navigation` 的 `NavPathStack`，不自己存栈）
- [ ] 空态 → 文案与上游语义一致，**且给出下一步动作**（如"点右上角导入"）
- [ ] 加载/失败态 → 有对应反馈（不是静默）
- [ ] 触控热区 → 与上游大致一致（图标 ≥ 40vp；整行可点）
- [ ] 刷新 → 与上游相同触发方式（下拉/按钮/自动）

## 5.5 交互行必须用「天然可聚焦组件」承载（2026-12-01 设备实测）

- **结论**：在本 SDK（emulator 7.0.0.107 / API 26）上，`Row` + `.focusable(true)` **不产生 tab 停靠点**。
  设备实测：同一 `SheetPage` 内 `Button` 可停靠，而 9 个 `Row + focusable(true)` 用 TAB×15 一个都进不去；
  `dumpLayout` 的属性表里也没有 `focusable` 字段，无法从组件树证明属性是否生效。
- **规则**：可交互的行/卡片/选项，用以下组件**承载整行**，不要在 `Row`/`Column` 上加 `focusable` 硬凑：
  `Button({ type: ButtonType.Normal, stateEffect: false })`（透明背景 + `padding(0)` 保持视觉）、
  `ListItem`、`MenuItem`。
- **必须同时给** `.accessibilityText(...)`：读屏用户需要读得出这一行是什么。
- **判据（可复算）**：TAB 走查时该行的 `focused=true` 能出现；否则记「不可达」，不许用坐标点击冒充通过。
- 反面证据留档：`docs/facts/device-shelf-check.md` §2（修复前 9 行全不可达的 15 步原始记录）。
- **本轮实例（可核对行号）**：书架排序面板 = `BookshelfScreen.ets` `sortSheet()` `:929` 内 `ForEach(SHELF_SORT_OPTIONS)`（`:932`）**一行一个** `Button({ type: ButtonType.Normal, stateEffect: false })`（`:933`），升序 `:955`、降序 `:976`；底栏每个 tab 同构（`AppBottomBar.ets:77` 整项 Button，`SymbolGlyph` `:79`、文案 `:84`、`accessibilityText` `:104`）。设备读数：T1–T9 逐行命中 9/9（`device-shelf-check.md` §6），修复前 TAB×14 只在本容器与一个 Button 间循环。

## 5.6 颜色与尺寸只走 HosTokens（2026-12-01 定）

- **唯一真源**：`entry/src/main/ets/ui/theme/HosTokens.ets`。页面、组件、新页面只从这里取颜色 / 字号 / 圆角 / 间距；**不在页面里写 `$r('sys.*')` 字面量**（语义名集中一处，改名只动令牌层）。
  - 契约与归属裁定（三套令牌谁读谁不读、新增颜色的唯一路径、例外登记表、门禁接入理由）见 **`docs/ui-token-contract.md`**；本轮起点与终点数字见 `docs/facts/ui-unification.md`。
  - `ColorScheme`（M3 47 角色 + 12 预设）是**数据面**，页面不得 import；`WidgetTheme` 是**适配层**，既有 36 个调用点可用、**不许新增**。
  - 取值必须系统资源（`sys.color.*` / `sys.float.*`）；系统确实没有的登记到契约 §4 例外表（现有 4 条：`theme/**`、漫画半透明白、EYE 眼保护 8 色、详情页封面调色板）。
- **颜色不许写 hex**：`ui/` 下除 `ui/theme/**` 与契约 §4 登记文件外，`'#RRGGBB'`、`'#AARRGGBB'`、`Color.White` 一律违规；透明写 `HosColors.transparent`，遮罩写 `HosColors.mask*`。
- **改 `ui/**` 的提交前跑一次**：`node scripts/check-ui.mjs`。判据 `current[file][metric] <= baseline`（只降不升，新文件按 0 算），机读加 `--json`，收紧基线用 `--emit-baseline > scripts/ui-baseline.json`（脚本自带「拒绝更松」校验；要放宽只能手改基线文件并在提交信息写明理由）。
  - 基线 `scripts/ui-baseline.json`；**不进合并门禁**（`harmony-reach`/`harmony-slice` 不调用它），红了按新增债务处理。
  - 当前读数（2026-12-01T13:28，树 `2c4036e`）：hex **15 值 / 5 行 / 13 种**、字号 131 处、圆角 46 处、间距 178 处、判定 PASS。**「纳入门禁」不等于「已统一」**：字号/圆角尚未归零，仍是基线上限。

## 6. 与数据化断言的关系

界面改造**不能**成为"结果对了但界面没变"的挡箭牌，也不能反过来。判定按 `AGENTS.md` §9 四条原则：
功能点 + 数据断言 + 区域内容断言三者同时成立。改完组件后必须重跑该屏的数据断言，防止改样式改坏逻辑。
