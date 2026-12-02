# UI 令牌契约（ui/ 唯一取色取尺寸入口）

- 状态：生效（2026-12-01）
- 适用范围：`entry/src/main/ets/ui/**/*.ets`（206 个文件，其中 `ui/theme/**` 26 个）
- 机器判据：`node scripts/check-ui-tokens.mjs`，基线 `scripts/ui-tokens-baseline.json`
- 数字快照：`feat/m1-integration @ 38e8263`，2026-12-01T12:26+08:00
- 本轮快照（令牌补 2 个 + 字面量替换）：工作树未提交，2026-12-01T13:11+08:00 —— hex **84 → 64**（实测替换 12 处 + `WidgetTheme` EYE 8 色登记豁免），明细见 §10
- 依据：`docs/ui-theme-audit.md`（现状与系统资源映射表）、`docs/ui-hds-guidelines.md`（HDS 规范）、`entry/src/main/ets/ui/theme/HosTokens.ets`（令牌定义）

> 并发提示：生成本快照时 `git status` 里仍有 40+ 个 `ui/**` 文件正被其它车道迁移，页面侧数字还在下降。**引用数字必须带快照时间，重跑为准。**

## 0 规则（一句话）

**`ui/` 下除 `ui/theme/**` 外，禁止出现颜色、字号、圆角、间距字面量，一律走 `HosTokens`。**

| 维度 | 违规形态 | 应改成 |
|---|---|---|
| 颜色 | `'#333333'`、`'#FFC0633F'`、`Color.White` | `HosColors.textPrimary`、`HosColors.background` |
| 字号 | `.fontSize(14)` | `HosType.subtitle2` |
| 圆角 | `.borderRadius(12)` | `HosRadius.card` |
| 间距 | `.padding(12)`、`space: 8` | `HosSpacing.md`、`HosSpacing.sm` |

- 透明一律用 `HosColors.transparent`（= `Color.Transparent`）；直写 `Color.Transparent` 仍不计违规（透明不承载主题色），但新代码用令牌——页面不再写 `'#00000000'` 这类字面量。
- `ui/theme/**` 与 §4 登记的文件是例外，不由本规则约束。
- 本规则只管 `ui/`；`ui/` 之外还有 177 值 / 17 文件（快照 12:24），见 §8「未覆盖面」。

## 1 三套令牌的归属裁定

现状（2026-12-01T12:26 快照）：

| 令牌层 | 位置 | 性质 | 谁可以读 | 谁不许读 | 能不能新增颜色 |
|---|---|---|---|---|---|
| ColorScheme + `colorScheme/` 12 预设 + Typography + AdaptivePadding | 上游 `ui/theme/colorScheme/` **12 文件 / 1297 行**（pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`，复算：`git -C /mnt/d/Project/legado-with-MD3 ls-tree -r --name-only <pin> app/src/main/java/io/legado/app/ui/theme/colorScheme` 后逐文件 `git show <pin>:<path> \| wc -l`）；本端数据已落 `ui/theme/ColorSchemeData.ets`（12 套 × **47 个 ColorScheme 构造参数** × 明暗 = 1128 值，生成物，见 §1 裁定四） | `theme/**` 内部（ThemeEngine / ThemeResolver / UserCustomTheme / ColorPickerSheet）+ 配置页 4 处 import | 页面与组件 | **不能** |
| WidgetTheme（WidgetColors / WidgetTypography / WidgetMetrics / WidgetRadius / WidgetShadow） | `ui/widget/WidgetTheme.ets`（111 行） | **HosTokens 的适配层** | 既有 36 个调用点（兼容期）+ 组件内部 | 新代码；页面新逻辑 | **不能**（EYE 8 色下一步上移） |
| HosTokens（7 类 73 导出） | `ui/theme/HosTokens.ets` | **唯一真源** | 全部页面 / 组件 | — | **只能加到这里** |

### 裁定一：ColorScheme 是数据面，不是 UI 取色入口

- 12 套预设是上游 `ThemeColorSchemeOverride` 的逐字数据，主题引擎按预设取色；它回答「用户选了哪套主题」，不回答「这个标题用什么颜色」。
- 页面里 `import ColorScheme` 一律违规。现在全仓只有 4 处 theme 外 import（`config/themeConfig/ThemeConfigScreen.ets` 1 处、`config/components/SettingItems.ets` 3 处），保持不再增加。
- 不得新增角色、不得新增预设、不得把页面 hex 塞进预设。**新增颜色不属于这一层。**

### 裁定二：WidgetTheme 是适配层，不是第二套令牌

- 8 个颜色字段已委托 `HosColors.*`；`WidgetTypography` / `WidgetMetrics` 是 `HosType` / `HosSizes` 的数值镜像（保留 number，因为组件里有 `size / 2`、`fontSize * 1.5` 之类算术语）。
- 现在仍有 36 个文件 import 它（`widget/` 144 处、`main/` 37 处、`theme/` 2 处）——这是**兼容面**：既有调用点允许继续用，**不允许新增**；页面新写颜色直接用 `HosColors`。
- 适配层里不得再出现 hex：唯一例外是 EYE 护眼档 8 色（系统色板没有对应档）。下一步应上移到 HosTokens（如 `HosEye`），迁完从基线里消失。
  2026-12-01 该 8 色已按 §4 登记进基线白名单（`widget/WidgetTheme.ets`），不再计入页面残留；白名单条目只覆盖 EYE 档，新增其它 hex 仍按违规处理。
- 目标态：WidgetTheme 只剩「类型放宽 + 数值镜像 + 兼容 `of(theme)` 形状」，所有颜色定义都在 HosTokens。

### 裁定四：预设数据与主题引擎分开落地（2026-12-02）

- **命名口径**：上游每套色板是 `lightColorScheme(...)` / `darkColorScheme(...)` 各 **47 个构造参数**；`LegadoColorScheme` 的 58 个字段里多出的 11 个（customBg/customFont/customTopBar/customNavBar/surfaceInput 等）是引擎派生值，**不算预设数据**，不进数据表。
- **数据面（本批已落）**：`entry/src/main/ets/ui/theme/ColorSchemeData.ets` 由 `scripts/gen-color-scheme.mjs` 从上游 12 个 `.kt` 生成，12 × 47 × 2 = **1128 值**，golden 见 `cases/color-scheme-presets`（`node cases/color-scheme-presets/run.mjs --json`，判据 `totalItems=1128`、`missing=0`）。
- **引擎层（另卡，未落）**：①`AppThemeMode → 预设`的选表（上游 `ThemeEngine.kt` 157 行）；②`47 参数 → 组件取色`的分发——Compose 里由 `MaterialTheme` 自动下发，ArkUI 需双轨：系统语义色组件走 `@ohos.arkui.theme` 的 `WithTheme({theme, colorMode})`（作用域）/ `ThemeControl.setDefaultTheme`（全局，SDK `@ohos.arkui.theme.d.ts:728` @since 12），自有 `HosTokens` 组件需让令牌读当前调色板；③ThemeSettings 12 槽覆盖（`ThemeColorSchemeOverride.kt` 264 行）与纯黑/背景图压暗（`OpaqueColorScheme.kt` 53 行）。
- **不做**：`PaletteStyle`（tonalSpot 等 9 个值是 materialkolor 的**算法**参数，需 HCT 色彩引擎，非数据表）与 Dynamic/Custom 两种种子色模式——不列入缺口。

### 裁定三：HosTokens 是唯一真源

- **以后新增颜色、字号、圆角、间距只能加到 `HosTokens`**，不许加在页面、组件、WidgetTheme、ColorScheme。
- 命名只描述用途（`textSecondary`），不描述色相（`gray888`）。
- 取值必须 `$r('sys.color.*')` / `$r('sys.float.*')`；系统无对应值时写进文件头「已知例外」，并进 §4 例外表。
- 页面 / 组件只从 `theme/HosTokens` 取值，不写 `$r('sys.*')` 字面量（改名只动令牌层一处）。

## 2 新增颜色 / 字号 / 圆角 / 间距的唯一路径

1. 先在 `HosTokens` 找现成语义名，不要先写再补。
2. 没有就在对应类加一行 `static readonly xxx: ResourceColor/Resource = $r('...')`，行尾注释写 base/dark 值（照现有风格）。
3. 系统确实没有（护眼绿、封面调色板这类）→ 登记到 §4 例外表，不要塞进 HosTokens 当「令牌」。
4. 页面改为引用；跑 `node scripts/check-ui-tokens.mjs`；基线数字不应变化（新增令牌本身不增加字面量）。

### 2.1 两个「系统无对应值」的令牌（2026-12-01 新增）

| 令牌 | 取值 | 依据 | 深色行为 |
|---|---|---|---|
| `HosColors.success` | `#4C9A4C`（常量，非 `$r()`） | **系统没有 success 语义色**：`sysResource.js` 的 `color` 段 463 个 `ohos_id_color_*` 名字里按 `green|positive|success|confirm` grep = **0 命中**。色板里的绿都是非语义槽位（`palette4` base #ff47cc47 / `palette_aux4` base #ff92c48d / `connected` base #ff00cb87），前两者压在白底文字上实测对比度 2.10:1 / 1.89:1（WCAG 正文 4.5:1、UI 3:1），不可用作状态文字；`connected` 是「网络已连接」青语义，借来会改观感。基准值取页面原用的 `#4C9A4C`，把另一处 `#5C8A5C` 统一到同一档 | **深浅色同值**（同一常量，不随主题切换）。实测对比度：白底 3.48:1 / 暗卡片 #2e3033 3.80:1 / 暗页面 #18181a 5.09:1 / 浅次面 #f1f3f5 3.13:1 —— 四档均 ≥3:1 |
| `HosColors.transparent` | `Color.Transparent`（ArkUI 枚举） | 「不铺底」不该写 hex；系统没有名为 transparent 的 `sys.color.*`，`Color.Transparent` 是枚举而非资源，故由令牌层导出 | **深浅色同值**（透明两端一致） |

两条都写在 `HosTokens` 类内并在文件头「已知例外」注明「此值在深浅色下相同」，符合 §1 裁定三「取值必须系统资源、系统无对应值的登记例外」。替换覆盖 `'#00000000'` 10 处（`ui/`）与状态绿 2 处，见 §10。

## 3 迁移优先级（按残留数）

快照（2026-12-01T13:11）：**67 个文件仍有残留、合计 464 处**（hex 64 / 字号 168 / 圆角 47 / 间距 185）；其余 110 个判定文件已经为 0；另 29 个文件按 §4 豁免。下表 Top15 仍是 12:26 快照，数字以重跑为准。

| # | 文件（`ui/` 下） | 颜色 | 字号 | 圆角 | 间距 | 合计 |
|---|---|---|---|---|---|---|
| 1 | `main/bookshelf/BookshelfManagePanel.ets` | 37 | 33 | 0 | 3 | 73 |
| 2 | `main/bookshelf/BookshelfScreen.ets` | 0 | 10 | 3 | 19 | 32 |
| 3 | `rss/article/RssArticlesView.ets` | 0 | 15 | 7 | 6 | 28 |
| 4 | `main/bookshelf/BookshelfRouteScreen.ets` | 12 | 4 | 1 | 4 | 21 |
| 5 | `book/toc/BookTocScreen.ets` | 0 | 17 | 1 | 0 | 18 |
| 6 | `config/components/SettingItems.ets` | 0 | 16 | 1 | 0 | 17 |
| 7 | `main/bookshelf/BookItem.ets` | 0 | 6 | 4 | 6 | 16 |
| 8 | `widget/components/CompactSettingItems.ets` | 0 | 3 | 5 | 8 | 16 |
| 9 | `ai/chat/AiGeneratedMessageContent.ets` | 0 | 7 | 2 | 5 | 14 |
| 10 | `book/readaloud/ReadAloudRouteScreen.ets` | 3 | 0 | 0 | 9 | 12 |
| 11 | `book/source/manage/BookSourceManageView.ets` | 1 | 1 | 3 | 7 | 12 |
| 12 | `rss/article/RssSortView.ets` | 0 | 8 | 1 | 3 | 12 |
| 13 | `rss/read/RssReadView.ets` | 0 | 6 | 0 | 5 | 11 |
| 14 | `book/search/BookSearchScreen.ets` | 6 | 0 | 3 | 1 | 10 |
| 15 | `book/search/ScopeSelectSheet.ets` | 0 | 7 | 0 | 3 | 10 |

**下一个该迁的文件：`ui/main/bookshelf/BookshelfManagePanel.ets`（73 处：色 37 / 字号 33 / 间距 3）。**
它是书架管理面板，也是审计里「最影响观感」的第 4 项；迁完基线可收紧约 15%（73/484）。

> 排名按合计 = 颜色 + 字号 + 圆角 + 间距。同分时颜色权重最高：它是深色模式失效的直接原因。

## 4 例外登记表（白名单）

| 登记项 | 文件 / 目录 | 理由 | 登记日期 | 复核日期 |
|---|---|---|---|---|
| `theme/**` | `ui/theme/**`（26 文件，1326 值） | 令牌定义与上游 M3 色板本体，不是页面取色点；HosTokens 的 base/dark 说明注释也在这里 | 2026-12-01 | 2027-06-01 |
| `book/manga/MangaReaderView.ets` | `ui/book/manga/MangaReaderView.ets`（6 值） | 漫画页在页面位图上叠**半透明白色**遮罩（页码底、工具栏浮层）与黑色压暗层，取值必须与图片亮度成对出现。系统 mask **只有黑色档**（`mask_light` #66000000 / `mask_regular` #99000000 / `mask_thick` #cc000000），**没有白色档**；压成不透明令牌会把白色遮罩变成实色块，直接改变视觉（白字/黑字可读性反转） | 2026-12-01 | 2027-06-01 |
| `widget/WidgetTheme.ets` | `ui/widget/WidgetTheme.ets`（8 值） | 适配层的 **EYE 护眼档整档 8 色**（#CCE8CF / #DBEFDE / #C9E3CC / #2B3A2B / #5F6E5F / #4C7A4C / #B6CFB9 + 护眼红 #B23A3A）：护眼模式是**产品自定义档位**，系统色板无对应档（`sysResource.js` 的 463 个 `ohos_id_color_*` 里没有 eye / 护眼 / paper 语义），无法用 `sys.color.*` 表达；其余档位（LIGHT/DARK 与 12 套预设）已全部委托 HosTokens。本条只覆盖 EYE 档，新增任何其它 hex 按违规处理；首选终态是上移到 `HosEye`，迁完删除本条 | 2026-12-01 | 2027-06-01 |
| `book/info/BookInfoScreen.ets` | `ui/book/info/BookInfoScreen.ets`（10 值） | 详情页从封面位图取主色生成调色板（亮/暗两套对比色 + 遮罩），颜色运行时由图片决定，无法写成静态令牌 | 2026-12-01 | 2027-06-01 |

规则：

- 例外只登记在 `scripts/ui-tokens-baseline.json` 的 `whitelist`（脚本读它），并同步本表；**未登记 = 违规**。
- 理由必须是「为什么系统令牌不行」的具体理由，不接受「先这样」。复核日期到期未续期，按违规处理。
- 迁移顺序：先把该文件降到 0 → 再删白名单条目 → 再 `--write-baseline`（直接删会因「现有基线 > 0」被脚本拒绝写松，这是故意的）。

## 5 门禁接入：独立脚本，进 PR 检查（2026-12-02 修订）

**判断：做成独立脚本 `scripts/check-ui-tokens.mjs`，注册进 `.github/workflows/pr-checks.yml` 的 `cheap-checks` job；
仍不注册进 `precommit` / `release` gate。**

2026-12-02 变更：此前只做独立脚本、不进 CI，实测结果是**没人跑**——基线从 0 涨到 29 处超基线，
新写的屏持续制造字面量。用户裁定「清到绿后立刻进 CI」。进 CI 的理由是「不跑等于没有」，
不进 commit/release gate 的理由不变（债务棘轮不是 fail-closed 强契约）。

理由：

1. **判据性质不同**：现有 gate（`harmony-reach`、`harmony-slice`）是 fail-closed 强契约（`arktsErrors === 0`、切片全 PASS），要么 0 要么红；本检查是**债务棘轮**——允许存量残留，只禁止变多。放进 commit 会让每次提交被 71 个文件的存量数字牵连；放进 release 会把「基线还没收紧到 0」当成合并阻塞，与「先降后紧」的节奏冲突。
2. **成本低、随时可跑**：纯 `node:fs` 扫 206 个文件，< 1 秒，不需要 hvigor / 设备。每次 UI 提交前跑即可，不必占 gate 位。
3. **先例一致**：`scripts/ui/check-ui-contract.mjs`、`scripts/ui/check-ui-layout.mjs` 也都是独立脚本，未注册 gate。
4. **升级路径明确**：等基线降到接近 0（例如 hex = 0、字号 = 0）再考虑注册为 `manual` 或 `release` gate；那时「只降不升」的语义已由基线文件承担。

直接可跑的命令：

```bash
# 人读摘要（默认 Top 10）
node scripts/check-ui-tokens.mjs

# 机读（CI / PR 贴数字）
node scripts/check-ui-tokens.mjs --json --report .tmp-work/ui-tokens.json

# 迁移后收紧基线（检测到任何指标变大就 exit 1）
node scripts/check-ui-tokens.mjs --write-baseline
```

跑法约定：

- **每次改 `ui/**` 的提交前跑一次**；PR 里贴 `totals` 与 `overages`（没有 overages 就写 PASS）。
- **不进合并门禁**：`flow gate run harmony-reach` / `harmony-slice` 不调用它，它红了也不阻塞合并；但红了要当新增债务处理（谁写进去谁迁掉，或走 §6 的 `--allow-increase` 并写明理由）。
- 将来若注册成 gate（需 Lead 决定；`agents/gates/` 不在本文件写域内），step 形如：

```json
{
  "id": "ui-tokens",
  "title": "UI 令牌基线（只降不升）",
  "phase": "manual",
  "enabled": false,
  "steps": [
    { "id": "baseline", "run": "node scripts/check-ui-tokens.mjs", "expect": "exit 0", "timeoutSeconds": 120 }
  ]
}
```

## 6 基线维护（棘轮，只降不升）

- 判据：`current[file][metric] <= baseline.files[file][metric]`；基线里没有的文件按 0 算（**新文件一进来就必须用令牌**）。
- 只降不升：`--write-baseline` 检测到任一指标变大 → 打印「哪个文件哪个指标 旧 → 新」并 exit 1；确认要有意放宽才 `--allow-increase`，并在提交信息写明理由。
- 收紧流程：迁一个文件 → 跑脚本看「可收紧」→ `--write-baseline` → `git diff scripts/ui-tokens-baseline.json` 只应出现下调 → 与迁移同批提交。
- **禁止手改基线数字**（必须由脚本从实跑结果生成）；白名单条目可以手改（删例外），改完重跑 `--write-baseline`。
- 并发：多个车道同时迁 `ui/` 时，基线取最后一次生成；两份冲突时取更严（数字更低）的那份。
- 基线与代码同批提交，别攒到最后：否则下一个人的实跑会直接红。

## 7 输出与退出码

人读摘要：总数（值 / 行 / 去重）、字号 / 圆角 / 间距分布、豁免统计、Top 文件、超基线明细（文件 + 指标 现>基线 (+N)）、可收紧项。

`--json`：`pass`、`exitCode`、`totals`、`baselineTotals`、`deltas`、`distributions`、`overages`、`tightening`、`files`、`exempt`、`whitelist`。

`--report <file>`：把 JSON 写文件（stdout 只留一行提示）。`--details`：摘要附带前 40 条 hex 明细（`文件:行号 值`）。

退出码：`0` = 未超基线；`1` = 有文件超基线（或首次无基线）；`2` = 用法 / 前置错误（扫描目录不存在、基线 JSON 解析失败）。

## 8 统计口径与已知盲区

- **只数代码、不数注释**：注释里的 hex（HosTokens 头部的 base/dark 说明）不计。快照（2026-12-01T13:11）：豁免目录 1335 值、页面残留 64 值，其余在注释里；`ui/` 正被并发迁移，重跑为准。
- **只数「整串 hex」**：`'#FFFFFF'` 计入；`'rgba(…)'`、`'#FFFFFF' + alpha`、模板插值、把 `#FFFFFF` 拼进长字符串都不计（已知盲区）。
- **条件表达式不计**：`.fontSize(x ? 12 : 14)` 这类不匹配（已知盲区；目前数量少）。
- `space: 0` 计为间距字面量（0 也是字面量；批量归零时一次清掉）。
- `Color.Transparent` 不计；其余 `Color.*` 计入（当前含 Transparent 共 18 处，非 Transparent 已为 0）。
- **未覆盖面**：门禁只扫 `ui/`。`ui/` 之外（`view/`、`help/`、`data/` 等）还有 177 值 / 17 文件（快照 12:24），其中 `view/SourceSearchView.ets` 36、`help/DefaultData.ets` 26。扩面前先确认这些目录的写域归属，不要在别人的车道上改。
- **数字会变**：本页所有数字是 2026-12-01T12:26 快照；ui 有并发迁移，重跑会下降。

## 9 复算命令

```bash
# 主判据
node scripts/check-ui-tokens.mjs --json --report .tmp-work/ui-tokens.json

# 与 rg 交叉核对（任意匹配，含注释）：1457（12:26 快照）
rg --count-matches "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'

# 只看基线判定
node scripts/check-ui-tokens.mjs --top 5; echo $?
```

## 10 变更记录

| 日期 | 变更 |
|---|---|
| 2026-12-02 | 新增「裁定四：预设数据与主题引擎分开落地」；§1 表内数字按实测校正为 `colorScheme/` **12 文件 / 1297 行**（原写「26 文件 / 1312 行」）并改称「47 个 ColorScheme 构造参数」；新增数据面产物 `ui/theme/ColorSchemeData.ets`（1128 值，由 `scripts/gen-color-scheme.mjs` 生成）与 golden `cases/color-scheme-presets`（3 阶段 / 1128 项逐值相等） |
| 2026-12-01 | 建立契约、扫描器与基线（84 色值 / 168 字号 / 47 圆角 / 185 间距，豁免 28 文件）；裁定三套令牌归属 |
| 2026-12-01T13:11 | 补 `success` / `transparent` 两个令牌（§2.1）；替换 `'#00000000'` 10 处（SplicedColumnGroup:48 / SettingItems:118 / SearchBars:78,141 / SearchableSetting:116 / ListScaffold:98 / AppCheckbox:40 / ReadAloudRouteScreen:380,716,854）与状态绿 2 处（ExploreRouteScreen:164 `#5C8A5C` → success、BookSourceManageView:911 `#4C9A4C` → success）；基线 84 → **64**（替换 −12，`WidgetTheme` EYE 8 色登记豁免 −8），文件 71 → 67，豁免 28 → 29。另：`TinySettingItems.ets:418` 的 `@Prop colorValue: string = '#00000000'` 是 `string` 形态无法改 `ResourceColor`，`view/` 两处（SourceSearchView:1239、BookSourceEditView:470）在门禁覆盖面外，均未动 |
