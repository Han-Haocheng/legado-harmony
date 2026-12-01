# UI 主题审计：从硬编码色值到鸿蒙系统令牌

- 审计对象：`.dsh-ops/worktrees/m1int` 产品树 `entry/src/main/ets/ui/**`（203 个 `.ets`）
- 方式：只读统计（ops_grep 全量分页聚合，未采样）；**未改任何代码**
- 日期：2026-12-01
- 结论口径：本端视觉不走上游 MD3 / Miuix / Mochi 三套主题，直接落 HarmonyOS 设计语言（`$r('sys.*')`）。

---

## 0. 结论先行（全部数字可复算，命令见 §7）

| 指标 | 数字 |
|---|---|
| 硬编码颜色（匹配行） | **1862 行**，80 个文件 |
| 硬编码颜色（色值出现次数） | **1989 次**，去重 543 种 |
| 其中页面/组件侧（不含 `ui/theme/`） | **550 行**，61 个文件，去重 82 种 |
| 字号字面量 `.fontSize(<数字>)` | **840 处**，71 个文件，18 种取值 |
| 圆角字面量 `.borderRadius(<数字>)` | **154 处**，61 个文件，12 档主要取值（另有 5 行其他取值） |
| 间距字面量 `.padding/.margin(<数字>)` | **114 处**，46 个文件，10 种取值 |
| 间距 `space`/`Space:` 字面量 | **261 行**，10 种取值 |
| 固定高度 `.height(<数字>)` | **300 行**，66 个文件（其中 ≤56 的 174 行） |
| `.maxLines(1)` | 91 处 |
| 阴影 `.shadow(` / `elevation` | **3 处** |
| `$r('sys.color.*')` / `$r('sys.float.*')` | **0 处** |
| `$r('sys.symbol.*')` | 7 处（2 个文件，`BookshelfScreen.ets` 6 处、`BookSourceUtils.ets` 1 处） |
| `ui/theme/`（47 角色 + 12 预设）被页面引用 | **0 个页面**（仅 `ui/config/components/SettingItems.ets` 引用 ThemeResolver） |
| `ui/widget/WidgetTheme`（8 角色 + 9 字号）被引用 | 27 个文件（组件库 + 书架 2 页） |

一句话：**页面是一套「自己写的浅色皮肤」，组件库另有一套令牌，主题引擎是第三套且没接线**；深色与大字体在当前页面侧都接不住（§5）。

---

## 1. 本端现状盘点

### 1.1 硬编码颜色

命令（`-c` 记匹配行，`--count-matches` 记色值出现次数）：

```bash
rg -c "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'          # 1862
rg --count-matches "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}' # 1989
rg -l "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | wc -l                                   # 80
rg -c "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' -g '!theme/**' | awk -F: '{s+=$2} END{print s}' # 550
```

**主题目录 Top 文件（`ui/theme/` 共 19 个文件、1312 行，占全 ui 的 70%）**

| # | 文件 | 行数 |
|---|---|---|
| 1 | `ui/theme/ColorScheme.ets` | 94 |
| 2–13 | `ui/theme/colorScheme/{August,Carlotta,Elink,GR,Koharu,Lemon,Mujika,Phoebe,Sora,Transparent,WH,Yuuka}ColorScheme.ets` | 各 94（合计 1128） |
| 14 | `ui/theme/ThemeColorSchemeOverride.ets` | 52 |
| 15 | `ui/theme/UserCustomTheme.ets` | 13 |
| 16 | `ui/theme/ColorPickerSheet.ets` | 10 |
| 17 | `ui/theme/ThemeEngine.ets` | 8 |
| 18 | `ui/theme/ColorPalette.ets` | 5 |
| 19 | `ui/theme/FadingEdge.ets` | 2 |

**Top 10 文件（不含 `ui/theme/`，这才是「页面难看」的来源）**

| # | 文件 | 行数 |
|---|---|---|
| 1 | `ui/book/knowledge/BookCharacterScreens.ets` | 52 |
| 2 | `ui/book/readRecord/ReadRecordScreen.ets` | 45 |
| 3 | `ui/book/manage/BookshelfManageScreen.ets` | 42 |
| 4 | `ui/main/bookshelf/BookshelfManagePanel.ets` | 31 |
| 5 | `ui/book/info/BookInfoSheets.ets` | 25 |
| 6 | `ui/book/manga/MangaReaderView.ets` | 24 |
| 7 | `ui/widget/WidgetTheme.ets`（令牌本体，24） | 24 |
| 8 | `ui/book/readRecord/ReadRecordOverviewScreen.ets` | 23 |
| 9 | `ui/book/info/BookInfoScreen.ets` | 21 |
| 10 | `ui/book/knowledge/BookKnowledgeScreens.ets` | 17 |

**色值分布（全 ui，Top 15，出现次数）**

```
96 #FFFFFF     83 #333333     74 #C0633F     41 #888888     40 #F0EDE8
23 #FFFFDAD6   23 #FF93000A   22 #D33A3A     20 #00000000   16 #8A4B00
15 #F7F5F2     14 #A0FFFFFF   13 #66000000   12 #8A8A8A     12 #555555
```

> 说明：`#FFFFFFFF`(93) 与 `#FFFFFF`(96) 是同一色的两种写法（ARGB/RGB），合计 189 次；`#FF000000`(68) 与 `#000000`(20+13) 同理。**同一个语义色至少有 2–3 种写法**，这本身就是令牌缺位的证据。

写法渠道统计：`.fontColor('#…')` **258 处 / 41 文件**；`.backgroundColor('#…')` **113 处 / 38 文件**；其余经 `WidgetColors` 常量或变量中转。

### 1.2 字号

```bash
rg -c "\.fontSize\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'   # 840
rg -o --no-filename "\.fontSize\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | grep -o '[0-9]*$' | sort -n | uniq -c
```

| 字号 | 12 | 13 | 14 | 11 | 15 | 16 | 10 | 17 | 18 | 20 | 9 | 22 | 28 | 8 | 24 | 30 | 36 | 26 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 次数 | 186 | 141 | 128 | 118 | 68 | 65 | 56 | 23 | 18 | 11 | 5 | 5 | 5 | 3 | 3 | 2 | 2 | 1 |

- 18 种取值，跨度 8–36；**12/13/14/11 四档合计 573 处，占 68.2%**——四档在视觉上几乎分不开，层次全靠颜色和粗细硬撑。
- 与现有 `WidgetTypography`（9 档：22/16/14/12/11）对不上：13/15/17/18/20/28 等 7 档在组件令牌里根本不存在。
- Top 文件：`ReadAloudRouteScreen.ets` 50、`BookSourceManageView.ets` 50、`BookSearchScreen.ets` 41、`BookshelfManagePanel.ets` 30。

### 1.3 圆角

```bash
rg -c "\.borderRadius\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'  # 154
rg -o --no-filename "\.borderRadius\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | grep -o '[0-9]*$' | sort -n | uniq -c
```

| 圆角 | 12 | 10 | 8 | 20 | 4 | 14 | 22 | 19 | 13 | 16 | 6 | 2 | 其余 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 次数 | 55 | 30 | 14 | 10 | 8 | 7 | 7 | 5 | 4 | 4 | 3 | 2 | 5 |

表中 12 档合计 149 行，另有 5 行落在其他取值（合计 154 行）。同一「卡片」在不同页面是 8/10/12/14，同一「按钮」是 13/19/20/22，没有任何一档能对应组件令牌（`WidgetMetrics` 只有 16/12/20 三个常量，且只有 4 个文件用）。

### 1.4 间距

```bash
rg -c "\.(padding|margin)[A-Za-z]*\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'  # 114
rg -c "(space|Space)\s*:\s*[0-9]+|\.space\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}' # 261
```

- `padding/margin` 直接数字：12→37、6→19、16→15、14→13、24→10、8→7、10→7、4→3、20→2、32→1（共 114）。
- `space`/`Space:`：8→72、2→54、4→41、12→36、6→27、10→12、0→9、16→4、14→2、18→2（共 261 行）。
- 没有 4/8/12/16/24 阶梯：12 与 14、6 与 8、10 与 12 混用，是「随手写」的典型特征；`space:2` 出现 54 次说明大量 2vp 微调是补布局误差，不是设计意图。

### 1.5 现有主题入口：覆盖了什么、没覆盖什么

| 入口 | 内容 | 覆盖 | 实际被谁用 | 没覆盖 |
|---|---|---|---|---|
| `ui/theme/ColorScheme.ets`（171 行） | M3 47 角色，ARGB 字符串，浅/深两基线 | 颜色角色定义 | **页面 0 处**；仅 `SettingItems.ets` 引 `ThemeResolver` | 页面根本不读；无系统色联动 |
| `ui/theme/colorScheme/*.ets`（12 套） | 12 预设 × 94 行 hex | 预设色板 | 只被 `ThemeEngine.ets` 引用 | 同左，纯数据 |
| `ui/theme/ThemeEngine.ets`（145 行） | 预设解析 / AMOLED / 透明 | 取色入口 | 仅 theme 目录内部 | Dynamic/Custom/Miuix/Mochi 能力全 false |
| `ui/theme/Typography.ets`（145 行） | M3 15 角色 + 15 Emphasized | 字号/行高/字距 | **页面 0 处** | 页面全用字面量 |
| `ui/theme/AdaptivePadding.ets`（111 行） | M3 分支 padding 16/8 | 边距 | 引用极少 | 返回 number 不是 Resource，不跟系统 |
| `ui/widget/WidgetTheme.ets`（82 行） | 8 颜色角色 ×（LIGHT/DARK/EYE）+ 9 字号 + 3 圆角 | 组件库令牌 | **27 个文件**（全部 widget 组件 + `BookItem`/`BookshelfScreen`） | 只有 8 个角色；无间距阶梯；无 elevation；不跟随系统深色（跟随 AppStorage `readTheme`） |
| `ui/widget/components/AppText.ets`（88 行） | 9 个文本档位，默认 `WidgetColors.text` | 文本原语 | **34 个调用点 / 5 个文件** | 裸 `Text(` **708 处 / 58 个文件**，组件库没被采用 |

关键结构问题：

1. **两套令牌 + 一套字面量并存**：`ui/theme`（M3 47 角色）与 `WidgetTheme`（8 角色）互不相通，页面两者都不用，直接写 hex（550 行 / 61 文件）。
2. **组件库被绕过**：`Text(` 708 处 vs `AppText` 34 处；`WidgetMetrics` 仅 4 个文件引用。
3. **系统资源完全没用**：`sys.color`/`sys.float` 0 处，只有 `sys.symbol` 7 处——说明 `$r('sys.*')` 这条链路在本工程是可用的（`sys.symbol` 已编译通过），只是颜色/字号没接。

---

## 2. 鸿蒙系统资源核实（本机 SDK 26.0.0）

以下名字均在**本机 SDK 清单文件**里逐条 grep 命中，未命中的不写（例如 `ohos_id_color_confirm` 在 `sysResource.js` 中为 **0**，故本表不采用）。

| 资源族 | 名字数量 | 权威清单文件 |
|---|---|---|
| `sys.color.*` | **1030** 个（段内条目；其中 `ohos_id_color_*` 前缀 463 个） | `/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/build-tools/ets-loader/sysResource.js`（`module.exports.sys = { color: {...}, float: {...} }`，编译期由 ets-loader 解析 `$r('sys.*')`） |
| `sys.float.*` | **1488** 个（其中 `ohos_id_text_size_*` 24 个、`ohos_id_corner_radius_*` 27 个） | 同上 |
| `sys.symbol.*` | **4027** 个 | 同上 |
| `sys.string.*` | 687 个（字体族名等） | 同上 |
| 资源取值表（id → 实际值） | `base` 分区 1395–9058 行、`dark` 9812–10241 行、`phone` 17872–17876 行 | `/opt/deveco-sdk/openharmony-sdk/26.0.0/previewer/common/resources/entry/resources.txt`（每行 `id:125829129, '#ffffffff' 'ohos_id_color_background'`） |
| 系统 id 表（id/order） | color 1059 / float 1619 / media 249 / pattern 72 / string 731 / symbol 4027 条 | `/opt/deveco-sdk/openharmony-sdk/26.0.0/toolchains/id_defined.json` |
| ArkUI 主题 Token API（`WithTheme`/`Theme`） | `Colors` 接口 **55 个字段**（brand/primary/onPrimary/container/warning/alert/fontPrimary…interactiveSelect） | `ets/api/@ohos.arkui.theme.d.ts:52`；用法在 `ets/component/with_theme.d.ts`（`WithTheme({ theme, colorMode })`） |

> 核实边界：**名字→id** 在 `sysResource.js` / `id_defined.json`，**id→实际值**在 `previewer/common/resources/entry/resources.txt` 的分区表里。同一 token 在不同分区取值不同（例：`ohos_id_corner_radius_card` 在 `glasses` 是 8vp、`base` 是 24vp），**引用必须写明分区**；下文一律标 `base` / `dark`。

可用名字（本次实际核到的，供直接抄用）：

- **颜色**：`ohos_id_color_background`、`_sub_background`、`_card_bg`、`_dialog_bg`、`_component_normal`、`_list_separator`、`_text_primary`、`_text_secondary`、`_text_tertiary`、`_text_hint`、`_text_field_bg`、`_emphasize`、`_warning`、`_alert`、`_activated`、`_button_normal`，且每个都有 `_dark` 后缀版（系统自动按深浅色解析，业务侧只写基础名）。
- **字号**：`ohos_id_text_size_headline1..9`、`sub_title1..3`、`body1..3`、`button1..3`、`caption`、`caption1`、`dialog_tittle`、`chart1/2`、`over_line`（共 24 个）。
- **圆角**：`ohos_id_corner_radius_default_xs/s/m/l/xl`、`_card`、`_button`、`_small_button`、`_dialog`、`_text_field`、`_menu`、`_panel`、`_grid`、`_icon`、`_switch`、`_check_box`、`_clicked`、`_banner`、`_subtab`、`_progress_bar`、`_notification`、`_mark`、`_piece`、`_tips_badge`、`_tips_tips`、`_tips_instant_tip`、`_toggle_button`（共 27 个）。
- **间距**：`ohos_id_default_padding_start/end/top`、`_bottom_fixed/_bottom_flexible`、`ohos_id_elements_margin_horizontal_s/m/l`、`ohos_id_elements_margin_vertical_l`、`ohos_id_card_margin_start/middle/end`、`ohos_id_dialog_margin_*`。
- **阴影**：`ohos_id_shadow_default_{xs,sm,md,lg}_shadow` + 各自的 `_offset_x/_offset_y`（共 4 档 × 3 参数）。

---

## 3. 本端 → 鸿蒙系统资源映射表（32 行，可直接落）

> 取值口径：颜色给 `base / dark` 两份，尺寸给 `base` 一份；全部取自
> `$SDK/previewer/common/resources/entry/resources.txt`（base 分区 1395–9058、dark 分区 9812–10241）。
> 「本端现值」次数来自 §1 全量统计；「改动文件」是首要落点，不是全部。

### 3.1 颜色（12 行）

| 语义名 | 本端现值（次数） | 系统资源（base / dark） | 改动文件 |
|---|---|---|---|
| 页面底色 | `#FFFFFF` 96、`#F5F5F3`/`#F7F5F2` 15 | `color.ohos_id_color_background` `#ffffffff` / `#ff18181a` | 61 个非主题文件（如 `BookCharacterScreens.ets:662`） |
| 卡片/容器底 | `#FFFFFF`（背景类 113 处中约半）、`#F0EDE8` 40 | `color.ohos_id_color_card_bg` `#ffffffff` / `#ff2e3033` | `WidgetTheme.ets:27`、`Cards.ets` |
| 主文本 | `#333333` 83、`#1B1B1B` 11 | `color.ohos_id_color_text_primary` `#ff182431` / `#dbffffff` | 41 个文件（`BookInfoSheets.ets:41` 等） |
| 次文本 | `#888888` 41、`#8A8A8A` 12 | `color.ohos_id_color_text_secondary` `#99182431` / `#99ffffff` | 同上 |
| 三级/提示文本 | `#555555` 12、`#8C8C8C` 11 | `color.ohos_id_color_text_tertiary` `#66182431` / `#66ffffff`（hint 同 secondary） | `WidgetTheme.ets:28` |
| 强调色（主色） | `#C0633F` 74 | `color.ohos_id_color_emphasize` `#ff007dff` / `#ff006cde` | `WidgetTheme.ets:30`、`BookshelfManagePanel.ets` |
| 警告 | `#8A4B00` 16 | `color.ohos_id_color_warning` `#fffa2a2d` / `#ffe64548` | 阅读记录/知识库页面 |
| 错误/危险 | `#D33A3A` 22 | `color.ohos_id_color_alert` `#ffff7500` / `#ffba5500` | `WidgetTheme.ets:32`、`Buttons.ets` |
| 分隔线 | `#E4E4E4` 11、`#E4E0D9` | `color.ohos_id_color_list_separator` `#33182431` / `#33ffffff` | `WidgetTheme.ets:31`、`SettingRows.ets` |
| 输入框底 | `WidgetColors.surfaceLow` `#F0EDE8` | `color.ohos_id_color_text_field_bg` `#ffffffff` / `#19ffffff` | `SearchBars.ets`、`AppTextField.ets` |
| 选中/激活 | 无统一值（散落在各页 hex） | `color.ohos_id_color_activated` `#ff007dff` / `#ff3f97e9` | `BookshelfScreen.ets`、`ScopeSelectSheet.ets` |
| 弹层底 | `#FFFFFF`（sheet 内） | `color.ohos_id_color_dialog_bg` `#ffffffff` / `#ff202224` | `BookInfoSheets.ets`、`AppModalBottomSheet.ets` |

### 3.2 字号（9 行；系统阶梯 96/72/60/48/38/30/24/20/18/16/14/12/10）

| 系统令牌（base 值） | 顶替的本端现值（次数） | 说明 | 改动文件 |
|---|---|---|---|
| `float.ohos_id_text_size_headline5` 38vp | 36（2） | 全站最大字只用 2 次，降一档即可 | `SettingItems.ets:601` |
| `float.ohos_id_text_size_headline6` 30vp | 30（2）、28（5） | 页面大标题 | `ReadRecordScreen.ets`、`ReadRecordOverviewScreen.ets` |
| `float.ohos_id_text_size_headline7` 24vp | 26（1）、24（3）、22（5） | 区块标题 | `BookInfoScreen.ets`、`MangaSettingsView.ets` |
| `float.ohos_id_text_size_headline8` 20vp | 20（11） | 卡片标题 / 弹层标题 | `SettingItems.ets:610`、`BookInfoSheets.ets:39` |
| `float.ohos_id_text_size_headline9` 18vp | 18（18）、17（23） | 列表主标题 | `BookInfoSheets.ets:39` |
| `float.ohos_id_text_size_sub_title2` 16fp | 16（65）、15（68） | 列表次标题/正文强调 | `TinySettingItems.ets`、`SettingItems.ets` |
| `float.ohos_id_text_size_sub_title3` 14fp（= body2/button2） | 14（128）、13（141） | 正文 | 全站（71 文件） |
| `float.ohos_id_text_size_body3` 12fp（= button3） | 12（186） | 次要正文 | 同上 |
| `float.ohos_id_text_size_caption` 10vp（caption1 10fp 同值） | 11（118）、10（56）、9（5）、8（3） | 说明/角标（11 与 9/8 都归到 10，避免继续出现 8/9/11 这种非法档） | `AppText.ets`、`LoadMoreFooter.ets` |

> 覆盖度：这 9 行合计 **840/840** 处字号字面量，无遗漏。另 `dialog_tittle` = 20fp、`over_line` = 14vp 可作弹层标题/删除线备用。

### 3.3 圆角（6 行）

| 系统令牌（base 值） | 本端现值（次数） | 视觉影响 | 改动文件 |
|---|---|---|---|
| `float.ohos_id_corner_radius_card` 24vp | 12（55）、10（30）、14（7）、8（14） | **比现在明显更圆**（最大 12→24），一次全局统一 | `Cards.ets`、`BookInfoScreen.ets`（9 处） |
| `float.ohos_id_corner_radius_button` 20vp | 20（10）、22（7）、19（5）、13（4） | 按钮统一为 20vp | `Buttons.ets`、`ReadAloudRouteScreen.ets` |
| `float.ohos_id_corner_radius_small_button` 14vp | 16（4）、14（7） | 小按钮/次按钮 | `TopBar.ets:34,62`、`SmallPlainButton` |
| `float.ohos_id_corner_radius_dialog` 24vp | 20（10） | 弹层/底部面板 | `AppModalBottomSheet.ets`、`BookInfoSheets.ets` |
| `float.ohos_id_corner_radius_text_field` 20vp | 8（14）、4（8） | 搜索框/输入框变胶囊感 | `SearchBars.ets`、`AppTextField.ets` |
| `float.ohos_id_corner_radius_icon` 8vp | `borderRadius(999)` 模拟圆形头像 | 圆形头像保留 999（系统无 50% 令牌），方图用 8vp | `BookItem.ets`、`BookCharacterScreens.ets` |

### 3.4 间距与阴影（5 行）

| 系统令牌（base 值） | 本端现值（次数） | 说明 | 改动文件 |
|---|---|---|---|
| `float.ohos_id_default_padding_start/end` 12vp | 12（37）、16（15） | 页面左右边距统一 12（当前 16 偏宽） | `AdaptivePadding.ets`、各 RouteScreen |
| `float.ohos_id_default_padding_top` 12vp / `_bottom_fixed` 24vp | 24（10）、16（15）、8（7） | 区块上下边距 | `ReadAloudRouteScreen.ets`（9 处 padding） |
| `float.ohos_id_elements_margin_horizontal_s/m/l` 4/8/16vp | 2（54）、4（41）、6（27）、8（72）、12（36） | 元素间距取 4/8/16 三档，2vp 与 6vp 取消 | `SettingRows.ets`、`SectionBits.ets` |
| `float.ohos_id_card_margin_start/middle/end` 各 12vp | 14（13）、24（10） | 卡片外边距统一 12（当前 14/24 两种） | `Cards.ets`、`BookshelfManagePanel.ets` |
| `float.ohos_id_shadow_default_sm_shadow` 40 / offsetY 10（md 60 / 10） | 全 ui 仅 3 处 `.shadow` | 卡片/弹层补 elevation | `Cards.ets`、`SplicedColumnGroup.ets`、`AppModalBottomSheet.ets` |

---

## 4. 最影响观感的 10 处（按影响排序）

1. **整页底色写死 `#FFFFFF` / `#F5F5F3`（96+15 处），28 个页面从不读 `readTheme`** → 应改为 `sys.color.ohos_id_color_background` → `BookCharacterScreens.ets:662`、`BookInfoScreen.ets:694` 等 61 个非主题文件普遍如此。
2. **正文色写死 `#333333`（83 处，`.fontColor('#…')` 共 258 处 / 41 文件）**，深色模式直接黑字黑底 → `sys.color.ohos_id_color_text_primary` → `BookInfoSheets.ets:41,125,153`、`BookCharacterScreens.ets:680`。
3. **字号 18 档、12/13/14/11 占 68%**，层级看不出来 → `sys.float.ohos_id_text_size_headline9`（18vp）+ `sub_title2`（16fp）+ `body2`（14fp）+ `body3`（12fp）→ `TopBar.ets:29,57`、`SettingItems.ets:601,610`、`ReadAloudRouteScreen.ets`（50 处）。
4. **圆角 12 种、卡片 8/10/12/14 四种并存** → `sys.float.ohos_id_corner_radius_card`（24vp，比现在更圆）/`button`（20vp）/`dialog`（24vp） → `BookInfoScreen.ets`（9 处）、`BookSearchScreen.ets`（9 处）、`ReadAloudRouteScreen.ets`（9 处）。
5. **间距无阶梯（12/14、6/8、10/12 混用，`space:2` 出现 54 次）** → `sys.float.ohos_id_default_padding_*` + `elements_margin_horizontal_s/m/l` → `ReadAloudRouteScreen.ets`、`RssFavoritesView.ets`（各 6–9 处）。
6. **三套令牌并存且页面全绕开**：`ui/theme` 47 角色（页面 0 引用）、`WidgetTheme` 8 角色（27 文件）、页面字面量 550 行 → 收敛成一层（`WidgetTheme` 转 `sys.*`，页面改用组件） → `WidgetTheme.ets:27-48`、`ColorScheme.ets:13-69`。
7. **强调色双源**：页面用 `#C0633F`（74 处），M3 预设主色是 `#6750A4`（`ColorScheme.ets:14`）→ `sys.color.ohos_id_color_emphasize` → `BookshelfManagePanel.ets`、`BookshelfManageScreen.ets`。
8. **分隔线/描边写死 `#E4E4E4`(11)/`#E4E0D9`**，深浅色下都不自适应 → `sys.color.ohos_id_color_list_separator` → `WidgetTheme.ets:31`、`SettingRows.ets`。
9. **几乎没有 elevation**：全 ui 只有 **3 处** `.shadow/elevation`，卡片全靠底色分层，观感平 → `ohos_id_shadow_default_{sm,md}_shadow` + offset → `Cards.ets`、`SplicedColumnGroup.ets`、`AppModalBottomSheet.ets`。
10. **固定高度撞大字体**：174 处 ≤56 的固定高度；`SettingItems.ets:610` 是 20fp 标题，容器 `:621` 是 `.height(56)` → 大字体下裁切 → 改 `.constraintSize({ minHeight: … })` 或交给 `sys.float.ohos_id_text_size_*` 自适应 → `SettingItems.ets:600-623`、`TopBar.ets:28-34,56-62`。

---

## 5. 深色模式与大字体：现在会不会坏

### 5.1 深色模式：**会坏，而且是页面级**

证据链：

- `EntryAbility.ets:14` `setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET)` → 应用**跟随系统深浅色**。
- 但页面主题来自 `AppStorage 'readTheme'`，全仓只有 **1 个写入点** `MainNavigator.ets:115`（`publishReadTheme`），调用点只有 `pages/Index.ets:87`、`BackupRouteScreen.ets:121,163` —— 全部来自**存盘配置**，没有 `onConfigurationUpdate`/`colorMode` 监听（全仓 `ConfigurationConstant|onConfigurationUpdate` 仅 EntryAbility 与 `PreferKey`/`ReadSettings`，与系统配色无关）。
- 结果：系统切深色时，应用 chrome 变深、页面仍是浅色皮肤。
- **28 个文件「含硬编码 hex 且从不读 readTheme」**（如 `BookInfoSheets.ets`、`BookCharacterScreens.ets`、`ReadRecordScreen.ets`、`MangaReaderView.ets`）。
- 具体行：`BookInfoSheets.ets:41,125,153,266,285,308,398,439,451` 全是 `.fontColor('#333333')`；`BookCharacterScreens.ets:662,688` `.backgroundColor('#FFFFFF')` 与 `:680,700` `#333333` 成对出现 → 深色下白底深灰字，仍然「能看」，但和深色系统 UI 拼接时是两块割裂的浅色板。
- 组件层反而是对的：`WidgetTheme.ets:37-47` 有 `ReadTheme.DARK` 分支（`#121212 / #E4E4E4 / #E0916A`），27 个组件文件吃这套；问题是页面绕过组件。

### 5.2 大字体：**会坏在固定高度上**

- `maxFontScale`/`minFontScale`/`followSystemFontScale`：**0 处** → 数字字号一律按 fp 随系统字体缩放（默认行为）。
- 固定高度 `.height(<数字>)` **300 处 / 66 文件**，其中 `32/36/40/44/48/52/56` 共 **174 处（59 文件）**。
- 实例：`config/components/SettingItems.ets` 顶栏标题 `:610` `.fontSize(20)` + 容器 `:621` `.height(56)`；字体放大 1.75× 时文字约 35fp，加上 48×48 返回/占位（`:600-605`、`:616-618`）必然溢出。
- 同类：`TopBar.ets:31-34`（44×44 里放 22fp 图标）、`TinySettingItems.ets:88`/`ConfigNavScreen.ets:55`/`SettingsSearchScreen.ets:90`（`.height(56)`）、`LoadMoreFooter.ets:114,132`（`.height(52)`）。
- `.maxLines(1)` 91 处 + 固定高度 → 大字体下不是重排而是省略号，功能文案直接丢字。

---

## 6. 落地改动点清单（文件级，不含代码）

1. `entry/src/main/ets/ui/widget/WidgetTheme.ets`
   - `WidgetColors` 8 个字段的值由 hex 改为 `$r('sys.color.*')`；返回类型从 `string` 放宽为 `ResourceColor`；
   - 保留 `ReadTheme.EYE` 覆盖（护眼绿系统没有对应 token，显式例外）；
   - `DARK` 分支可整体删除（系统 token 自带深色）；
   - `WidgetTypography` 9 个常量改为 `$r('sys.float.ohos_id_text_size_*')`；
   - `WidgetMetrics` 的 `cardRadius/itemRadius/sheetRadius` 改为 `sys.float.ohos_id_corner_radius_{card,button,dialog}`。
2. `entry/src/main/ets/ui/widget/components/AppText.ets`
   - `fontSize()` 返回 `Resource`；`color` 的默认值改走 `WidgetColors`（系统色）；
   - `lineHeight(this.fontSize() * 1.5)` 在改成 Resource 后无法乘算，改为显式 `lineHeight` 档位或去掉（交给系统行高）。
3. 28 个页面文件（按 §4 顺序）：把裸 `Text(`（708 处 / 58 文件）与 `.fontColor('#…')`（258 处 / 41 文件）替换为 `AppText`/`SettingRows` 等组件；首批 `BookCharacterScreens.ets`、`ReadRecordScreen.ets`、`BookshelfManageScreen.ets`、`BookshelfManagePanel.ets`、`BookInfoSheets.ets`。
4. `entry/src/main/ets/ui/theme/ColorScheme.ets`、`Typography.ets`、`AdaptivePadding.ets`
   - 保留为 M3 数据面（12 套预设是上游逐字数据），但**标注为「主题引擎未接线」**，或在 `ThemeEngine` 增加「系统主题」分支：`getColorScheme` 返回系统 token 引用而不是 hex；
   - `AdaptivePadding` 返回类型改 `Length`，值改 `$r('sys.float.ohos_id_default_padding_*')`。
5. `entry/src/main/ets/ui/main/MainNavigator.ets` + `entry/src/main/ets/pages/Index.ets`
   - `readTheme` 增加系统 `colorMode` 来源：在 `EntryAbility`/`onConfigurationUpdate` 里把系统深浅色写进 `AppStorage 'readTheme'`（或新增 `systemDark` 键），与存盘主题合并；这是深色模式生效的最小改动点。
6. `entry/src/main/ets/entryability/EntryAbility.ets`
   - 保持 `COLOR_MODE_NOT_SET`（跟随系统）；若阶段目标是「先统一浅色」，则显式 `COLOR_MODE_LIGHT`，二者必选其一，不能保持现在「跟随系统但页面不跟随」的矛盾状态。
7. 固定高度清单（174 处）：`config/components/SettingItems.ets:621`、`widget/components/TopBar.ets:31,59`、`widget/components/TinySettingItems.ets:88`、`widget/components/LoadMoreFooter.ets:114,132`、`config/ConfigNavScreen.ets:55` —— 改 `constraintSize({ minHeight })` 或去掉高度，让系统字号决定行高。
8. `entry/src/main/resources/base/element/color.json`（当前只有 `start_window_background`）
   - 不新增语义色（优先 `sys.*`）；仅保留启动背景，避免造第二套主题。

---

## 7. 复算命令（全部在 worktree 根执行）

```bash
cd .dsh-ops/worktrees/m1int

# 颜色：匹配行 / 色值次数 / 文件数 / 去掉主题目录
rg -c "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'                    # 1862
rg --count-matches "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'        # 1989
rg -l "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | wc -l                                             # 80
rg -c "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' -g '!theme/**' | awk -F: '{s+=$2} END{print s}'      # 550
rg -o --no-filename "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | sort | uniq -c | sort -rn | head -15

# 字号 / 圆角 / 间距 / 高度
rg -c "\.fontSize\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'                 # 840
rg -c "\.borderRadius\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'             # 154
rg -c "\.(padding|margin)[A-Za-z]*\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}' # 114
rg -c "(space|Space)\s*:\s*[0-9]+|\.space\(\s*[0-9]+" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}' # 261
rg -c "\.height\(\s*[0-9]+\s*\)" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'              # 300

# 主题入口使用面
rg -c "WidgetColors\.of|WidgetMetrics\.|WidgetTypography\." entry/src/main/ets/ui -g '*.ets' | wc -l              # 27
rg -c "AppText\(|AppTextStyle\." entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'                 # 34
rg -c "\bText\(" entry/src/main/ets/ui -g '*.ets' -g '!widget/**' | awk -F: '{s+=$2} END{print s}'                 # 708

# 系统资源清单（本机 SDK）
grep -c '^        ohos_id_color_' /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/build-tools/ets-loader/sysResource.js
grep -n 'export declare interface Colors' /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/@ohos.arkui.theme.d.ts

# 系统资源取值（base / dark 分区：id → 实际值）
f=/opt/deveco-sdk/openharmony-sdk/26.0.0/previewer/common/resources/entry/resources.txt
sed -n '1395,9058p' $f | grep " 'ohos_id_color_background'\$"    # base: '#ffffffff'
sed -n '9812,10241p' $f | grep " 'ohos_id_color_background'\$"   # dark: '#ff18181a'
```

> 统计口径：`rg -c` = 命中行数，`--count-matches` = 色值出现次数；六位/八位 hex 视为不同 token（`#FFFFFF` 与 `#FFFFFFFF` 分开计），所以「去重 543 种」偏多，但「行数」与「Top 文件」不受影响。
