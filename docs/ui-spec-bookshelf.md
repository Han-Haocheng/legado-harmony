# 书架页界面规格（ui-spec-bookshelf）

> **口径（2026-12-01 用户定）**：视觉走 **鸿蒙原生风格**（HDS / 系统组件默认样式），**不逐套复刻**
> 上游 MD3 / Miuix / Mochi 的视觉；但**功能位置与操作习惯必须与上游对齐**。
> 因此本文分两部分：**A 部分 = 与风格无关的骨架规格（施工依据）**，**B 部分 = 三套风格的差异摘要（只作背景知会）**。
>
> **上游基线**：`/mnt/d/Project/legado-with-MD3`（只读 pin）。下文所有 `文件:行号` 的行号都是该 pin 下的行号，
> 路径前缀统一省略为 `app/src/main/java/io/legado/app/`；本端路径前缀为
> `entry/src/main/ets/`（工作树 `.dsh-ops/worktrees/m1int`）。
>
> **本文只读盘点，未改任何代码。** 找不到的项一律写「上游无此项」，不用常见做法猜。

---

## 0. 结论速览（施工前先看这 6 条）

| # | 结论 | 证据 |
| --- | --- | --- |
| 1 | 分组切换器在**顶栏内部**（TopAppBar 的 bottomContent），**左对齐、纯文字、可横向滚动、标签只写分组名不带数量** | `ui/main/bookshelf/BookshelfScreen.kt:784-919`、`ui/widget/components/tabRow/AppTabRow.kt:41-58` |
| 2 | 顶栏常态只有 **1 个搜索图标 + 1 个「更多」⋮**；搜索图标**默认点=进全局搜索页，长按=展开内联筛选条** | `BookshelfScreen.kt:1373-1381`、`BookshelfScreen.kt:570-583`、`domain/model/settings/BookshelfSettings.kt:58` |
| 3 | **编辑模式的 6 个批量操作在顶栏**（全选/反选/下载/移入分组/私密/删除），顶栏左侧变 ✕；另有**顶部居中浮动摘要卡**（已选N本·共M本 + 分组名） | `BookshelfScreen.kt:611-682`、`BookshelfScreen.kt:1199-1306` |
| 4 | **点击书卡 = 直接进阅读器**（视频/音频/漫画各有专属页），**长按 = 书籍详情页**；不是「点=详情」 | `MainNavGraph.kt:559-586`、`MainScreen.kt:638-647`、`BookshelfScreen.kt:1862-1883` |
| 5 | 书卡：封面 **5:7**、圆角 4dp、内边距 4dp；书名在**封面下方、居中、默认 2 行**；未读角标 / 更新圆点 / 左下角类型标签 | `ui/main/bookshelf/BookItem.kt:282-292`、`BookItem.kt:139-150`、`BookItem.kt:806-808` |
| 6 | 本端当前把「编辑模式」做在**底部一行**、且**没有进入编辑模式的入口**；点击书卡进的是**详情页** | `BookshelfScreen.ets:664-713`、`BookshelfScreen.ets:162`、`ui/main/bookshelf/PORTING.md:111` |

---

## A 部分：与风格无关的骨架规格

### A1 页面区块顺序（从上到下）

书架页是外壳（底栏导航）里的一个目的地，**书架页本身不含底栏**：

```
[外壳] 底栏导航（书架是其中一个 tab）
└─ [书架页] AppScaffold
   ├─ topBar  ── TopAppBar
   │   ├─ ① 导航位（仅编辑态：✕ 退出编辑）
   │   ├─ ② 标题（+ 副标题）
   │   ├─ ③ 动作区（搜索图标 → 其余动作图标）
   │   └─ ④ bottomContent（顶栏下沿，两行，按需出现）
   │        ├─ 4a 搜索框（仅"搜索模式"时展开）
   │        └─ 4b 分组切换条（仅分组样式=标签 时出现）
   ├─ content ── 内容区
   │   ├─ 空态（三种之一）
   │   └─ 网格 / 列表（每分组一页，可左右滑切换）
   ├─ [编辑态浮层] 顶部居中浮动摘要卡（仅编辑态）
   └─ [弹层] 排序 / 分组 / 导入导出 / 配置等（覆盖在页面之上）
```

| 区块 | 职责 | 证据 |
| --- | --- | --- |
| 外壳底栏 | 书架是 5 个主目的地之一；重复点「书架」tab 触发列表滚回顶部 | `MainScreen.kt:628-634`、`domain/model/settings/AppShellSettings.kt:21` |
| ①导航位 | 常态无返回键；编辑态变 ✕（取消选择） | `BookshelfScreen.kt:1355-1363` |
| ②标题 | 常态显示 `uiState.title`（书架 / 分组名，可带更新数 "(N)"），加载中显示「加载中…」；编辑态标题回退为「书架」+ 副标题「已选X本 · 共Y本」 | `BookshelfScreen.kt:1364-1370`、`BookshelfViewModel.kt:921-947`、`BookshelfViewModel.kt:676-690` |
| ③动作区 | 见 A2 | `BookshelfScreen.kt:1372-1381` |
| ④bottomContent | 搜索框在分组条**上方**，二者都在顶栏下沿 | `BookshelfScreen.kt:1382-1406`、`BookshelfScreen.kt:784-919` |
| 内容区 | 按分组分页（HorizontalPager），每页一个网格 | `BookshelfScreen.kt:1106-1117` |
| 浮动摘要卡 | 编辑态时叠在内容区顶部居中，不占布局 | `BookshelfScreen.kt:1199-1206` |

> 内容区底部预留：`useRaisedBottomInset` 为真时底部 120dp，否则 8dp，取二者与 `LocalBottomOverlayPadding` 的较大值（`BookshelfScreen.kt:1781-1786`）。

### A2 顶栏结构（三种状态）

**常态（非编辑、非搜索）——从左到右：**

| 位置 | 元素 | 行为 | 证据 |
| --- | --- | --- | --- |
| 左 | 无导航图标 | — | `BookshelfScreen.kt:1355-1363` |
| 中 | 标题「书架」/ 分组名 | 滚动时收起（可伸缩大标题，M3 MediumFlexibleTopAppBar） | `BookshelfScreen.kt:1364-1370`、`GlassMediumFlexibleTopAppBar.kt:14,46` |
| 右 1 | **搜索图标** | 默认：点击→进全局搜索页；长按→展开内联筛选条（反之亦然，由设置决定） | `BookshelfScreen.kt:1373-1379`、`BookshelfScreen.kt:570-583` |
| 右 2 | **⋮ 更多** | 弹下拉菜单（10 项，见 A7） | `BookshelfScreen.kt:684-782` |

**搜索态（`isSearch`）——顶栏下沿多出一行搜索框：**

- 搜索框整行出现在**分组条之上**、顶栏内部（`BookshelfScreen.kt:1383-1404`）。
- 有输入时右侧出现清除按钮（`BookshelfScreen.kt:1393-1402`）。
- 搜索是**就地过滤当前书架**；「全局搜索」是搜索框提交（回车）后才跳转（`BookshelfScreen.kt:603-607`、`BookshelfScreen.kt:1680-1691`）。

**编辑态——顶栏完全换一套：**

| 位置 | 元素 | 证据 |
| --- | --- | --- |
| 左 | ✕（退出编辑） | `BookshelfScreen.kt:1355-1363` |
| 中 | 标题「书架」+ 副标题「已选X本 · 共Y本」 | `BookshelfViewModel.kt:942-947`、`BookshelfViewModel.kt:676-690` |
| 右（6 个，按序） | 全选 · 反选 · 下载 · 移入分组 · 私密 · 删除 | `BookshelfScreen.kt:611-682` |

- 「私密」图标只在**已设置本地密码**时出现（`BookshelfScreen.kt:647`），且图标随选中项是否已私密在"标记/取消标记"间切换（`BookshelfScreen.kt:648-669`）。
- 未选中任何书时，下载/移入分组/私密/删除点了不动作（`BookshelfScreen.kt:628-681` 的 `isNotEmpty()` 判空）。
- 编辑态下**分组条仍显示**（分组条只受 `bookGroupStyle` 控制，`BookshelfScreen.kt:785`）。
- 返回键：有选中先清空选中，再按一次才退出编辑（`BookshelfScreen.kt:503-509`）。

### A3 分组切换器

| 项 | 规格 | 证据 |
| --- | --- | --- |
| 位置 | 顶栏 bottomContent 的第二行，**搜索框之下、内容区之上** | `BookshelfScreen.kt:784-919` |
| 出现条件 | 仅「分组样式 = 标签」时出现（默认即标签） | `BookshelfScreen.kt:785`、`BookshelfSettings.kt:6` |
| 排列 | **左对齐、纯文字、可横向滚动**；选中项用主色文字，未选中用次要文字色 | `AppTabRow.kt:41-58`、`AppTabRow.kt:85-98` |
| 标签内容 | **只有分组名**，不带书籍数量 | `BookshelfScreen.kt:794-796` |
| 点击 | 切到该分组（分页动画滚动） | `BookshelfScreen.kt:801-803` |
| 左右滑 | 内容区是 HorizontalPager，滑动即切分组，落定后回写选中分组 | `BookshelfScreen.kt:1106`、`BookshelfScreen.kt:432-444` |
| 右侧展开按钮 | **默认不显示**（`shouldShowExpandButton` 默认 false）；开启后在分组条右端出现一个列表图标，点开是分组下拉菜单（分组名 + 当前项打勾；搜索态下追加「全部/隐藏」分组） | `BookshelfScreen.kt:807-822`、`BookshelfScreen.kt:823-914`、`BookshelfSettings.kt:25` |
| 高度 | 上游未显式设高，用 Material3 TabRow 默认高度 | `AppTabRow.kt:43-58`（无 `.height()`） |

> 分组样式共 3 档：标签 / 隐藏标签 / 文件夹（`res/values-zh-rCN/arrays.xml:25-29`）。
> 选「隐藏标签」或「文件夹」时**分组条不出现**，分组入口改为标题/文件夹页（`BookshelfScreen.kt:785`、`BookshelfViewModel.kt:930-941`）。

### A4 内容区与书卡

| 项 | 规格 | 证据 |
| --- | --- | --- |
| 布局形态 | 网格 / 列表，按横竖屏各取一套设置 | `BookshelfScreen.kt:1708-1724` |
| 网格列数 | 默认**竖屏 3 列、横屏 7 列**；关掉「固定列数」后改为按封面宽度自适应（最小单元格宽 = 封面宽 + 8dp） | `BookshelfSettings.kt:27-30`、`BookshelfScreen.kt:1726-1730` |
| 网格间距 | 行间距 8dp、列间距 8dp（列表模式列间距也是 8dp，行间距 0） | `BookshelfScreen.kt:1789-1790` |
| 内容区左右留白 | 8dp | `BookshelfScreen.kt:1785` |
| 封面比例 | **5 : 7** | `BookItem.kt:286` |
| 封面圆角 | 4dp（卡片外层同为 4dp） | `BookItem.kt:288`、`BookItem.kt:99` |
| 封面内边距 | 4dp | `BookItem.kt:284` |
| 封面阴影 | 默认关闭，开启时 4dp | `BookItem.kt:287`、`BookshelfSettings.kt:47` |
| 书名位置 | 封面**下方**、居中、默认 **2 行**、超长省略 | `BookItem.kt:139-150`、`BookshelfSettings.kt:45-46` |
| 另一种网格样式 | 书名压在封面底部（黑色渐变遮罩 + 白字），固定 2 行 | `BookItem.kt:114-137` |
| 封面上的角标 | 右上未读数（网格模式）、更新小圆点、左下角类型/来源标签 | `BookItem.kt:806-808` |
| 选中态 | 卡片背景变 secondaryContainer | `BookItem.kt:100` |
| 列表项 | 卡片圆角 8dp、封面宽 84dp、标题 titleMedium、副标题 bodySmall、简介 labelSmall、项间 0.5dp 分隔线（可关） | `BookItem.kt:191-273`、`BookshelfSettings.kt:52` |

### A5 编辑态浮动摘要卡

| 项 | 规格 | 证据 |
| --- | --- | --- |
| 位置 | 内容区顶部居中，叠在网格之上（不占布局空间），距顶栏 6dp | `BookshelfScreen.kt:1199-1203` |
| 内容（从左到右） | ✕ 关闭按钮 · 「已选N本 · 共M本」 · 分组名（胶囊，可点，点开分组菜单） | `BookshelfScreen.kt:1212-1262` |
| 分组名胶囊 | 仅当分组样式 ≠ 标签时显示 | `BookshelfScreen.kt:1246`、`BookshelfScreen.kt:552` |
| 关闭 | 退出编辑模式 | `BookshelfScreen.kt:1226` |

### A6 空态（三种，文案不同）

| 场景 | 文案 | 是否有按钮 | 证据 |
| --- | --- | --- | --- |
| 一个分组都没有 | 书架还空着，先去搜索书籍或从发现里添加吧！ | 无 | `BookshelfScreen.kt:972-983`、`strings.xml:95` |
| 当前分组为空 | 同上 | 无 | `BookshelfScreen.kt:1692-1701` |
| 搜索无结果 | 没有书籍，尝试全局搜索 | **有**：全局搜索 | `BookshelfScreen.kt:1680-1691`、`strings.xml:2119-2120` |

空态版式：一张随机颜文字（可点换一张，32sp）+ 文案（居中，最多 2 行，最大宽 240dp）+ 可选按钮（`ui/widget/components/EmptyMessage.kt:49-93`）。

### A7 文案（中文原文逐字）

**顶栏「更多」菜单（自上而下，11 项）** — `BookshelfScreen.kt:695-779`：

| 序 | 文案 | 资源 | 动作 |
| --- | --- | --- | --- |
| 1 | 远程书籍 | `strings.xml:1390` | 跳远程导入页 |
| 2 | 添加本地 | `strings.xml:106` | 跳本地导入页 |
| 3 | 更新目录 | `strings.xml:524` | 批量更新目录 |
| 4 | 布局设置 | `strings.xml:2096` | 弹布局配置弹层 |
| 5 | 分组管理 | `strings.xml:806` | 弹分组管理弹层 |
| 6 | 添加网址 | `strings.xml:257` | 弹添加网址对话框 |
| 7 | 选择模式 | `strings.xml:2649` | **进入编辑模式** |
| 8 | 书架管理 | `strings.xml:419` | 跳书架管理页（带当前分组 id） |
| 9 | 导出书单 | `strings.xml:1167` | 弹导出弹层 |
| 10 | 导入书单 | `strings.xml:1168` | 弹导入弹层 |
| 11 | 日志 | `strings.xml:881` | 弹日志弹层 |

> 菜单项均为 `RoundDropdownMenuItem`，带前置图标；顺序即上表顺序（`BookshelfScreen.kt:695-779`）。

**其余界面文案：**

| 位置 | 文案 | 证据 |
| --- | --- | --- |
| 顶栏标题 | 书架 | `strings.xml:82` |
| 加载中标题 | 加载中… | `strings.xml:369` |
| 搜索框 | （无占位文案，仅图标） | `BookshelfScreen.kt:1389-1403` |
| 搜索图标无障碍文案 | 搜索 / 筛选书架 | `strings.xml:126`、`strings.xml:2679` |
| 更多图标 | 更多菜单 | `strings.xml:972` |
| 编辑态副标题 | 已选%1$d本 · 共%1$d本（模板 `%1$s · %2$s`） | `strings.xml:2116-2118` |
| 全选 / 反选 | 全选 / 反选 | `strings.xml:311`、`strings.xml:518` |
| 下载 / 移入分组 / 删除 | 下载 / 移入分组 / 删除选中 | `strings.xml:97`、`strings.xml:812`、`strings.xml:2645` |
| 私密 | 标记为私密 / 取消私密标记 | `strings.xml:1568-1569` |
| 退出编辑 | 取消选择 | `strings.xml:2013` |
| 浮动摘要关闭 | 关闭 | `strings.xml:1148` |
| 分组下拉的「全部/隐藏」分节标题 | 全部 / 隐藏 | `strings.xml:90`、`strings.xml:1216` |
| 分组书籍数（文件夹模式） | %1$d 本 | `strings.xml:472` |
| 私密解锁框 | 私密内容 / 验证后继续 / 使用密码 | `strings.xml:1553-1555` |
| 上传成功提示 | 上传成功: %s（动作：复制链接） | `BookshelfScreen.kt:360-363` |

> 注：`strings.xml` 均指 `res/values-zh-rCN/strings.xml`。

### A8 交互流程

| 触发 | 结果 | 证据 |
| --- | --- | --- |
| 点击书卡 | 编辑态→切换选中；锁定态→先验证；否则→**直接进阅读器**（视频→播放页 / 音频→播放页 / 漫画→漫画阅读 / 其它→阅读页） | `BookshelfScreen.kt:1862-1868`、`MainNavGraph.kt:559-586` |
| 长按书卡 | 编辑态→切换选中；手动排序+编辑态→长按拖动重排；否则→**书籍详情页** | `BookshelfScreen.kt:1871-1883`、`MainScreen.kt:638-647` |
| 点搜索图标 | 默认→进全局搜索页；长按→展开内联筛选条（可在设置里对调） | `BookshelfScreen.kt:570-583`、`BookshelfSettings.kt:58` |
| 点「更多」 | 弹 11 项菜单 | `BookshelfScreen.kt:684-782` |
| 点「选择模式」 | 进入编辑模式（顶栏换成 6 图标 + 浮动摘要卡） | `BookshelfScreen.kt:737-744` |
| 切分组 | 点分组标签或左右滑内容区 | `BookshelfScreen.kt:801-803`、`BookshelfScreen.kt:432-444` |
| 下拉刷新 | 按分组开关决定是否允许；**编辑态禁用** | `BookshelfScreen.kt:931-940` |
| 重复点底栏「书架」 | 列表滚回顶部 | `MainScreen.kt:629-634`、`BookshelfScreen.kt:470-483` |
| 返回键 | 编辑态：先清选中再退出；文件夹样式下：返回文件夹根 | `BookshelfScreen.kt:503-509`、`BookshelfScreen.kt:513-523` |

### A9 「功能位置」vs「视觉风格」判定

| 事项 | 归类 | 说明 |
| --- | --- | --- |
| 分组条在顶栏下沿、搜索框之下、左对齐可横滑 | **功能位置（必须对齐）** | `BookshelfScreen.kt:784-919` |
| 分组标签只写分组名、不写数量 | **功能位置（必须对齐）** | `BookshelfScreen.kt:794-796` |
| 顶栏常态只有「搜索 + 更多」两个图标 | **功能位置（必须对齐）** | `BookshelfScreen.kt:1372-1381` |
| 搜索框就地展开在顶栏内（不是独立页面、不挤走标题） | **功能位置（必须对齐）** | `BookshelfScreen.kt:1383-1404` |
| 编辑态批量操作在**顶栏**、退出按钮在**左侧** | **功能位置（必须对齐）** | `BookshelfScreen.kt:611-682` |
| 编辑态有顶部居中浮动摘要卡 | **功能位置（必须对齐）** | `BookshelfScreen.kt:1199-1306` |
| 点击=阅读器、长按=详情页 | **功能位置（必须对齐）** | `BookshelfScreen.kt:1862-1883` |
| 封面 5:7、书名在封面下方居中 2 行 | **功能位置（信息结构，必须对齐）** | `BookItem.kt:286`、`BookItem.kt:139-150` |
| 是 Material3 TabRow 还是鸿蒙胶囊/下划线指示器 | **视觉风格（可换）** | `AppTabRow.kt:41-58` vs 本端 `Tabs` |
| 顶栏是否可伸缩/毛玻璃/tonal elevation | **视觉风格（可换）** | `GlassMediumFlexibleTopAppBar.kt:72-105` |
| 圆角 4dp / 阴影 4dp / 具体色值 | **视觉风格（可换，但 5:7 与"书名在下方"要保留）** | `BookItem.kt:282-292` |
| 颜文字空态、随机表情 | **视觉风格（可换）** | `EmptyMessage.kt:40-74` |

---

## B 部分：三套风格差异摘要（**不复刻**，仅作背景）

### B1 定义位置与切换入口

| 项 | 结论 | 证据 |
| --- | --- | --- |
| 枚举 | `ComposeEngine { Material, Miuix, Mochi }` | `ui/theme/ComposeEngine.kt:4-8` |
| 解析 | 字符串 `material/miuix/mochi` → 枚举，未知回落 Material | `ui/theme/ThemeResolver.kt:98-104` |
| 持久化 | 设置项键 `PreferKey.composeEngine`，**默认 `"material"`** | `data/repository/FeatureSettingsRepositories.kt:289`、`data/repository/ThemePackageSettingsRepository.kt:14` |
| 切换入口 | 设置 → 主题 → **「主题风格」下拉**（三个选项：Material Design / Miuix / Mochi） | `ui/config/themeConfig/ThemeConfigScreen.kt:285-297`、`res/values-zh-rCN/arrays.xml:197-201`、`res/values/array_values.xml:118-122` |
| 主题包装 | 三套分别包 `MaterialThemeWrapper` / `MiuixThemeWrapper` / `ProvideMochiTheme` | `ui/theme/AppTheme.kt:182-216` |

### B2 结论：**结构共用、令牌与少量组件分叉**

- 书架页本体（`BookshelfScreen.kt` 1,889 行）**不按引擎写三套结构**，全文件只有 1 处按引擎取值（Miuix 左右留白 12dp，其余 16dp，`BookshelfScreen.kt:1739-1741`）。
- 分叉发生在**共享组件内部**：顶栏（Mochi 走 `AppMochiTitleBar`、Miuix 走 `MiuixTopAppBar`，`GlassMediumFlexibleTopAppBar.kt:60-69 / 117-128`）、分组条（Miuix 用 `TabRowWithContour`，其余用 `PrimaryScrollableTabRow`，`AppTabRow.kt:28-75`）、配色/字体（各主题 wrapper）。
- 因此：**位置与交互三套完全一致**，差异只在视觉令牌 + 上述两三个组件。

### B3 最关键的 4 条视觉差异（知道"上游用户习惯看到什么"即可）

1. **Miuix 的分组条是"带轮廓的胶囊式 TabRow"**，上下各留 4dp，不是 MD3 的下划线指示器（`AppTabRow.kt:29-39`）。
2. **Miuix 书架左右留白更窄**：12dp vs 16dp（`BookshelfScreen.kt:1739-1741`）。
3. **Mochi 顶栏换成 iOS 风格标题栏**，并叠 iOS 材质（玻璃/模糊，受系统版本与设置开关控制）（`GlassMediumFlexibleTopAppBar.kt:60-69`、`MochiTheme.kt:36-51`）。
4. **Material 顶栏有随滚动变化的容器色（tonal/可伸缩）**，Miuix 顶栏走毛玻璃（`GlassMediumFlexibleTopAppBar.kt:90-105`）。

---

## C 部分：上游 vs 本端现状对照表

本端文件：`entry/src/main/ets/ui/main/bookshelf/BookshelfScreen.ets`（763 行）、`.../BookItem.ets`（146 行）。

| # | 元素 | 上游 | 本端 | 判定 | 差在哪 |
| --- | --- | --- | --- | --- | --- |
| 1 | 顶栏标题 | 动态（分组名 / 书架 / 带更新数），编辑态回退「书架」 | 固定 `'书架'`（`BookshelfScreen.ets:737`） | **不一致** | 缺动态标题与副标题 |
| 2 | 顶栏图标 | 搜索 + ⋮（2 个） | 搜索 + 导入 + ⋮（3 个）（`:246-348`） | **不一致** | 上游「导入本地」在 ⋮ 菜单里，不在顶栏 |
| 3 | 搜索图标行为 | 点击=全局搜索页，长按=内联筛选（可对调） | 点击=切换内联搜索（`:253-258`），无长按；另在菜单里放了一项「搜索书架」跳页（`:276-280`） | **不一致** | 缺长按双行为，语义被拆到两处 |
| 4 | 搜索框位置 | 顶栏 bottomContent 内、分组条之上 | Column 顶部、Tabs 之上（`:718-728`） | **部分一致** | 相对顺序对；宿主是内容区而非顶栏，且会挤走分组条 |
| 5 | 分组条形态 | 左对齐纯文字、可横滑、**无数量** | `Tabs` + `SubTabBarStyle`，`barHeight(48)`，**标签带数量**（`:489-506`） | **不一致** | 指示器样式 + 数量后缀 |
| 6 | 分组条位置 | 顶栏下沿 | Navigation 内容区第一行（`:729`） | **一致** | — |
| 7 | 分组展开按钮 | 可配置的右侧列表图标 + 分组下拉（`BookshelfScreen.kt:807-822`） | 无 | **缺失** | 分组多于屏宽时只能横滑 |
| 8 | 更多菜单项 | 11 项（远程/本地/更新目录/布局/分组管理/添加网址/选择模式/书架管理/导出/导入/日志） | 12 项（`:274-347`） | **不一致** | 本端多出 8 项：搜索书架、新建分组、备份与恢复、替换净化、TXT 分章规则、搜书、书源管理、Web 服务；本端把上游「布局设置」拆成「排序方式」+「切换布局」；缺：远程书籍、更新目录、分组管理、添加网址、选择模式、导出书单、导入书单、日志 |
| 9 | 编辑模式入口 | ⋮ → 选择模式（`BookshelfScreen.kt:737-744`） | **无入口**（`editBar` 存在但全文件无 `TOGGLE_EDIT_MODE` 派发） | **缺失** | 编辑态实际不可达 |
| 10 | 编辑态操作位置 | **顶栏** 6 图标 + 左侧 ✕ | **底部一行**按钮（`:664-713`） | **不一致** | 位置整体从顶栏挪到了底栏 |
| 11 | 编辑态摘要 | 顶部居中浮动卡「已选N本 · 共M本 + 分组名」（`BookshelfScreen.kt:1199-1306`） | 底栏内联「已选 N」（`:683`） | **不一致** | 缺浮动卡与分组名胶囊 |
| 12 | 点击书卡 | 进阅读器（`MainNavGraph.kt:559-586`） | 进详情页（`:162`，`PORTING.md:111` 写明 → `ROUTE_BOOK_INFO`） | **不一致** | 主操作路径不同（关键交互差异） |
| 13 | 长按书卡 | 进详情页（`BookshelfScreen.kt:1871-1883`） | 弹菜单（详情/移到分组/删除）（`:357-378`） | **不一致** | 上游长按无菜单 |
| 14 | 下拉刷新 | 有，按分组开关，编辑态禁用（`BookshelfScreen.kt:931-940`） | 有（`:461-484`），未按分组开关、编辑态未禁用 | **部分一致** | 开关与禁用逻辑缺失 |
| 15 | 空态文案 | 「书架还空着，先去搜索书籍或从发现里添加吧！」/「没有书籍，尝试全局搜索」 | 「书架还是空的，点右上角导入本地书籍」等 3 种（`:462-472`） | **不一致** | 文案与按钮不对应 |
| 16 | 封面比例 | 5:7（`BookItem.kt:286`） | `aspectRatio(0.72)`（`BookItem.ets:76`） | **不一致** | 0.72 ≈ 5:6.94，实际比上游更方 |
| 17 | 书名行数 | 默认 2 行、可配（`BookItem.kt:88,143`） | `maxLines(1)`（`BookItem.ets:78`） | **不一致** | 长书名被单行截断 |
| 18 | 书名对齐 | 居中（`BookItem.kt:145`） | `HorizontalAlign.Start`（`BookItem.ets:86`） | **不一致** | 左对齐 vs 居中 |
| 19 | 网格间距 | 8dp / 8dp（`BookshelfScreen.kt:1789-1790`） | `columnsGap(12)` / `rowsGap(16)`（`:434-435`） | **不一致** | 间距偏大 |
| 20 | 内容区左右留白 | 8dp（`BookshelfScreen.kt:1785`） | 16dp（`:437`） | **不一致** | 偏宽 |
| 21 | 列数策略 | 固定列数（默认 3 竖 / 7 横）或按封面宽自适应 | 固定 3/4/5 按宽度断点（`:143-153`） | **不一致** | 上游横屏 7 列，本端最多 5 |
| 22 | 书卡信息 | 未读角标 / 更新圆点 / 左下类型标签 / 列表副标题（`BookItem.kt:806-808`） | 书名 + 一行章节（`BookItem.ets:78-83`） | **缺失** | 角标与类型标签未实现 |
| 23 | 分组样式 3 档 | 标签 / 隐藏标签 / 文件夹（`arrays.xml:25-29`） | 只有标签 | **缺失** | 文件夹模式未实现 |
| 24 | 排序/布局入口 | ⋮ 菜单内（`BookshelfScreen.kt:713-720`） | ⋮ 菜单内（`:293-304`） | **一致** | — |
| 25 | 书架管理入口 | ⋮ 菜单内，带当前分组 id（`BookshelfScreen.kt:745-755`） | ⋮ 菜单内，带当前分组 id（`:305-310`） | **一致** | — |
| 26 | 重复点底栏滚到顶 | 有（`MainScreen.kt:629-634`） | 未接线：宿主明确留空（`ui/main/MainScreen.ets:94-101`）；VM 会发 `SCROLL_TO_TOP` effect（`BookshelfViewModel.ets:306-309`），但页面只处理 toast/openBook（`BookshelfScreen.ets:88-94`） | **缺失** | 缺"再点一次"到列表滚动这一段 |

---

## D 施工建议（按用户口径排序）

1. **先修 6 条位置/流程硬伤**（#9 编辑入口、#10 编辑操作回顶栏、#11 浮动摘要卡、#12/#13 点击与长按语义、#5 分组条去数量并左对齐、#2 顶栏只留搜索+更多）。
2. **再补信息结构**（#16 封面 5:7、#17 书名 2 行、#22 角标、#23 分组样式）。
3. **间距与留白按鸿蒙习惯重定**（#19/#20/#21 不必照抄 8dp/3 列，但要保证"一屏能看到几本"的密度接近上游）。
4. **视觉一律用系统组件默认样式**，不引入 Material3 的 chip/tonal elevation 复刻。
