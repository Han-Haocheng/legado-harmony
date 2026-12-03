# 朗读胶囊样式屏（CastCapsuleStyleScreen）视图侧功能点清单

树 sha：`aaa7e46`（`feat/ui-batch4`，工作树 `.dsh-ops/worktrees/m1int`）｜日期：2026-12-03｜
上游 pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`｜
状态：**实测（上游文件、行数、组件清单、存储键、路由全部实测）+ 推测（鸿蒙替代手段未编译、未点检）**

## 取证命令（可复算）

```bash
# 1) 行数（pin 与上游 HEAD 双读，确认 pin 未漂移）
F=app/src/main/java/io/legado/app/ui/book/readaloud/cast/CastCapsuleStyleScreen.kt
git -C /mnt/d/Project/legado-with-MD3 show 2e2c63c3a7d2786719919fd0b11a197af9cf29bd:$F | wc -l   # 775
git -C /mnt/d/Project/legado-with-MD3 show HEAD:$F | wc -l                                          # 775
git -C /mnt/d/Project/legado-with-MD3 diff 2e2c63c3 HEAD -- $F | wc -l                               # 0

# 2) 三类样式与几何
git -C /mnt/d/Project/legado-with-MD3 show 2e2c63c3:app/src/main/java/io/legado/app/feature/reader/core/cast/CastCapsuleStyle.kt | wc -l      # 92
git -C /mnt/d/Project/legado-with-MD3 show 2e2c63c3:app/src/main/java/io/legado/app/feature/reader/core/cast/CastCapsuleGeometry.kt | wc -l   # 130
git -C /mnt/d/Project/legado-with-MD3 show 2e2c63c3:app/src/main/java/io/legado/app/help/readaloud/cast/CastCapsuleStyleStore.kt | wc -l       # 180

# 3) 路由注册与入口
git -C /mnt/d/Project/legado-with-MD3 grep -n 'CastCapsuleStyleRouteScreen' 2e2c63c3
git -C /mnt/d/Project/legado-with-MD3 grep -n 'MainRouteCastCapsuleStyle' 2e2c63c3

# 4) 本仓侧：路由名不存在、数据面不存在
cd /mnt/d/Project/legado-harmony/.dsh-ops/worktrees/m1int
grep -rn 'CapsuleStyle' entry/src/main/ets --include=*.ets | grep -v '^S*:[0-9]*: *\*'   # 只剩注释
grep -rn "ROUTE_CAST_" entry/src/main/ets/ui/main/MainNavKey.ets                            # 无 capsule_style
ls entry/src/main/ets/ui/book/readaloud/cast/                                              # 6 个屏，无 CastCapsuleStyleScreen
```

---

## 0. 先证伪 Lead 给的口径（表先交，文件后写）

| Lead 的说法 | 独立复算结果 | 判定 |
|---|---|---|
| 该屏 775 行 | pin `2e2c63c3` 实测 **775** 行；上游 HEAD `e210a2a` 也是 775 行，`git diff` **0** 行 | **正确**，且 pin 未漂移 |
| 重点文件 3 个（Screen / Style / Store） | 成立，但**漏两个必须一起看的**：`CastCapsuleGeometry.kt`（130 行，比例与宽度口径）与 `CastCapsuleStyleStore.kt` 内联的 `CastCapsuleImageCache`（见 §3） | 补 2 个 |
| 视图侧用鸿蒙标准组件重设计、不复刻 Compose 结构 | 同意；但 **775 行里 1–431 才是屏**，432–775 是预览/几何/投影辅助 | **需修正比例认知**：功能点密度集中在 1–431，预览段 344 行是「验证展示」而非交互 |
| 卡 B = 底图 content URI | **不同意**，见下方「异议 1」 | 口径需收窄 |

**卡内真实文件边界（实测）**：`CastCapsuleStyleScreen.kt` 775 行 = RouteScreen 100–291（192 行）+ Editor 300–431 + StyleColorRow/StyleImageRow 433–500 + 预览与投影 502–775。

### 异议 1（口径）：卡 B 不是「content URI 依赖」

上游只在**选图那一瞬**读一次 content URI，随后 `CastCapsuleStyleStore.saveImage` 把它**复制进应用私有目录**并返回
`file://` URI（`CastCapsuleStyleStore.kt:95–103`，`IMAGE_DIR = "cast_capsule_images"`），此后所有读取（预览、正文绘制）
拿到的都是**文件路径**，与 content URI 授权生命周期无关（注释原文：「内容 URI 的授权会过期，落盘后才管长期显示」）。

所以按「content URI」建模会做出**错误的卡 B**。该屏真实依赖是：**系统图片选择器 + 应用私有目录落盘/删除 + 位图解码与缩放采样**
（`CastCapsuleImageCache`：LruCache 下限 8 MB、最长边按 1024 夹取、`ARGB_8888`）。建议卡 B 改名为「底图选图与图片存储」。

### 异议 2（范围）：卡 A 必须包含几何纯函数，否则本屏预览无据可依 —— **2026-12-03 审查裁决：几何归 ③（前端面、由屏卡实现）。本异议的「落点」结论已改判，实测证据仍然有效，见 §0.1**

预览不是纯装饰：`PreviewCapsule` 的落点**直接转发** `CastCapsuleStyle.avatarLeft` / `avatarCenterOffset` / `avatarDiameter`
（`CastCapsuleStyleScreen.kt:761–767`），宽度用 `CastCapsuleGeometry.padRatio / gapRatio`（`656, 666`），
而这三个函数与正文绘制侧、排版测量侧**共用同一口径**（`CastCapsuleStyle.kt:49–68`、`CastCapsuleGeometry.kt:43–51`）。
若卡 A 只做「存储 + 字段」，预览就只能自己重抄一遍夹取公式 —— 这违反「源头唯一」的上游设计意图，且必然与正文走样。
**结论（按 2026-12-03 审查裁决 ③ 改判，原始判断保留在下一行）**：几何一律**不进卡 A**。卡 A 的交付面 = 12 字段模型 + 存储 + 非几何方法（`backgroundColor`/`backgroundImage`/`isDefault` 一类）；
几何（`CastCapsuleStyle` 的 `cornerPx`/`avatarCornerPx`/`avatarDiameter`/`avatarLeft`/`avatarCenterOffset` + `CastCapsuleGeometry` 的 10 个比例常量/8 个函数）**归前端面、由本屏卡实现**，并在屏卡 `PORTING.md` 显式声明替身失效范围（§0.1）。
原始判断（仍成立的部分）：三处消费点 —— 预览、正文绘制、排版测量 —— **必须共用同一份实现**，否则必然走样（`CastCapsuleStyle.kt:49–68`、`CastCapsuleGeometry.kt:43–51` 的注释原文就是这么要求的）。本裁决只把这份实现的**落点**从卡 A 挪到屏卡，没有取消「同源」这个约束。

**实测更正（2026-12-03 10:5x 复算；本页先前的写法是错的，改正如下）**：

```bash
cd /mnt/d/Project/legado-harmony/.dsh-ops/worktrees/m1int
grep -nE 'cornerPx|avatarCornerPx|avatarDiameter|avatarLeft|avatarCenterOffset' \
  entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyle.ets
# → 1 行命中，L15，是注释（列出「上游有、本端未写」）
grep -nE '^\s+(static\s+)?[a-zA-Z]+\(' entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyle.ets
# → clone(93) backgroundColor(115) backgroundImage(127) isDefault(135) toJson(154) fromJson(163) safe(219)
grep -rn 'CastCapsuleGeometry' entry/src/main/ets cases | wc -l   # → 2，两条都是注释/说明
grep -rln 'CastCapsuleGeometry' entry/src/main/ets cases           # → 未出现任何 .ets 实现文件
```

结论：`CastCapsuleStyle.ets`（221 行，未跟踪）里**几何函数 0 个**，只有 7 个非几何方法（`clone`/`backgroundColor`/`backgroundImage`/`isDefault`/`toJson`/`fromJson`/`safe`）；`CastCapsuleGeometry` **全仓 0 实现**，两处命中分别是 `CastCapsuleStyle.ets:16–17` 的注释与 `cases/cast-capsule-style/README.md:29` 的说明。卡 A 侧自己的文字也写「几何单独成卡」（README:29）—— 与裁决 ③ 需衔接：**几何实现的落点改为本屏卡**，卡 A 不补。因此本屏预览要用的 `padRatio(0.24)` / `gapRatio(0.14)` 与三个落点函数，**由本屏卡自写并自证**。

---

## 0.1 几何归属裁决（③：前端面 / 由屏卡实现 / 屏卡声明失效范围）

**裁决（2026-12-03 审查卡，覆盖本页 §0 异议 2 的落点结论）**：`CastCapsuleStyle` 的几何方法与 `CastCapsuleGeometry` 整体**归前端面**，由本屏卡实现；卡 A 不补几何。理由不是「好写」，而是判据落在前端面。

**判据一（分层规则原文）**：`AGENTS.md` §2 ——
> **Q1** 有「画像素」或「算位置」的代码？→ 第三层（渲染核心）：**两侧都归前端面**，用鸿蒙组件/能力实现；不再拆分后把纯计算并入数据面（2026-12-02 裁定）。

本屏的几何就是「算位置」：`avatarLeft`/`avatarCenterOffset` 决定头像落点，`avatarDiameter` 决定头像直径。按 Q1 直接落前端面，不进 `data/**`/`model/**`。

**判据二（消费点实测，全部落在 432–775 的预览辅助段）**：

| 消费点 | 上游位置 | 实测内容 |
|---|---|---|
| `CastCapsuleGeometry.padRatio` | `CastCapsuleStyleScreen.kt:656` | `val pad = height * CastCapsuleGeometry.padRatio` |
| `avatarDiameterDp(height)` | `CastCapsuleStyleScreen.kt:661` | 包一层 Dp 转发 `style.avatarDiameter` |
| `avatarLeftDp(height)` | `CastCapsuleStyleScreen.kt:663` | 包一层 Dp 转发 `style.avatarLeft` |
| `CastCapsuleGeometry.gapRatio` | `CastCapsuleStyleScreen.kt:666` | `maxOf(pad, avatarLeft + avatarSize + height * gapRatio)` |
| Dp 包装三连 | `CastCapsuleStyleScreen.kt:761 / 764 / 766` | `avatarLeftDp` / `avatarShiftYDp` / `avatarDiameterDp` |

这 7 处**全部**在 432–775（`PreviewCard`/`PreviewCapsule`/Dp 包装）内，没有一处在 1–431 的交互段；即几何的真实消费者是「预览渲染」，属显示侧。

**屏卡落地要求（缺一条不算完成）**：
1. 几何实现放在本屏卡可被正文侧 import 的位置（建议 `ui/book/readaloud/cast/CastCapsuleGeometry.ets` 或与屏同目录），**不得内联成私有常量**，否则正文侧将来只能复制。
2. 常量取值必须可复算：`heightRatio 1.35 / textScale 0.8 / avatarRatio 0.66 / gapRatio 0.14 / padRatio 0.24 / poolScale 0.75 / poolGapRatio 0.08 / tailRatio 0.16 / effectRatio 0.34 / effectGapRatio 0.1`，来源 `CastCapsuleGeometry.kt:11–38`。
3. 夹取语义照上游：`avatarLeft ∈ [0, h−d]`、`avatarCenterOffset ∈ ±(h−d)/2`、`avatarScale ∈ [30,150]`（`CastCapsuleStyle.kt:52–68`）。
4. 屏卡 `PORTING.md` 必须写 §5 的两条硬条件（预览自算、不与正文同源；预览↔正文一致性本清单不可证）。
5. 不产 golden（前端面）；证据线 = 功能点 + 点检 + `arktsErrors === 0`。

---

## 1. 屏定位

| 项 | 内容 |
|---|---|
| 上游文件 | `app/src/main/java/io/legado/app/ui/book/readaloud/cast/CastCapsuleStyleScreen.kt` |
| 上游行数 | **775**（pin `2e2c63c3`；上游 HEAD `e210a2a` 同为 775，diff 0） |
| 屏内结构（上游） | `AppScaffold`（GlassMediumFlexibleTopAppBar + AppTabRow 3 标签）→ `HorizontalPager` 3 页 → 每页 `CapsuleStyleEditor`(`LazyColumn`) → 底部 `PreviewCard` |
| 上游路由 | `MainNavKey.kt:351` `data object MainRouteCastCapsuleStyle : MainRoute`；`MainNavGraph.kt:1903` `entry<MainRouteCastCapsuleStyle>`；压栈点 `MainNavGraph.kt:2190` `onNavigateToCapsuleStyle = { pushRoute(MainRouteCastCapsuleStyle) }`；`MainNavKey.kt:367` `ReadAloudSubPage.CapsuleStyle ->`；`MainNavigator.kt:379` 列入返回栈白名单 |
| 上游入口 | 朗读规则 hub：`ui/book/readaloud/cast/MultiRoleRuleScreen.kt:82–86`（`SearchableSetting("aloud.capsule_style_title")`）；设置搜索目录 `SettingsSearchCatalog.kt:155`；阅读页内同款入口 `ui/book/read/sheet/ReadAloudConfigContent.kt:168` |
| 鸿蒙目标文件 | **新增** `entry/src/main/ets/ui/book/readaloud/cast/CastCapsuleStyleScreen.ets` |
| 鸿蒙目标路由 | **不存在**，需新增。按 `MainNavKey.ets:73–86` 同族命名：`export const ROUTE_CAST_CAPSULE_STYLE: string = 'book/readaloud/cast/capsule_style';` |
| 鸿蒙侧现状（实测） | `entry/src/main/ets/ui/book/readaloud/cast/` 已有 6 屏（`CastRoleListScreen` / `CastVoicePoolScreen` / `RegexCastRuleScreen` / `MultiRoleRecognitionScreen` / `MultiRoleRuleScreen` / `CastEffectBgmScreen`），**无本屏**；`CastCapsuleStyle` 在本卡开工时全仓 **0 引用**（只有 `MultiRoleRuleScreen.ets:18,87` 的「数据面未建」注释；**该读数已过期** —— 08:00 后卡 A 的 `CastCapsuleStyle.ets` / `CastCapsuleStyleStore.ets` 以未跟踪文件出现在同一工作树，见 §0 异议 2 末段）；设置搜索项 `aloud.capsule_style_title` **已登记**（`ui/config/search/PendingSpecs.ets:19`，共 23 条待建） |
| 承接入口（本卡不写代码，仅登记） | `MultiRoleRuleScreen.ets:87` 现为不可点占位文案，需改为跳 `ROUTE_CAST_CAPSULE_STYLE`（属接线卡，不在本清单实施范围） |

### 该屏引用的组件/子 Composable 清单（实测行数）

| 引用物 | 上游文件 | 行数 | 屏内用途 |
|---|---|---|---|
| `AppScaffold` | `ui/widget/components/AppScaffold.kt` | 317 | 外壳：topBar / bottomBar / content padding |
| `GlassMediumFlexibleTopAppBar` | `ui/widget/components/topbar/GlassMediumFlexibleTopAppBar.kt` | 287 | 玻璃折叠头 + 底槽 |
| `TopBarNavigationButton` | `ui/widget/components/topbar/TopBarButton.kt` | 未单独计 | 返回按钮 |
| `GlassTopAppBarDefaults.defaultScrollBehavior` | `ui/widget/components/topbar/GlassTopAppBar.kt` | 未单独计 | 滚动折叠行为 |
| `AppTabRow` | `ui/widget/components/tabRow/AppTabRow.kt` | 98 | 3 标签（`isScrollable = false`） |
| `rememberTabPagerState` | `ui/widget/components/tabRow/PagerTabSync.kt` | 49 | 标签 ↔ pager 双向同步 |
| `HorizontalPager` | androidx compose foundation | — | 3 页横滑 |
| `LazyColumn` | androidx compose foundation | — | 每页编辑列表 |
| `SplicedColumnGroup` / `SplicedColumnDivider` | `ui/widget/components/SplicedColumnGroup.kt` | 202 | 圆角分组容器 + 组内分隔线 |
| `ClickableSettingItem` | `ui/widget/components/settingItem/ClickableSettingItem.kt` | 58 | 可点设置行（底色/底图/复位） |
| `SliderSettingItem` | `ui/widget/components/settingItem/SliderSettingItem.kt` | 270 | 7 条滑杆（含展开态、数值输入、恢复默认） |
| `SwitchSettingItem` | `ui/widget/components/settingItem/SwitchSettingItem.kt` | 65 | 3 个开关（仅角色页） |
| `ColorPickerSheet` | `ui/widget/components/dialog/ColorPickerSheet.kt` | 182 | 取色弹层（色板 + HEX + 清除 + 保存） |
| `AppModalBottomSheet` | `ui/widget/components/modalBottomSheet/AppModalBottomSheet.kt` | 416 | 取色弹层容器 |
| `AppTextField` | `ui/widget/components/AppTextField.kt` | 434 | HEX 输入 |
| `MediumTonalButton` | `ui/widget/components/button/series/MediumTonalButton.kt` | 42 | 行尾清除按钮 / 弹层动作 |
| `ConfirmDismissButtonsRow` | `ui/widget/components/button/ConfirmDismissButtonsRow.kt` | 65 | 滑杆展开态的「编辑/默认」行 |
| `AppText` | `ui/widget/components/text/AppText.kt` | 122 | 摘要、预览文字 |
| `adaptiveContentPadding` | `ui/theme/AdaptivePadding.kt` | 未单独计 | 列表内边距（含量测到的预览高度） |
| `CastCapsuleStyle` | `feature/reader/core/cast/CastCapsuleStyle.kt` | 92 | 样式模型 + 6 个几何纯函数 |
| `CastCapsuleGeometry` | `feature/reader/core/cast/CastCapsuleGeometry.kt` | 130 | 比例常量 + 宽度/落点口径 |
| `CastCapsuleStyleStore` + `CastCapsuleImageCache` | `help/readaloud/cast/CastCapsuleStyleStore.kt` | 180 | 样式持久化 + 底图落盘/解码缓存 |
| `contrastColor`（屏内私有） | 本文件 770–775 | 6 | 自定义底色上的黑白字判据（亮度阈值 0.6） |

---

## 2. 功能点清单（37 条，穷举到每个可交互元素）

> 依赖列：**卡A** = `CastCapsuleStyle` 模型/存储/几何纯函数；**卡B** = 底图选图与图片存储；**无** = 纯视图。
> 验收判据里 `cast_prefs` 是上游 SharedPreferences 文件名（`CastCapsuleStyleStore.kt:34`），鸿蒙侧对应键名须由卡 A 定死；本条按上游键名写判据，便于卡 A 对齐。

| # | 上游行为（可点/可改/可跳转） | 目的级映射（用户要达成什么） | 鸿蒙实现手段（具体组件/容器） | 验收判据（可断言） | 依赖 |
|---|---|---|---|---|---|
| 1 | 【点击】顶栏返回按钮 `TopBarNavigationButton(onClick = onBackClick)`（L195） | 退出本屏回到朗读规则 hub | `Navigation` + `NavDestination` 的返回按钮（`title`/`hideBackButton(false)`） | 点击后路由栈顶回到 `book/readaloud`（`MainNavigator` 栈深 -1），本页不留在栈中 | 无 |
| 2 | 【展示】顶栏标题 `capsule_style_title`（L193） | 让用户知道这是「朗读胶囊设置」 | `NavDestination.title('朗读胶囊设置')` | 组件树存在 id `capsuleStyle.title` 且 text = 「朗读胶囊设置」 | 无 |
| 3 | 【点击】标签「角色」`AppTabRow` 第 0 项（L197–203） | 切到角色胶囊的编辑页 | `Tabs` + `TabContent`（`barMode.Fixed`，3 页）的 `TabBar` 第 0 项 | 点击后 `Tabs.indexOf(TabContent)` = 0 且当前草稿 = `role`；`cast_prefs.capsuleStyle_role` 被读一次（日志/键访问断言） | 卡A |
| 4 | 【点击】标签「未分配」第 1 项（`AppTabRow` 第 1 项，L197–203） | 切到未分配占位胶囊的编辑页 | `Tabs` + `TabContent` 的 `TabBar` 第 1 项（`barMode.Fixed`） | 点击后 `Tabs` 的选中 index = 1 且当前草稿 = `placeholder`；`cast_prefs.capsuleStyle_placeholder` 被读一次 | 卡A |
| 5 | 【点击】标签「配乐」第 2 项（`AppTabRow` 第 2 项，L197–203） | 切到配乐胶囊的编辑页 | `Tabs` + `TabContent` 的 `TabBar` 第 2 项 | 点击后选中 index = 2 且当前草稿 = `bgm`；`cast_prefs.capsuleStyle_bgm` 被读一次 | 卡A |
| 6 | 【手势】左右滑动翻页，`rememberTabPagerState` 与标签双向同步（L124–128, L222–268） | 不点标签也能换类型，且标签跟着走 | `Swiper`（`loop=false`）+ `onChange` 回写 `Tabs` 的 `index`；或 `Tabs` 自带的滑动（`barMode.Fixed` + `scrollable(true)`） | 滑到第 2 页后标签选中项 = 2；反向点标签后 Swiper 的 `index` = 对应值（防回环：一次操作只触发一次切换） | 卡A |
| 7 | 【展示】页首摘要 `capsule_style_summary(typeName)`（L318–325） | 说明改这类胶囊会立刻影响正文 | `List` 首项 `Text`（`fontSize 12`，次要色） | id `capsuleStyle.summary`，text 含当前类型名（角色/未分配/配乐） | 卡A |
| 8 | 【滑杆】胶囊圆角 `cornerRadius` 0..100，默认 100，标签 `{v}%`（L329–337） | 把胶囊从圆头调到直角 | `Slider`（`min:0 max:100 step:1`）+ `Text` 显示 `{v}%` | 拖到 40 后 `cast_prefs.capsuleStyle_role` JSON 的 `cornerRadius` = 40 | 卡A |
| 9 | 【点击】浅色模式底色行 → `onPickColor(false)`（L338–343） | 给浅底下的胶囊选一个自定义底色 | `List` 行（`ListItem`，带色块与尾巴按钮）+ `bindSheet` 取色器 | 点击后取色弹层可见（id `capsuleStyle.colorSheet`）；`pickerType` = 当前页类型、`colorNightSlot` = false | 卡A |
| 10 | 【点击】浅色底色行尾「清除」按钮 → `bgColor = 0`（L342, L462–468） | 放弃自定义色，回到跟随主题的淡底 | 行尾 `Button`（`Close` 图标）或 `bindMenu` 的清除项 | 点击后 JSON `bgColor` = 0，且色块变为透明、清除按钮消失 | 卡A |
| 11 | 【点击】深色模式底色行 → `onPickColor(true)`（L344–349） | 给深底下的胶囊选另一个底色 | `List` 行（`ListItem` + 色块 + 尾巴按钮）+ `bindSheet` 取色器；`colorNightSlot` = true | 弹层可见且写入 `bgColorNight` 而非 `bgColor`（另两类 JSON 不变） | 卡A |
| 12 | 【点击】深色底色行尾「清除」→ `bgColorNight = 0`（L348、L462–468） | 深色下回落到浅色那份底色/主题 | 行尾 `Button`（`Close` 图标，`MediumTonalButton` 等价物） | JSON `bgColorNight` = 0；暗色槽色块变透明、清除按钮消失；预览深色胶囊底变半透明白（见 #34 判据） | 卡A |
| 13 | 【点击】浅色模式底图行 → 系统选图（L350–355, L245–249） | 给胶囊贴一张纹理底图 | `List` 行 + `photoAccessHelper.PhotoViewPicker`（或 `picker.DocumentViewPicker` 限 `image/*`） | 选中后 JSON `bgImage` 非空且以自有目录前缀开头；行描述从「无」变「已设置」 | 卡A / 卡B |
| 14 | 【点击】浅色底图行尾「清除」→ `bgImage = ""` + 删旧文件（L250–257, L354） | 去掉底图回到纯色 | 行尾 `Button`；清空字段 + 异步删文件 | JSON `bgImage` = ""，行描述变「无」，旧图片文件不存在于 `images` 目录 | 卡A / 卡B |
| 15 | 【点击】深色模式底图行 → 系统选图（L356–361, L245–249） | 深色正文下用另一张图 | `List` 行 + `photoAccessHelper.PhotoViewPicker` / `picker.DocumentViewPicker`（限 `image/*`），写入 `bgImageNight` | JSON `bgImageNight` 非空且指向自有目录；深色行描述变「已设置」 | 卡A / 卡B |
| 16 | 【点击】深色底图行尾「清除」→ `bgImageNight = ""` + 删旧文件（L358–360、L250–257） | 深色下回落到浅色那张图 | 行尾 `Button`；清空字段 + 异步删文件（路径须校验在自有目录内） | JSON `bgImageNight` = ""；深色预览改用浅色图（见 #34 第 6 条）；旧深色图文件不存在 | 卡A / 卡B |
| 17 | 【开关】显示头像 `showAvatar`（仅角色页，L362–368） | 关掉后胶囊里只剩名字，宽度一起省掉 | `Toggle`（`ToggleType.Switch`） | JSON `showAvatar` = false；且 #20–23 四条头像滑杆从列表消失 | 卡A |
| 18 | 【开关】显示角色名 `showName`（仅角色页，L369–374） | 只显头像不显名字 | `Toggle` | JSON `showName` = false；预览胶囊里名字消失 | 卡A |
| 19 | 【开关】显示声音池 `showPool`（仅角色页，L375–380） | 名字后的小字池名可选关闭 | `Toggle` | JSON `showPool` = false；预览池小字消失 | 卡A |
| 20 | 【滑杆】头像大小 `avatarScale` 30..150，默认 100（L382–391） | 头像从一个小点放大到填满胶囊高 | `Slider`（`min:30 max:150`） | 拖到 130 后 JSON `avatarScale` = 130，预览头像直径近似 40×0.66×1.3 px | 卡A |
| 21 | 【滑杆】头像圆角 `avatarRadius` 0..100，默认 100（L392–400） | 头像从正圆到直角方 | `Slider`（`0..100`） | JSON `avatarRadius` = 0 时预览头像为方形 | 卡A |
| 22 | 【滑杆】头像水平位置 `avatarDx` −50..50，默认 0（L401–408） | 微调头像在胶囊里的左右落点 | `Slider`（`-50..50`） | JSON `avatarDx` = 25 且预览头像右移；夹取后不越出胶囊右沿 | 卡A |
| 23 | 【滑杆】头像垂直位置 `avatarDy` −50..50，默认 0（L409–416） | 微调头像上下落点 | `Slider` | JSON `avatarDy` = -25 且预览头像上移；夹取不越出上下边 | 卡A |
| 24 | 【点击】恢复默认行 `capsule_style_reset`（L421–429, L258–266） | 本类一次性回到出厂（含清空底图并删文件） | `List` 分组内 `ListItem`（危险色文字）+ 确认 `promptAction.showDialog`（可选） | 点击后 `cast_prefs.capsuleStyle_<type>` = 默认 JSON（12 字段全默认值）；两张旧图片文件已删除；列表内所有滑杆/开关回到默认位置 | 卡A |
| 25 | 【滑杆/点选】取色器色板选色 `ColorPalette(rows=8, hueColumns=12)`（ColorPickerSheet L105–116） | 直观挑一个颜色 | `bindSheet` 内自绘 `Grid`（色块）或 `Slider`+色相条（ArkUI 无官方 ColorPicker） | 点一个色块后 HEX 输入框同步变化（id `capsuleStyle.colorSheet.hex`） | 卡A |
| 26 | 【输入】HEX 输入 `AppTextField`，长度 6/8，非法置错（L136–158, L174–179） | 精确输入一个色值（支持 #AARRGGBB） | `TextInput` + `onChange` 校验（`^#?[0-9A-Fa-f]{6,8}$`） | 输入 `#FF336699` 后预览色块 = 该色；输入 `#12` 时输入框进入 error 态且「保存」不可用 | 卡A |
| 27 | 【点击】取色器「清除/透明」按钮 → `#00000000`（L75–85） | 一键把该槽位清成「跟随主题」 | 弹层起始侧 `Button` | 点后 HEX = `#00000000`，保存后 JSON 该槽位 = 0 | 卡A |
| 28 | 【点击】取色器「保存」→ `onColorSelected(argb)` 并关闭（L86–96） | 确认颜色并写回**当前页**的对应槽 | 弹层结束侧 `Button`（`enabled` 绑定校验态） | 保存后 JSON 对应槽位 = 所选 ARGB；弹层关闭；仅目标类型被改写（另两类 JSON 不变） | 卡A |
| 29 | 【点击/手势】关闭弹层（返回键/下滑/遮罩）→ 不写入（L78） | 放弃本次选色 | `bindSheet` 的 `onDisappear` 路径 | 关闭后 JSON 与打开前逐字段相同（含未被选中的另外两类） | 无 |
| 30 | 【副作用】选图成功后复制进应用目录 `saveImage`（L156–159, Store L95–103） | 图不随授权过期而失效 | `fs.copyFile` 到沙箱 `filesDir/images/`，存相对/绝对路径 | 选图后文件数 +1，JSON 路径指向该文件；重启应用后预览仍能显示 | 卡B |
| 31 | 【副作用】选图失败 toast `capsule_style_image_failed`（L160–163） | 读图失败时给明确反馈，不静默 | `promptAction.showToast` | 传入不可读文件时弹出「无法读取这张图片」，且 JSON 不被改写 | 卡B |
| 32 | 【副作用】选图成功 toast `capsule_style_saved`（L176） | 确认已保存 | `promptAction.showToast` | 成功路径弹「已保存」 | 卡B |
| 33 | 【副作用】换图/清除/复位后删除旧图（L170–175, L256, L261–265） | 不留垃圾文件 | 删除前校验路径在自有目录内（防误删） | 连续换两次图后目录内文件数仍为「有图的槽位数」，被替换的旧文件不存在 | 卡B |
| 34 | 【展示】底部预览条：浅/深两颗胶囊，跟随**当前标签**的草稿（L208–219, L572–755） | 改参数时立刻看到真实比例的效果，不用回正文 | `Stack`（外层圆头容器 + 左浅右深背景）+ 两个 `Row` 胶囊（各用 `borderRadius`/`clip`、`Image` 底图、`Text`） | 见 §2.1 预览判据（6 条子断言） | 卡A |
| 35 | 【手势】预览条吸收点击，不穿透到下方列表（L608–612） | 从预览下方滑过的设置项不被误点 | 外层容器 `hitTestBehavior(HitTestMode.Block)` | 在预览条上点击，列表内滑杆/开关状态不变（前后快照一致） | 无 |
| 36 | 【布局】量测预览条真实高度并加到列表底部留白（L180–184, L213, L232–238） | 最后一行「恢复默认」不被预览压住 | `onAreaChange` 记录高度 → 列表 `contentEndOffset`/`padding(bottom)` 动态回填 | 滚到列表底部时「恢复默认」整行可见且可点（其底边 y < 预览条顶边 y） | 无 |
| 37 | 【副作用】每次改动即时落盘 + `signature++`（L130–133, Store L72–77） | 改完直接生效，不设「保存」按钮；正文按新宽度重排 | 卡 A 的 store `set()` + 变更通知（`@Observed`/Emitter） | 拖动滑杆松手后立刻读 `cast_prefs`，字段已是新值；正文字号不变而胶囊宽度变化（重排发生） | 卡A |

条数统计：**37 条**。依赖分布：卡 A **28 条**（#3–#28、#34、#37），卡 B **8 条**（#13–#16、#30–#33，其中 #13–#16 同时依赖卡 A），无依赖 **5 条**（#1、#2、#29、#35、#36）。

### 2.1 预览条第 34 条的 6 条子断言（上游实测口径）

| 子断言 | 上游依据 | 判据 |
|---|---|---|
| 外层是大圆头容器，左半浅色（`0xFFFAFAFA`）右半深色（`0xFF17181A`），硬分界落在两颗之间的 8dp 间隙上 | L526–540、L517、L523 | 截取容器水平中线左右两点的像素色分别命中上述两值（±2） |
| 容器内两颗胶囊与容器内边距均为 8dp，胶囊高 40dp | L655、L517、L523 | 组件树：两颗胶囊 height = 40vp，容器 padding = 8vp |
| 预览胶囊的底：`bgColor == 0` 时用「文字色 13% 透明」；否则用该色，字色按亮度阈值 0.6 翻黑白 | L682–702、L770–775 | 设 `bgColor=0` 时浅胶囊呈浅灰半透明；设 `bgColor=0xFF336699` 时字为白色（亮度 < 0.6） |
| 未分配页名字为空、配乐页名字固定 `♪ 雨夜`、角色页按 `showName` 显示 `苏晚` | L583–587、strings 3943–3944 | 三种类型分别进入后预览文字逐条命中 |
| 池小字只在角色页且 `showPool` 为真时出现 | L588–592 | 关掉 `showPool` 后预览内不再有该文本节点 |
| 底图回退：浅胶囊用 `dayImage ?: nightImage`，深胶囊用 `nightImage ?: dayImage` | L620、L630 | 只设深色图时两颗胶囊都显示该图 |

### 2.2 每条滑杆/开关的共用交互（`SliderSettingItem` / `SwitchSettingItem` 实测）

滑杆行不是「只有一条滑轨」，上游 `SliderSettingItem.kt`（270 行）给每条滑杆统一附带三件套，7 条滑杆**逐条适用**（不在表里重复展开）：

1. **点标题展开**：折叠态只显示「标题 + 当前值标签」，点一下展开滑轨（L113–122）。
2. **滑轨拖动 + 数值吸附**：整数吸附（`decimal=false` 时 `roundToInt`，L67–68），松手才提交（`onValueChangeFinished`，L152–154）；拖动时标题下的说明实时变成当前值（L78–82）。
3. **「编辑 / 默认」两键**：展开态底部固定一行——「编辑」切到数值输入框（限位提示 `输入值范围 a—b`，L167–182）、「默认」把该条恢复默认值（L170–175）。

验收判据（7 条滑杆共用）：展开后存在两个按钮 id `capsuleStyle.slider.edit.<field>` 与 `capsuleStyle.slider.default.<field>`；点「默认」后 JSON 该字段 = 上游默认值（`cornerRadius/avatarRadius/avatarScale` = 100，`avatarDx/avatarDy` = 0）；输入 `999` 时被夹取到该条上限（`cornerRadius/avatarRadius` → 100，`avatarScale` → 150）。

---

## 3. 数据依赖面（供卡 A 核对，本清单不实现）

### 3.1 存储位置与键（`CastCapsuleStyleStore.kt` 实测）

| 项 | 值 | 行号 |
|---|---|---|
| SharedPreferences 文件 | `cast_prefs`（MODE_PRIVATE） | L34 |
| 键名 | `capsuleStyle_<type>`，type ∈ `role` / `placeholder` / `bgm` | L83、L27–29 |
| 值形态 | 一条 JSON（GSON 序列化整个 `CastCapsuleStyle`，12 个字段） | L56–58、L75 |
| 类型顺序（标签顺序） | `TYPES = [role, placeholder, bgm]` | L32 |
| 底图目录 | `filesDir/cast_capsule_images/`，文件名 `capsule_<millis>.img` | L35、L97 |
| 失效计数 | `signature: Int`，每次 `set()` 自增（进章节/页身份，触发正文重排） | L47–49、L76 |
| 读接口 | `raw(type)` 原始；`current(type)` 按当前深浅解析后的一份 | L55、L62 |
| 写接口 | `set(type, style)` / `reset(type)` | L72、L79 |

### 3.2 `CastCapsuleStyle` 字段（12 个，逐字对齐用）

| 字段 | GSON 名 | 类型 | 默认 | 范围/语义 |
|---|---|---|---|---|
| `cornerRadius` | `cornerRadius` | Int | 100 | 0..100，100 = 高度一半（圆头） |
| `bgColor` | `bgColor` | Int | 0 | ARGB，0 = 跟随主题 |
| `bgColorNight` | `bgColorNight` | Int | 0 | ARGB，0 = 回落到 `bgColor` |
| `bgImage` | `bgImage` | String | "" | 底图路径，空 = 无 |
| `bgImageNight` | `bgImageNight` | String | "" | 空 = 回落到 `bgImage` |
| `avatarRadius` | `avatarRadius` | Int | 100 | 0..100，100 = 正圆 |
| `avatarScale` | `avatarScale` | Int | 100 | 30..150（`AVATAR_SCALE_MIN/MAX`） |
| `avatarDx` | `avatarDx` | Int | 0 | −50..50，单位 = 胶囊高 / `SHIFT_FULL(50)` |
| `avatarDy` | `avatarDy` | Int | 0 | −50..50，单位 = 胶囊高 / `SHIFT_FULL(50)`；正数向下、负数向上 |
| `showAvatar` | `showAvatar` | Boolean | true | 仅角色胶囊生效 |
| `showName` | `showName` | Boolean | true | 仅角色胶囊生效 |
| `showPool` | `showPool` | Boolean | true | 仅角色胶囊生效 |

### 3.3 纯函数的归属（2026-12-03 裁决 ③ 后：非几何归卡 A，几何归本屏卡）

| 函数 | 出处 | 本屏用途 |
|---|---|---|
| `cornerPx(height)` / `avatarCornerPx(diameter)` | Style L32–37 | 预览圆角换算 |
| `avatarDiameter(height)` = h × 0.66 × scale/100（夹 30..150） | Style L40–42 | 预览头像尺寸（L766–767） |
| `avatarLeft(height)` = (h − d)/2 + h×dx/50，夹 `[0, h−d]` | Style L52–56 | 预览头像左沿（L761） |
| `avatarCenterOffset(height)` = h×dy/50 夹 ±(h−d)/2 | Style L65–68 | 预览头像上下偏移（L763–764） |
| `backgroundColor(isNight)` / `backgroundImage(isNight)` | Style L71–75 | 深/浅回退口径 |
| `isDefault()` | Style L78 | 复位判定 |
| `CastCapsuleGeometry`：`heightRatio 1.35 / textScale 0.8 / avatarRatio 0.66 / gapRatio 0.14 / padRatio 0.24 / poolScale 0.75 / poolGapRatio 0.08 / tailRatio 0.16 / effectRatio 0.34 / effectGapRatio 0.1` + `heightPx/textLeftPx/poolLeftPx/bgmLabel/bgmWidthPx/isAvatarOnly/widthOf/placeholderWidthPx` | Geometry L9–129 | 预览用 `padRatio`/`gapRatio`（L656、L666）；正文重排用 `widthOf` |
| `CastCapsuleImageCache`：LruCache 下限 8 MB、最长边/1024 采样、`ARGB_8888`、`coverRects` 居中裁切 | Store L125–179 | 预览与正文共用的位图解码口径 |
| `ReadStyleResolver.isNightTheme()` | 外部 | `current(type)` 深浅解析依赖 |

### 3.4 与既有「胶囊」概念必须区分（本仓实测，防误接）

`ReadAloudSettings.ets:45–50` 的 `capsuleAutoCollapse` / `capsuleOffsetX` / `capsuleOffsetY`（`read_aloud_capsule_offset_x`）是**播放悬浮胶囊**的配置，与本屏的**正文朗读胶囊样式**没有关系；鸿蒙侧不得把两者混用同一组键。

---

## 4. 风险与替代（Compose 专有 → 鸿蒙替代 + 替身失效范围）

| # | 上游专有能力（行号） | 鸿蒙替代 | 替身失效范围（必须写进 PORTING/known-deviations） |
|---|---|---|---|
| R1 | 自绘投影 `previewShadow()`：12 层圆角矩形由外向内叠画，`BLUR=10dp`、`ALPHA=0.06`、`OFFSET_Y=3dp`（L502–564） | `Stack` 内多层 `Column`/`Shape` 背景，或 `shadow({radius, color, offsetY})`，或 `RadialGradient` 光圈 | 柔和度不可能与上游像素一致；`shadow` 在部分渲染后端只有一层高斯，点检只看「有柔和投影 + 形状为圆头」；**不得**声称投影与上游一致 |
| R2 | `Brush.horizontalGradient` 用同位置双 stop 造硬分界（0/0.5/0.5/1，L535–540） | `linearGradient` 同 stop 会插值成渐变 → 改用两个各占 50% 的并排 `Column` 或两个 `Rect` 叠放 | 分界处可能出现 1–2px 抗锯齿缝或 0.5vp 偏移；判据只取「左右两半底色正确」，不判接缝像素 |
| R3 | `HorizontalPager` + `rememberTabPagerState` 双向同步（L124–128, L222–268） | `Swiper` + `Tabs`（`barMode.Fixed`）；`Swiper.onChange` → `Tabs` 的 `index`，`Tabs.onChange` → `SwiperController.changeIndex` | 快速连滑时 Compose 的 settle 与 Swiper 的惯性不同，可能多跳一页；双向绑定必须防回环（一次用户操作只触发一次状态写） |
| R4 | Pager 横滑与滑杆横拖共存（pager 每页内有多条 `Slider`） | `Swiper` 内嵌 `Slider` 默认会争抢横向手势：需 `hitTestBehavior` 或在滑杆区域禁用 Swiper 滑动 | 滑杆拖到两端仍可能带动翻页；**必须点检**「拖滑杆到底不翻页」。未验前不得宣称手势一致 |
| R5 | `onSizeChanged` 量 bottomBar 真实高度并回填列表 padding（L180–184, L213, L232–238） | `onAreaChange` 记录高度 → 状态驱动列表 `contentEndOffset`/`padding(bottom)` | 首帧未量测前留白为 0，最后一行会被预览压住；若改用固定高度，则预览高度随字号/宽度变化时又不对——必须保留量测回填 |
| R6 | `Image(bitmap = image.asImageBitmap(), contentScale = Crop)`（L690–697）；`BitmapFactory` 按 1024 夹取采样（Store L142–156） | `Image(pixelMap|string)` + `objectFit(ImageFit.Cover)` + `clip`；解码用 `image.createImageSource` + `createPixelMap({desiredSize})` | 采样算法不同 → 预览与正文的锐度/裁切中心可能与上游差 1–2px；只保证「铺满 + 居中裁切」语义 |
| R7 | `ActivityResultContracts.OpenDocument` + `contentResolver.openInputStream`（L148–159, Store L95–103） | `photoAccessHelper.PhotoViewPicker`（`maxSelectNumber:1`）或 `picker.DocumentViewPicker`（后缀过滤 `image/*`）+ `fs.copyFile` 落盘 | 鸿蒙 picker 返回的是**沙箱副本 file uri**，与上游 content URI 语义不同；若沿用「存 URI」的做法会失效（必须复制进自有目录）。本仓 `docs/facts/harmony-file-picker.md` 已实测 `selectMode`/单多选口径，但**未测图片类 picker**；本条为推测 |
| R8 | `mutableStateMapOf` 草稿 + `rememberSaveable`（L108–117） | `@State` 单个对象 + 三份字段拷贝，或 `@Observed` + `@ObjectLink` 的子组件 | `@State` 对 `Map`/嵌套对象只观测引用变化；直接改字段不刷新 → 必须整体替换对象。失效范围：局部字段更新不触发重绘（假死） |
| R9 | `ColorPickerSheet`：miuix `ColorPalette(rows=8, hueColumns=12)` + HEX + 清除 + 保存（L105–158） | ArkUI 无官方取色器：`bindSheet` + 自绘 `Grid` 色块 + `TextInput` HEX + 两个 `Button` | 色板布局/色相条与上游不同；只保证「能选到一个 ARGB 并写回」与「HEX 可精确输入」。不得写成「与上游取色器一致」 |
| R10 | `GlassMediumFlexibleTopAppBar` 的滚动折叠玻璃头（L192–206, 组件 287 行） | `NavDestination` 的 `title` + 自定义头部（`backgroundBlurStyle` 做玻璃感） | 折叠（Medium→Small 缩放）与液态玻璃折射在 ArkUI 无等价物；只保留静态标题 + 底部标签槽。属 C 类平台替身 |
| R11 | `AppTabRow(isScrollable=false)`：3 等分标签（L197–203） | `Tabs` + `TabContent`（`barMode: Fixed`） | 标签宽度分配、指示器动效与上游不同；只判「3 个标签可点、选中态正确」 |
| R12 | `SplicedColumnGroup`：组内首尾不画分隔线、整组圆角外框（L328, L422；组件 202 行） | `List` + `ListItem.divider`（`startMargin/endMargin`）+ 组 `borderRadius` | 圆角分组容器需手搭（List 的圆角裁剪在部分版本不裁 divider）；失效范围：组首尾分隔线的抑制需手写 |
| R13 | `SliderSettingItem` 的「点标题展开 + 编辑/默认」三件套（L113–183, L188–267） | `Slider` 常显 + `TextInput` 数值 + 「恢复默认」`Button`；展开态自管 `expanded` | 上游的折叠语义与拖动时说明变当前值的行为在 ArkUI 无内置等价，需自管状态；若改为常显滑轨，**功能点不减**（同一字段仍可改、可复位）但操作路径变短，须在 PORTING 记一条 B 类差异 |
| R14 | `LazyColumn` + `verticalArrangement.spacedBy(12dp)` 三段（L313–430） | `List`（`space: 12`）+ `ListItemGroup` | 无实质失效；仅滚动位置保持（上游每页各自保留滚动位置）需确认 Swiper 不回收 TabContent |
| R15 | 预览文字对比色 `contrastColor`：亮度 `0.299r+0.587g+0.114b > 0.6` 判黑/白（L770–775） | 自己算（不能用系统自动反色） | 阈值与上游同式即可对齐；若改用系统反色 API，阈值不同 → 边缘色上字色会与正文不一致（正文绘制侧同式） |
| R16 | `AppScaffold` 三槽位 + `WindowInsets.navigationBars` 内边距（L187–219） | `NavDestination` + `Column`（`expandSafeArea`/`padding` 处理导航条） | 底部安全区内边距算法不同；失效范围：预览条在全面屏/折叠屏上的下边距需实机核 |

风险条数：**16 条**（R1–R16）。

---

## 5. 未验证项（如实登记）

1. **未做设备级点检**：本卡为只读盘点，禁跑构建与装机；本页所有「验收判据」是**待验条件**，不是已通过的证据。
2. **卡 A 数据面状态是移动靶（2026-12-03 10:5x 复算）**：本卡开工时全仓 0 引用，写作期间同工作树已出现未跟踪的 `CastCapsuleStyle.ets`（221 行）与 `CastCapsuleStyleStore.ets`（191 行，`cast_prefs` / `capsuleStyle_<type>` / `signature` 口径与上游一致）；**该 .ets 的几何函数实测为 0 个**（`grep -nE 'cornerPx|avatarCornerPx|avatarDiameter|avatarLeft|avatarCenterOffset'` 仅命中 L15 注释），实际只有 7 个非几何方法；`CastCapsuleGeometry` 全仓 `grep -rl` = 2 命中、**均为注释/说明，实现 0**。这两个文件未提交、未编译、未进可达图，不能当已交付。§2 判据里的键名按上游写，卡 A 若改名则判据需同步。
3. **卡 B 未做**：底图选图/落盘/删除/解码在鸿蒙侧均未实现；§4 R7 的 picker 结论是从 `docs/facts/harmony-file-picker.md`（2026-11-28，`f4b00a7f0`）**文档级**结论推的，该页只覆盖 `DocumentSelectOptions` 的 8 个字段与 `selectMode` 设备差异，**未覆盖图片类 picker 与 `photoAccessHelper`**。
4. **鸿蒙无等价物的三处未实测**：自绘投影（R1）、玻璃折叠头（R10）、取色器色板（R9）的替代实现均未编译、未上机，柔和度/观感差异未量化。
5. **手势冲突（R4）未实测**：Swiper 内嵌 Slider 的横向手势归属只有推测。
6. **【硬条件 ①】预览宽度/落点由鸿蒙侧自算，与正文排版不同源**：几何落点按裁决 ③ 归本屏卡后，上游「同一个 `avatarLeft`/`avatarDiameter` 被预览/正文绘制/排版测量三处共用」的同源关系**在鸿蒙侧不再自动成立**（正文绘制与排版测量尚未移植，且不一定会 import 本屏卡）。**本屏卡 `PORTING.md` 必须逐字写明这一条**，不得把预览的几何写成「与正文同一口径」。复算命令：`grep -rn 'padRatio\|avatarRatio\|avatarLeft' entry/src/main/ets/feature/reader --include=*.ets`（若命中数 > 本屏卡自身，说明是否已与正文共享，须在 PORTING 里如实更新）。
7. **【硬条件 ②】预览↔正文一致性无法由本清单判据发现**：§2 的 37 条判据只能证明「预览内部自洽 + 存储字段被正确写入」，**不能**证明「预览与正文渲染一致（同字号、同宽度、同断行）」。**本屏卡 `PORTING.md` 必须写明该证据边界**；若声称一致，须另给正文侧的截图/像素或宽度读数对照，本清单不提供该证据。
7. **上游 pin 漂移只在文件级核对**：`CastCapsuleStyleScreen.kt` 在 `2e2c63c3` 与上游 HEAD `e210a2a` 之间 diff = 0；但 `CastCapsuleStyle.kt` / `CastCapsuleGeometry.kt` / `CastCapsuleStyleStore.kt` 只按 pin 读取，未与 HEAD 逐一对比（本轮未发现冲突，属未核项）。
8. **文案口径**：本页引用的中文文案取自上游 `values-zh-rCN/strings.xml`（如「朗读胶囊设置」）；英文 `values/strings.xml` 亦在，鸿蒙侧若只建一份资源需先定默认语言。
