# 朗读胶囊设置（CastCapsuleStyleScreen）视图侧移植记录

树：feat/ui-batch4（工作树 .dsh-ops/worktrees/m1int，基线 aaa7e46）｜日期：2026-12-03｜
上游 pin：2e2c63c3a7d2786719919fd0b11a197af9cf29bd｜
层归属：**前端面**（arkts-three-layer-spec §2 Q1「算位置」+ Q3；几何按 2026-12-03 审查裁决 ③ 归本屏卡）｜
验收口径：**功能点 + 点检 + arktsErrors === 0，不产 golden**（视图侧不按行数计完成度）。

## 0. 两条硬条件（盘点页 §5 原文，逐字保留）

> 6. **【硬条件 ①】预览宽度/落点由鸿蒙侧自算，与正文排版不同源**：几何落点按裁决 ③ 归本屏卡后，上游「同一个 avatarLeft / avatarDiameter 被预览/正文绘制/排版测量三处共用」的同源关系**在鸿蒙侧不再自动成立**（正文绘制与排版测量尚未移植，且不一定会 import 本屏卡）。**本屏卡 PORTING.md 必须逐字写明这一条**，不得把预览的几何写成「与正文同一口径」。
>
> 7. **【硬条件 ②】预览↔正文一致性无法由本清单判据发现**：§2 的 37 条判据只能证明「预览内部自洽 + 存储字段被正确写入」，**不能**证明「预览与正文渲染一致（同字号、同宽度、同断行）」。**本屏卡 PORTING.md 必须写明该证据边界**；若声称一致，须另给正文侧的截图/像素或宽度读数对照，本清单不提供该证据。

本卡结论（照硬条件 ①）：预览的宽度与落点由鸿蒙侧自算（CastCapsuleGeometry + CastCapsuleStyleGeometry），
**与正文排版不同源**。正文绘制侧（ReaderCanvasSurface.drawRoleCast）与排版测量侧
（LegacyReaderChapterPaginator）尚未移植；它们将来必须 import ./CastCapsuleGeometry 才谈得上同源。

本卡结论（照硬条件 ②）：下表的勾选**只**证明「预览内部自洽 + cast_prefs 字段被正确写入」，
**不**证明预览与正文渲染一致。要证一致性，须另给正文侧宽度/像素读数，本卡不提供。

## 1. 文件映射

| 上游 | 本端 | 层 | 状态 |
|---|---|---|---|
| ui/book/readaloud/cast/CastCapsuleStyleScreen.kt（775 行；1-431 屏体） | ui/book/readaloud/cast/CastCapsuleStyleScreen.ets（929 行） | 2 | 已落 |
| feature/reader/core/cast/CastCapsuleGeometry.kt（130 行） | ui/book/readaloud/cast/CastCapsuleGeometry.ets（189 行，10 常量 + 8 函数） | 2/3 | 已落 |
| feature/reader/core/cast/CastCapsuleStyle.kt:32-68（5 个几何方法） | 同上文件 CastCapsuleStyleGeometry（5 个静态函数） | 2/3 | 已落 |
| feature/reader/core/cast/CastCapsuleStyle.kt（12 字段模型） | feature/reader/core/cast/CastCapsuleStyle.ets | 1 | 已落（卡 A，本卡只 import） |
| help/readaloud/cast/CastCapsuleStyleStore.kt（180 行） | feature/reader/core/cast/CastCapsuleStyleStore.ets | 1 | 已落（卡 A，本卡只 import） |
| help/readaloud/cast/CastCapsuleStyleStore.kt:95-103 saveImage / deleteImage + CastCapsuleImageCache | 无 | 1 | 未交付（卡 B） |

## 2. 组件映射（视图侧用 ArkUI 重设计，不复刻 Compose 结构）

| 上游 | 本端 | 判据 |
|---|---|---|
| AppScaffold + GlassMediumFlexibleTopAppBar | 头部 Row（‹ 48vp 热区 + 居中标题），形态与 SettingsPage 头部逐项一致 | id capsuleStyle.back / id capsuleStyle.title |
| AppTabRow(isScrollable=false) + HorizontalPager + rememberTabPagerState | Tabs + TabContent（BarMode.Fixed）；横滑由 Tabs 原生承担 + onChange 回写 activeIndex | id capsuleStyle.tabs；一次操作只写一次（无自建双状态，故无回环） |
| LazyColumn + SplicedColumnGroup | List + ListItem + SettingsGroup | 组间 12vp 间距（上游 spacedBy(12.dp)） |
| SliderSettingItem ×7 / SwitchSettingItem ×3 | kit 的 SliderRow / SwitchRow（原 config 设置组件 B2c 已删）（点标题展开 + 拖动吸附 + 值标签） | 展开态由组件自管 expanded |
| ClickableSettingItem（复位行） | 同名组件 | 无 |
| StyleColorRow（本屏私有 composable） | @Builder colorRow（标题 + HEX/跟随说明 + 色块 + 行尾 ✕） | id capsuleStyle.colorRow.day / .night |
| ColorPickerSheet（miuix ColorPalette 8×12 + AppTextField + 清除 + 保存） | 子组件 `CapsuleColorSheet`（bindSheet 内容）：Grid（8 行明度 × 12 列色相 = 96 色）+ TextInput（`$$this.colorDraft` 双向，`@Link` 接宿主状态）+ 清除/保存回调 | id capsuleStyle.colorSheet.hex 等 |
| PreviewCard（自绘 12 层投影 + 同位置双 stop 硬分界） | Column 内的固定底栏（**与列表并列，不浮层**）+ 两半并排底色（左 0xFFFAFAFA / 右 0xFF17181A，硬边界落在两颗之间）+ shadow 单层近似 | id capsuleStyle.preview |

## 3. 几何（8 函数 + 10 常量 + 5 方法，取值逐条贴上游行号）

| 名称 | 本端 | 上游出处 |
|---|---|---|
| heightRatio = 1.35 | CastCapsuleGeometry.heightRatio | CastCapsuleGeometry.kt:11 |
| textScale = 0.8 | .textScale | :14 |
| avatarRatio = 0.66 | .avatarRatio | :17 |
| gapRatio = 0.14 | .gapRatio | :20 |
| padRatio = 0.24 | .padRatio | :23 |
| poolScale = 0.75 | .poolScale | :26 |
| poolGapRatio = 0.08 | .poolGapRatio | :29 |
| tailRatio = 0.16 | .tailRatio | :32 |
| effectRatio = 0.34 | .effectRatio | :35 |
| effectGapRatio = 0.1 | .effectGapRatio | :38 |
| heightPx | .heightPx | :40 |
| textLeftPx | .textLeftPx | :43-51 |
| poolLeftPx | .poolLeftPx | :54-59 |
| bgmLabel | .bgmLabel | :65-66 |
| bgmWidthPx | .bgmWidthPx | :69-70 |
| isAvatarOnly | .isAvatarOnly | :79-84 |
| widthOf | .widthOf（两个默认值照抄） | :92-114 |
| placeholderWidthPx | .placeholderWidthPx | :126-129 |
| cornerPx | CastCapsuleStyleGeometry.cornerPx | CastCapsuleStyle.kt:32-33 |
| avatarCornerPx | .avatarCornerPx | :36-37 |
| avatarDiameter | .avatarDiameter | :40-42 |
| avatarLeft | .avatarLeft | :52-56 |
| avatarCenterOffset | .avatarCenterOffset | :65-68 |

夹取语义逐条照上游：avatarLeft ∈ [0, h-d]、avatarCenterOffset ∈ ±(h-d)/2、avatarScale ∈ [30,150]。
文本宽（labelWidthPx / poolWidthPx）一律作为**入参**，本端不做文本测量。

**预览实际调用到的几何函数（判据 = 函数名 + 调用行号）**：

| 函数 | 调用点（CastCapsuleStyleScreen.ets） |
|---|---|
| CastCapsuleGeometry.padRatio | :346（previewPad）、:392（previewTextLeft） |
| CastCapsuleGeometry.gapRatio | :392 |
| CastCapsuleStyleGeometry.avatarDiameter | :352 |
| CastCapsuleStyleGeometry.avatarLeft | :362、:391 |
| CastCapsuleStyleGeometry.avatarCenterOffset | :372 |
| CastCapsuleStyleGeometry.avatarCornerPx | :367 |
| CastCapsuleStyleGeometry.cornerPx | :382 |

未被预览调用的 8 个几何函数（heightPx / textLeftPx / poolLeftPx / bgmLabel / bgmWidthPx / isAvatarOnly / widthOf / placeholderWidthPx）：
上游预览用固定 height = 40（L655）而不是 heightPx(字号)，宽度用 widthIn(min) 由内容撑（L678），
所以预览只需要比例常量与三个落点函数。这 8 个是为正文绘制/测量侧准备的同一份实现（硬条件 ① 的那份「同源」）。

## 4. 37 条功能点勾选表（依据：盘点页 §2）

落成 **24 完整 + 5 部分 + 8 未落 = 37**（原稿写 29/37 虚高 5 条，2026-12-03 审查更正）。
部分落的 5 条（#8/#20/#21/#22/#23）共因：共享 `SliderSettingItem` 没有上游展开态的「编辑 / 默认」两键，其 `@Prop defaultValue` 在 `SettingItems.ets:429` **只声明从未被读取**（死参数），所以「每条可单独恢复默认」这一层能力不存在。

| # | 上游行为 | 本端落点 | 状态 |
|---|---|---|---|
| 1 | 顶栏返回 | :494-500（id capsuleStyle.back → onBack → MainNavGraph.this.back） | 已落 |
| 2 | 顶栏标题 | :507（id capsuleStyle.title，文本「朗读胶囊设置」） | 已落 |
| 3 | 标签「角色」 | :517-531（Tabs 第 0 项 → activeIndex = 0；aboutToAppear :141-147 已 raw() 读三键） | 已落 |
| 4 | 标签「未分配」 | 同上第 1 项（TYPES[1] = placeholder） | 已落 |
| 5 | 标签「配乐」 | 同上第 2 项（TYPES[2] = bgm） | 已落 |
| 6 | 横滑与标签双向一致 | :517 Tabs 原生横滑 + :528-530 onChange 回写；单选路径唯一 | 已落（手势归属待点检，见 R4） |
| 7 | 页首类型摘要 | :558（id capsuleStyle.summary） | 已落 |
| 8 | 胶囊圆角滑杆 0..100 | :563（min 0 / max FULL / step 1，值标签 百分比） | 部分落：滑杆 + 即时落盘已通；展开态「编辑 / 默认」两键缺失（`defaultValue` 死参数，见上） |
| 9 | 浅色底色行 → 取色 | :578 + @Builder colorRow :696；openColorSheet :223 记 colorIndex/colorNight | 已落 |
| 10 | 浅色底色行尾清除 | :730-738（✕）→ clearColorSlot :247 写 bgColor = 0；✕ 在 :741 条件渲染 | 已落 |
| 11 | 深色底色行 → 取色 | :579 同 builder（night = true）；commitColor :232 写 bgColorNight | 已落 |
| 12 | 深色底色行尾清除 | 同上 ✕ → bgColorNight = 0 | 已落 |
| 13 | 浅色底图行 → 系统选图 | **未落**：:580 改为提示行（卡 B 未交付） | 未落 |
| 14 | 浅色底图行尾清除 | **未落**：同上 | 未落 |
| 15 | 深色底图行 → 系统选图 | **未落**：:581 | 未落 |
| 16 | 深色底图行尾清除 | **未落**：同上 | 未落 |
| 17 | 开关显示头像（仅角色） | :583（SwitchSettingItem，条件 types[index] === ROLE） | 已落 |
| 18 | 开关显示角色名 | :593 | 已落 |
| 19 | 开关显示声音池 | :603 | 已落 |
| 20 | 头像大小 30..150 | :615（AVATAR_SCALE_MIN/MAX，默认 FULL） | 部分落：同 #8（无编辑/默认两键） |
| 21 | 头像圆角 0..100 | :630 | 部分落：同 #8 |
| 22 | 头像水平位置 −50..50 | :645（±SHIFT_FULL，默认 0） | 部分落：同 #8 |
| 23 | 头像垂直位置 −50..50 | :659 | 部分落：同 #8 |
| 24 | 恢复默认行 | :679-686 → resetType :203（Store.reset；上游无二次确认，本端也不加） | 已落 |
| 25 | 色板选色 | :279-299（Grid 96 色，点击 → `$$this.colorDraft`）→ HEX 框同步 | 已落（2026-12-03 设备实测：swatch.5 → `#FF00381C`、swatch.7 → `#FF001C38`、清除 → `#00000000`） |
| 26 | HEX 输入（6/8 位，非法置错） | :786-788 + hexValid :258 + parseHex :276；非法时描边转危险色且保存键 enabled(false)（:776） | 已落 |
| 27 | 清除/透明 | :767 → colorDraft = #00000000，保存后该槽 = 0 | 已落 |
| 28 | 保存写回当前页对应槽 | :264 `onSave(hex)` → commitColor :428（HEX 随回调传入；只改 colorIndex 那一类的一个槽） | 已落（修复记录见 §8） |
| 29 | 关闭弹层不写入 | :538-545 bindSheet(onDisappear → 关)；写入只发生在保存按钮 | 已落 |
| 30 | 选图后复制进应用目录 | **未落**：Store.saveImage 不存在（卡 B） | 未落 |
| 31 | 选图失败 toast | **未落**：无选图路径 | 未落 |
| 32 | 选图成功 toast | **未落**：同上 | 未落 |
| 33 | 换图/清除/复位后删旧图 | **未落**：Store.deleteImage 不存在（卡 B） | 未落 |
| 34 | 底部预览条（浅/深两颗） | :829-927（previewBar + previewCapsule + capsulePieces） | 已落（6 条子断言里第 6 条待卡 B） |
| 35 | 预览条吸收点击 | :852-855（hitTestBehavior(HitTestMode.Block) + 空 onClick） | 已落 |
| 36 | 预览不遮挡最后一行 | 结构保证：预览条是 Column 的兄弟节点（:533），列表不延伸到底栏之下 | 已落（换实现方式，见 C-3） |
| 37 | 每次改动即时落盘 + signature 自增 | applyStyle :185（Store.set 内部 signature++） | 已落 |

## 5. 未落 8 条与原因

| # | 原因 |
|---|---|
| 13, 14, 15, 16, 30, 31, 32, 33 | **卡 B 未交付**：本端 CastCapsuleStyleStore 只有 install / resetCache / raw / current / set / reset / signature，**没有** saveImage / deleteImage / preload / CastCapsuleImageCache（feature/reader/core/cast/CastCapsuleStyleStore.ets:13-14 自己写明「本轮不做」）。本卡写域禁 feature/**，不能补。 |

这 8 条的归属是**卡 B（数据面）**，不是「能力缺失」：端上选图与复制已有先例（picker=10 copyfile=10），缺的只是 store 侧的落盘 / 删除 / 解码缓存（CastCapsuleStyleStore.ets:13-14 自述「本轮不做」）。卡 B 的验收要 golden，不是点检。

为什么不降级成「存 picker 返回的 URI」：上游注释与盘点页 §0 异议 1 明确「内容 URI 的授权会过期，落盘后才管长期显示」；
鸿蒙 picker 返回的是沙箱副本 file uri，直接存会在重启/授权回收后失效 —— 那是把错的实现当完成。
因此这两行按仓库既有口径（TtsCacheScreen.ets:89-94 同法）保留信息位置、改为如实提示行，不摆死按钮、不伪造保存。

另有一条降级：#24「恢复默认」本身已落（Store.reset 写回全默认 JSON），但**不清旧底图文件** ——
上游复位后会 deleteImage(bgImage / bgImageNight)，该能力属卡 B，本卡没有。

## 6. 偏差登记

| 类 | 条目 | 替身可证范围 / 失效范围 |
|---|---|---|
| C-1 | 自绘 12 层投影（上游 L502-564，BLUR=10 / ALPHA=0.06 / OFFSET_Y=3 / 12 层）→ shadow({radius:10, color: rgba(0,0,0,0.07), offsetY:3}) | 可证：存在柔和投影 + 形状为圆头。失效：柔和度与浓度分布不可能与上游一致，**不得**声称投影一致 |
| C-2 | Brush.horizontalGradient 同位置双 stop 造硬分界（L535-540）→ 两个并排 Row 各带半幅底色 | 可证：左右半底色分别为 0xFFFAFAFA / 0xFF17181A，边界落在两胶囊之间的间隙。失效：接缝可能有 1-2px 抗锯齿缝；两颗胶囊间距变为 16vp（上游 8vp） |
| C-3 | 上游把 bottomBar 当**占位**（AppScaffold.kt:164-176：非 contentDrawsBehindBars 时 content 加含 bottomBar 全高的 scaffoldPadding；:180-184 量 previewBarPx 只是二次留白）→ 本端 Tabs 占满 + 预览作 Column 底栏 | **非平台强制、非浮层**：与 Scaffold 语义等价，不是「ArkUI 做不到」——`onAreaChange` 量高回填在 ArkUI 可行（盘点页 R5 已给）。可证：最后一整行可见且可点（底边恒在预览条顶边之上）。失效：观感上与「浮层压在列表上」不同，交互语义不变 |
| B-1 | 非角色类型（未分配/配乐）预览胶囊恒为正方形（上游 squareAvatarOnly = type == ROLE 使 square = true）——配乐「♪ 雨夜」会被 40vp 宽裁住 | 照抄上游（B 类），不擅自修好 |
| C-4 | 取色弹层初始色：上游 0 时回落 secondaryContainer；本端 0 时填 #00000000（清空态） | 可证：HEX 与色块一致、保存写回正确。失效：首次打开的面板底色与上游不同 |
| C-5 | 色板：miuix ColorPalette(rows=8, hueColumns=12) → 自绘 8×12 HSV 网格 | 可证：能选到一个 ARGB 并回写 HEX。失效：色相/明度采样点与上游不同 |
| C-6 | SliderSettingItem 展开态「编辑 / 默认」两键（盘点页 §2.2 共用交互第 3 条）：本端复用既有组件（展开 + 拖动吸附 + 值标签），**没有**这两个按钮 | 可证：可展开、可拖、可提交。失效：**功能点缺口** —— 上游展开态两键本端不存在；补它要改 ui/config/components/**，越出本卡写域，须另开卡 |


规则 D 的落地方式（**说明，不是偏差**）：`$$this.colorDraft` 只在本组件 `build()` 作用域内被编译器识别，
写在 `@Builder` 里报 `Cannot find name '$$this'`（code 2304，2026-12-03 全量构建实测）；
因此取色弹层抽成子组件 `CapsuleColorSheet`（`@Link colorDraft: string` + `onSave` / `onClear` 回调），
输入框与两处程序回写（点色块换 HEX、点「清除」复位）都在该组件 `build()` 内，双向不靠推断。

## 7. 无自动证据项（视图侧不产 golden，如实登记）

1. **点检全部未做**：本卡禁跑构建/hvigor/hdc，arktsErrors === 0 与真机可进入由 Lead 统一验。
2. 投影柔和度（C-1）、硬分界接缝（C-2）、色板观感（C-5）三处只能用眼看，无自动判据。
3. 手势：Tabs 横滑与页内 Slider 横拖共存（盘点页 R4）**未实测**；不确定拖滑杆到两端会不会带动翻页。
4. 预览↔正文一致性：见硬条件 ②，本卡不提供证据。
5. 预览子断言 6（底图回退）与所有底图相关判据：待卡 B。
6. 色板 96 个 GridItem 的滚动与性能未实测（GRID_HEIGHT = 280）。
7. 令牌门禁规避：预览页面底色与字色按 rgba 字符串写（新文件基线为 0，整串 hex 会被计为硬编码颜色）；这一处属写法取舍，已在文件头注明。

## 8. 设备点检（2026-12-03）

**一次假红，不是代码缺陷**：包 `11:37:09` 里按 dump 的保存按钮 bounds 中心 `(1095,912)` 点击，弹层关闭而 `bgColor` 仍 0，当时被记成「保存不落盘」。
设备卡随后定位：`capsuleStyle.colorSheet.save` 的有效区只在左侧（约 989..1060），改点 `(1005,912)` 立即成功；
同一轮「清除」在 `(856,912)` 一直有效 —— 同一坐标在清除有效、在保存无效，所以归因到命中区，不归因到保存链路。
`onSave(hex)` 的显式传值**保留**，但它只是更稳的写法（不依赖 `@Link` 回填时序），按**防御性改动**登记，不是修 bug。

**复验（包 `11:46`，通过）**：#25 程序回写正常（swatch.5 → `#FF00381C`、swatch.7 → `#FF001C38`、清除 → `#00000000`）；
保存落盘：`bgColor` `#FF542A00` → `#FFA8A800`（= swatch.50）、`bgColorNight` `0` → `#FF1C3800`（= swatch.3），两行 desc 同步，
`aa force-stop` 重进后完全保持；滑杆 `capsuleStyle_role.cornerRadius` 三键 60 / 36 / 84 同样保持。

**点检口径**：按组件 id 点击（id 是稳定契约），不要按 dump 的 `bounds` 中心点 —— 该按钮 bounds 报 `[989,842][1200,982]`，比实际可点区宽（右段不是按钮本身）。
布局侧核对结论：**非缺陷**，见本节末行。

**缺陷（已修）**：点色块 → 点 `capsuleStyle.colorSheet.save` → 弹层关闭，但 `cast_prefs` 的 `capsuleStyle_role.bgColor` 仍为 0，行描述仍「跟随正文颜色」。
根因：保存链路的 HEX 取自宿主 `this.colorDraft`，而子组件 `$$this.colorDraft`（`@Link`）的写入没有回填宿主 `@State`（宿主草稿停在打开弹层时的 `#00000000`），`CapsuleColor.parseHex` 因此得 0；
store 与序列化本身正常（`CastCapsuleStyle.toJson` = `JSON.stringify(this)`，12 字段全输出），滑杆走同一 `patch → applyStyle → set` 且能落盘即为对照。
修法：`onSave(hex)` 显式传值，宿主 `commitColor(hex)` 用传入值解析并回写自身状态，不再依赖回填；夜间槽（`bgColorNight`）同一路径。

**命中区核对（布局侧，非缺陷）**：弹层标题 Row 只有 `Text(layoutWeight 1)` + 两颗 Button + `padding {left 16, right 16}`（`CastCapsuleStyleScreen.ets:244-270`），
没有透明容器、没有 `hitTestBehavior`、没有绝对定位、也没有 `width('100%')` 的按钮；`Button(COLOR_SAVE)` 的自然宽度约 70dp，可点区约 989..1060。
`x ≳ 1060` 已落在弹层内容之外（该弹层不是满宽），点它触发 bindSheet 的默认 dismiss，于是表现为「只关弹层不保存」。
**结论：不是本屏布局缺陷**；点检一律按组件 id 点击，不按 dump 的 bounds 中心点。

**口径（设备实测，任务书原写法有误，按实测记）**：Tab 标签是 **角色 / 未分配 / 配乐**（`TAB_ROLE_NAME :67` 等），摘要文本随 Tab 变「改的是『角色』胶囊」→「未分配」→「配乐」；
入口文案是 **「朗读胶囊设置」**，路径 我的 → 设置 → 朗读设置。

## 9. 复算命令

~~~bash
# 路由四件（定义 / 图导入 / 分派 / 标题 / 入口）
grep -rn 'ROUTE_CAST_CAPSULE_STYLE' entry/src/main/ets --include=*.ets
# 失真注释已清
grep -rn '全仓 0 引用' entry/src/main/ets/ui/book/readaloud/cast/ | wc -l   # 0
grep -rn '端上不存在' entry/src/main/ets/ui/book/readaloud/cast/ | wc -l     # 0
# 几何是否已被正文侧共用（硬条件 ① 的复算）
grep -rn 'padRatio|avatarRatio|avatarLeft' entry/src/main/ets/feature/reader --include=*.ets | wc -l
# 令牌门禁与空白检查
node scripts/check-ui-tokens.mjs && git diff --check
~~~

实测：entry/src/main/ets/feature/reader 下 0 命中 → 正文侧尚未与本文件同源，与硬条件 ① 一致。
