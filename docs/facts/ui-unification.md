# 证据页：UI 统一化（本轮：三套令牌 → 唯一真源 HosTokens）

树 sha：`m1int @ 2c4036e`（`git rev-parse --short=7 HEAD`；本文档改动**未提交**）｜日期：2026-12-01（采集 13:22–13:30 +08:00）｜状态：**实测**（§2 门禁为实跑；构建读数是 `a341a2e` 提交正文记录，本轮未重跑 hvigor；深色模式/大字体未验成，见 §8）｜设备：`127.0.0.1:5555`，`emulator 7.0.0.107(SP8DEVC00E999R4P11)`（API 26），bundle `io.legato.kazusa`｜设备取证方式：`hdc` + `uitest dumpLayout`（与 `docs/facts/device-shelf-check.md` 同一台模拟器；本页不重复其设备读数）｜符号证据：`node scripts/check-ui-tokens.mjs`、`git log -1 <sha>`、`grep -c`（命令见 §6）

> **2026-12-01T16:10 追加（不改写上文）**：§8 的深色模式 / 大字体 / 底栏 TAB 三条已被设备复验关闭，书架与详情页交互另有读数，全部数字进 §8.1；表头「深色模式/大字体未验成」记的是 13:22 时点口径，未回改。另新增 §9：**设备色表 ≠ previewer 的 `resources.txt`**（本轮挖出的工具事实）。另：§8.1 #1「冷启动暗色白帧」**已定因**——白帧由系统启动窗所画，应用侧无解，见 §8.1.1 与 `known-deviations.md` 设计缺口节（该条已从「待修」改判为平台边界、已登记）。
>
> 关联页：起点 = `docs/ui-theme-audit.md`（只读审计，2026-12-01）｜契约 = `docs/ui-token-contract.md`｜施工口径 = `docs/ui-baseline.md`｜书架设备点检 = `docs/facts/device-shelf-check.md`（本页不重复其设备读数）。
> 口径提示：本页「值」= 门禁 `totals.hex`（去空白后的 hex 出现次数）；「行」= 命中行数；「种」= 去重写法。三者不可互换，也不与 `rg` 的原始匹配数直接比（二者统计对象不同，§6 给了两者的对照命令）。

> **校订（2026-12-15，#327）**：本页与 §6 命令里的 `scripts/check-ui-tokens.mjs` 已在 2026-12-13（#183）与旧 kit 门禁合并为 `scripts/check-ui.mjs`（基线文件 `scripts/ui-baseline.json`，只统计 hex/colorEnum 两族，字号/圆角/间距几何已解禁不再统计）。按 `docs/facts/README.md`「原始命令与读数一字不改」的约定，本页正文命令与数字**原文保留、不逐处替换**；引用 §2 的几何读数时须知口径已变。

## 1 起点（审计读数，`docs/ui-theme-audit.md`）

| 指标 | 读数 | 审计位置 |
|---|---|---|
| 硬编码颜色（匹配行 / 文件） | **1,862 行 / 80 个文件** | L14 |
| 硬编码颜色（色值出现次数） | **1,989 次**，去重 **543 种** | L15 |
| 其中页面/组件侧（不含 `ui/theme/`） | **550 行 / 61 文件 / 82 种** | L16 |
| 字号字面量 `.fontSize(<数字>)` | **840 处 / 71 文件 / 18 档** | L17 |
| 圆角字面量 `.borderRadius(<数字>)` | **154 处 / 61 文件 / 12 档主要取值**（另有 5 行落在其他取值） | L18 |
| 间距字面量（`padding`/`margin` + `space`） | 114 处 / 261 行 | L19–L20 |
| `$r('sys.color.*')` / `$r('sys.float.*')` | **0 处** | L21 |
| 三套令牌并存 | `ColorScheme` **47 角色 + 12 预设**，页面 **0 引用**；`WidgetTheme` 8 角色被 **27 个文件**引用；页面字面量 **550 行** | L26–L27、L129、L134、L139 |

审计口径说明（L330）：`rg -c` 数命中行、`--count-matches` 数色值；六位与八位 hex 视为不同 token（`#FFFFFF` 与 `#FFFFFFFF` 分开计），所以「543 种」偏多，但行数与 Top 文件不受影响。

## 2 终点（本轮门禁实跑，`2c4036e` 工作树）

命令：`node scripts/check-ui-tokens.mjs`（扫描 `entry/src/main/ets/ui/**/*.ets`，204 个 `.ets`，豁免 29 个）

| 指标 | 本轮读数 | 对比基线 |
|---|---|---|
| 硬编码颜色 | **15 值 / 5 行 / 去重 13 种** | `=基线`（基线 `totals.hex=15`） |
| 字号字面量 | **131 处 / 15 档** | `=基线` |
| 圆角字面量 | **46 处 / 15 档** | `=基线` |
| 间距字面量 | **178 处** | `=基线` |
| `Color` 枚举 | 0 处（不含 `Transparent`；含则共 16 处） | `=基线` |
| 令牌引用 | **55 文件 / 1,528 处 `Hos*`** | 迁移进度，不计判定 |
| 豁免 | **29 文件 / 1,335 值 / 0 字号** | 白名单见 §5 |
| 判定 | **PASS（exit 0）**「没有任何文件超过基线」 | — |

基线文件 `scripts/ui-tokens-baseline.json`：`totals={hex:15,fontSize:131,radius:46,colorEnum:0,spacing:178}`、`files` 65 条、`whitelist` 4 条。

15 个残留 hex 的落点（脚本 Top 10 摘要，可复算）：`book/search/BookSearchScreen.ets` 6、`widget/components/BookCoverView.ets` 6、`book/readRecord/ReadRecordScreen.ets` 1、`widget/WidgetGalleryScreen.ets` 1、`widget/components/TinySettingItems.ets` 1 —— 合计 15 值 / 5 文件。

构建：`scripts/build.sh` **BUILD SUCCESSFUL**（`a341a2e` 提交正文记录；本轮未重跑 hvigor，见 §8）。

口径沿革（同一批数字的三个时点，**不要混用**）：

| 时点 | hex | 字号 | 圆角 | 间距 | 有残留文件数 | 出处 |
|---|---|---|---|---|---|---|
| 建线时 | 84 值 | 168 处 | 47 处 | 185 处 | 71 | `docs/ui-token-contract.md` §10 |
| 2026-12-01T13:11（补 success/transparent 后） | 64 值 | 168 处 | 47 处 | 185 处 | 67 | 同上 §3（**该表未再回刷，已落后**） |
| 本轮实跑（`2c4036e`，13:28） | **15 值** | **131 处** | **46 处** | **178 处** | **65** | `scripts/ui-tokens-baseline.json` + §4 原始输出 |

> 引用规则：「168/47」是 **13:11 快照**，不是当前值；当前值是 131/46（已随迁移收紧）。契约 §3 的 Top15 表与 464 处合计**尚未回刷**，以本节下行为准。

## 3 手段（五步，按提交顺序）

### 3.1 建唯一真源 `ui/theme/HosTokens.ets`

- 245 行 / **7 个 token 类**（`HosColors` :45、`HosType` :123、`HosFontPx` :154、`HosRadius` :169、`HosSpacing` :190、`HosSizes` :212、`HosShadow` :231）。
- **73 个 `static readonly` 导出**，构成实测拆分：
  - **25** 个 `$r('sys.color.*')`（语义色，深浅色由资源 dark 分区覆盖）；
  - **23** 个 `$r('sys.float.*')`（圆角/尺寸，跟随系统）；
  - **23** 个 `number`（`HosFontPx` / `HosSpacing` / `HosSizes` 的数值镜像，不是 `$r()`，因为组件里有 `size / 2`、`fontSize * 1.5` 之类算术语）；
  - **2** 个登记例外：`success`（`#4C9A4C` 常量，系统没有 success 语义色）、`transparent`（`Color.Transparent` 枚举，不是资源）。
  - 逐条判据命令见 §6 命令 ④。**「73 导出全部是 `sys.color/sys.float`」不成立**：只有 48 条走系统资源。
- 取值来源写死在本文件头注（L24–L27）：`sysResource.js`（SDK 26.0.0）取名，`previewer/common/resources/entry/resources.txt` 取 base/dark 两值，行尾注释标 base/dark。

### 3.2 `WidgetTheme` 改适配层

- 8 个颜色字段委托 `HosColors.*`；`WidgetTypography`/`WidgetMetrics` 保留 `number` 形态（数值 = 令牌 base 分区镜像）。
- 兼容面 **36 个 import**（`widget/` 144 处、`main/` 37 处、`theme/` 2 处）：既有调用点可用，**不许新增**。
- 唯一保留的 hex 是 **EYE 护眼档 8 色**（系统色板无护眼档），已登记白名单，见 §5。

### 3.3 页面迁移

- `a341a2e`：页面/组件侧硬编码颜色 **251 行 / 51 文件 → 36 行 / 17 文件**；`constraintSize` 4 → 137；9 个 main 页面各自抄的三档色表收敛到 `WidgetColors.of(theme)`（EYE 例外只留适配层一处）；「含硬编码色且不读 theme 的页面」**12 个 → 0 个**。
- 本轮继续收敛到 §2 的 **15 值 / 5 行 / 13 种**（=基线）。

### 3.4 机械门禁 `check-ui-tokens` + 基线棘轮 + 契约

- 脚本 `scripts/check-ui-tokens.mjs`（纯 `node:fs` 扫 204 文件，< 1 秒）、基线 `scripts/ui-tokens-baseline.json`、契约 `docs/ui-token-contract.md`。
- 判据：`current[file][metric] <= baseline.files[file][metric]`，基线里没有的文件按 0 算（新文件一进来就必须用令牌）；`--write-baseline` 检测到任一指标变大即 exit 1（`--allow-increase` 才放宽）。
- **不进合并门禁**（`harmony-reach`/`harmony-slice` 不调用它），定位是「债务棘轮」而不是 fail-closed 契约（契约 §5 给了四条理由）。
- 退出码：0 = 未超基线；1 = 有文件超基线（或首次无基线）；2 = 用法/前置错误。

### 3.5 删死代码（`af4441b`）

按可达图删除 **7 个文件 / 5,692 行**（`git show --stat` 逐行相加：749+513+554+1308+505+479+1584 = 5,692）：

| 文件 | 行数 | 死因 |
|---|---|---|
| `ui/main/bookshelf/BookshelfManagePanel.ets` | 749 | `MainScreen` `USE_NEW_BOOKSHELF = true`，旧书架面板不可达 |
| `ui/main/bookshelf/BookshelfRouteScreen.ets` | 513 | 同上（旧书架路由屏） |
| `view/BookInfoView.ets` | 554 | 被 `ui/book/info/` 新屏取代 |
| `view/BookSourceEditView.ets` | 1308 | 被 `ui/book/source/` 新屏取代 |
| `view/BookSourceView.ets` | 505 | 同上 |
| `view/BookshelfView.ets` | 479 | 被 `ui/main/bookshelf/` 取代 |
| `view/SourceSearchView.ets` | 1584 | 被 `ui/book/search/` 取代 |

同提交新增 `scripts/deadcode-reachability.mjs`（184 行）并收口 `USE_NEW_BOOKSHELF`。

## 4 门禁输出（原始摘录，2026-12-01T13:28）

```text
UI 令牌检查 —— 2026-12-01   entry/src/main/ets/ui/**/*.ets（204 个 .ets，豁免 29 个）

硬编码颜色         15 值 / 5 行 / 去重 13 种                  (=基线)
字号字面量         131 处 / 15 档                          (=基线)   12x36 14x21 15x14 11x12 16x10 13x9
圆角字面量         46 处 / 15 档                           (=基线)   10x10 8x8 19x5 4x3 12x3 13x3
Color 枚举      0 处（不含 Transparent；含则共 16 处）          (=基线)
间距字面量         178 处                                 (=基线)   12x35 0x23 8x21 6x20 2x17 16x16
令牌引用          55 文件 / 1528 处 Hos*                   （迁移进度）
豁免            29 文件 / 1335 值 / 0 字号（白名单见基线文件与契约 §4）

基线判定：PASS（没有任何文件超过基线）
结果：PASS（exit 0）
```

## 5 例外登记（白名单 4 条，`whitelist` + 契约 §4）

| 登记项 | 值数 | 理由（为什么系统令牌不行） | 复核日期 |
|---|---|---|---|
| `theme/**` | 1,335 | 令牌层本体：`ColorScheme` 47 角色 + 12 预设 + `Typography` 是上游 M3 逐字数据面，不是页面取色点 | 2027-06-01 |
| `book/manga/MangaReaderView.ets` | 6 | 漫画页在**页面位图**上叠**半透明白**遮罩（页码底、工具栏浮层）：系统 mask **只有黑色档**（`mask_light #66000000` / `mask_regular #99000000` / `mask_thick #cc000000`），**没有白色档**；压成不透明令牌会把白色遮罩变实色块，白字/黑字可读性反转 | 2027-06-01 |
| `widget/WidgetTheme.ets` | 8 | **EYE 护眼档整档 8 色**：7 绿（`#CCE8CF`/`#DBEFDE`/`#C9E3CC`/`#2B3A2B`/`#5F6E5F`/`#4C7A4C`/`#B6CFB9`）+ 1 护眼红 `#B23A3A`；护眼是产品自定义档位，`sysResource.js` 的 463 个 `ohos_id_color_*` 里没有 eye/护眼/paper 语义 | 2027-06-01 |
| `book/info/BookInfoScreen.ets` | 10 | 详情页从封面位图取主色生成调色板（亮/暗两套对比色 + 遮罩），颜色运行时由图片决定 | 2027-06-01 |

规则：未登记 = 违规；理由必须是「为什么系统令牌不行」；到期未续期按违规处理；迁到 0 后先删条目再 `--write-baseline`（直接删会被脚本拒绝写松）。

## 6 复算命令

```bash
# ① 门禁（人读）
node scripts/check-ui-tokens.mjs; echo "RC=$?"                       # 期望 PASS / RC=0

# ② 机读 + 报告
node scripts/check-ui-tokens.mjs --json --report .tmp-work/ui-tokens.json

# ③ 基线现值（应与 §2 一致）
node -e "const b=require('./scripts/ui-tokens-baseline.json');console.log(JSON.stringify(b.totals))"

# ④ HosTokens 构成（73 = 25 sys.color + 23 sys.float + 23 number + 2 例外）
f=entry/src/main/ets/ui/theme/HosTokens.ets; d=$(grep -E '^\s+static readonly' $f)
echo "total $(echo "$d" | wc -l) | sys.color $(echo "$d" | grep -c 'sys\.color') | sys.float $(echo "$d" | grep -c 'sys\.float') | number $(echo "$d" | grep -cE ': number = [0-9]')"

# ⑤ 死代码删除行数
git show --stat --format='' af4441b | grep -E '\|\s+[0-9]+ -+$'

# ⑥ 与 rg 交叉核对（任意匹配、含注释；与本页口径不同，只看量级）
rg --count-matches "#[0-9a-fA-F]{3,8}\b" entry/src/main/ets/ui -g '*.ets' | awk -F: '{s+=$2} END{print s}'

# ⑦ 提交正文（书架重做 / 类型错误 / 底栏）
git log -1 --format='%s%n%b' 10a8601; git log -1 --format='%s%n%b' 2fbfb28; git log -1 --format='%s%n%b' a341a2e
```

## 7 书架重做（`10a8601` / `2fbfb28`，M2 前端面）

提交 `10a8601`「书架按上游骨架重做（位置/交互/密度对齐）+ 修恒空态」逐条对齐（8 个功能点）：

| 功能点 | 本轮实现（提交正文口径） |
|---|---|
| 点击 | 书卡 → 进**阅读器**，按类型分派 `READ_BOOK`/`READ_MANGA`/`READ_ALOUD` |
| 长按 | → **书籍详情**（原实现与点击反了，本轮纠正） |
| 编辑入口 | `⋮` → 选择模式；编辑操作整组移到顶栏（✕ + 全选/反选/下载/移入分组/删除，私密按上游门控） |
| 顶栏 | 常态只留**搜索 + ⋮ 两个图标**（导入移进菜单）；搜索点击 = 全局搜索页、长按 = 内联筛选条 |
| 分组条 | 改 `AppTabRow`（`Scroll`+`Row` 左对齐可横滑、标签只写分组名），去掉居中下划线 `Tabs` 与数量后缀；分页交 `Swiper` |
| 网格 | **8×8** 间距，内容留白 8 |
| 封面 | **5:7** 比例，圆角 4 |
| 书名 | 居中，**2 行** |

- 自检：标准组件命中 12 / 深嵌套 0 / `SymbolGlyph` 13 个图标名逐个在 `sysResource.js` 验证；本页 hex 0 处。
- 设备实测：冷启动后书架出书（此前恒空态）。
- `2fbfb28` 三处设备实测缺陷修正：顶栏标题贴左边缘被裁（`TITLE_PAD_LEFT=20`，HDS 页面边距）+ 分组条 `STRIP_PAD_LEFT=8+12`；分组条指示器改「与 tab 等宽 3vp 贴底细线、未选中同宽透明、字重统一 Medium」；⋮ 图标本 SDK 无裸三点 → 改 `ellipsis_circle`（回退路径记 `PORTING` §6.8③）。

### 7.1 修的真 bug（三条）

1. **书架恒空态**：真因是 `@State` 对象引用不换（页面持有 ViewModel 同一 state 实例，原地改字段不触发重渲染），**不是分组过滤**；修法 `@State sources + snapshotState()` 换新实例 + `shelfRefreshTick @Watch`。
2. **底栏选中态**：上游选中态**没有** 16×3 的下划线横条——`FloatingBottomBar.kt:177` 的 `indicatorColor = Color.Black/White.copy(alpha = 0.1f)` 是**自绘胶囊底块**（`:495` `ContinuousCapsule`，宽 `:498`）；本端原实现用 `Row().width(16).height(3).borderRadius(2)` 自绘横条（`a341a2e` 删除），并删 3 个 hex 方法（`#C0633F`/`#FFFFFF`/`#8A8A8A`）；现由 `AppBottomBar` 的 `AppBottomBarItem`（109 行，整项 `Button` 承载 + `SymbolGlyph` 24vp + 文字 12fp + `accessibilityText`）承载。
3. **23 条 `HosColors` 漏 import + 6 条 `ResourceColor` 类型不匹配**（3 条自有 `@Builder` 参数放宽为 `ResourceColor` + 3 条 SDK `showDialog` 不收 `ResourceColor` 改传 `('sys.color.*')`，另预防 2 条 `ShadowOptions.color`）：**reach 对这类错误 fail-open，只有 hvigor 能抓**——`a341a2e` 记录「此前 reach 绿但 hvigor 红 30 条」，修完 BUILD SUCCESSFUL。

## 8 未验证清单（本轮未取证，不许当结论用）

> 本节正文写于 2026-12-01T13:22，**原 9 条逐条保留不改写**；凡标「✅ 已验」的条目，读数、判据与残留风险见 §8.1。

1. **深色模式**：`param set` 写入成功但**界面未变**，未验成；页面是否真的跟随 `sys.color.*` 的 dark 分区**没有设备读数**。
   → ✅ **已验（§8.1 #1）**：改走应用内切深色后书架页 `(600,1500)` 像素 `#FFFFFF → #000000`，`themeMode=s:2`、WMS `colorMode=dark`，切回亮色可逆。
2. **大字体**：未验（`fontSize` 已改 `fp` 语义，但系统字体放大后的排版/截断未点检）。
   → ✅ **已验（§8.1 #3）**：应用内字号 1.0x / 1.6x / 0.8x 三档逐项乘算读数齐（设置页、书架标题、底栏），图标不缩放，书卡标题 2 行不裁。
3. **底栏 TAB 走查**：未做（书架排序面板的 TAB×15 读数 9/9 见 `docs/facts/device-shelf-check.md` §6，**底栏**未单独走查）。
   → ✅ **已验（§8.1 #4）**：TAB 依次落到 5 个槽位；选中态墨量三组同向放大。
4. **其余 40+ 页面只做令牌迁移，未逐屏点检**：`ui/` 共 204 个 `.ets`，本轮设备级点检只覆盖书架（与 `device-shelf-check.md` 同一次会话）；阅读器正文页、设置页、RSS、书源等屏**只验证了「编译过 + 门禁过」，没有功能点与区域点检**。
   → ⚠️ **部分关闭（§8.1 #5）**：设置页、书籍详情页、底栏、书架已进复验范围（有读数）；**其余 40+ 页仍未逐屏点检**。
5. 字号 131 处 / 圆角 46 处 / 间距 178 处仍在基线上，**不是 0**；「纳入门禁」≠「已统一」。（仍未变）
6. `ui/` 之外仍有 177 值 / 17 文件（契约 §8，12:24 快照）**不在门禁覆盖面**（`view/`、`help/`、`data/` 等）。（仍未变）
7. 4 条豁免（漫画半透明白、EYE 8 色、详情页调色板）的**深色观感未验**。（深色链路已通，但这 4 条取值本身的深色观感仍无单独读数）
8. `2fbfb28` 自列的未验证项：Mini titleMode 是否叠加内置 padding、指示器直角 vs MD3 3dp 圆角端、`ellipsis_circle` 24vp 下是否过重。（仍未验）
9. 本页数字是**并发迁移中的快照**（多条车道同时改 `ui/`），重跑为准；基线只降不升。（口径不变）

### 8.1 设备复验结果（2026-12-01T16:10 追加；设备 `1256×2760`，`emulator 7.0.0.107` / API 26）

#### #1 深色模式（应用内切）——✅ 已验

| 观测点 | 读数 |
|---|---|
| 书架页像素 `(600,1500)` | 亮色 `#FFFFFF` → 深色 `#000000` |
| 持久值 | `preferences` `themeMode` = `s:2` |
| 系统侧 | WMS `colorMode=dark`；`setColorMode` 调用无错误 |
| 可逆性 | 切回亮色恢复 `#FFFFFF` |

> **阶段说明（防误读）**：本条测的是 `HosColors.background` **仍绑 `sys.color.ohos_id_color_background`** 时的结果（= 纯黑 `#000000`）。随后发现设备该 id 的 dark 值与 previewer 不一致（§9），**改绑 app 资源后**才得到 #2 的 `#18181A`。两条是先后两个时点，不是互相矛盾。

#### #2 深色页面底色（改绑 app 资源后）——✅ 已验

| 采样点 | 位置 | 读数 |
|---|---|---|
| 1–2 | 设置页 2 点 | `#18181A` |
| 3–4 | 书架页 2 点 | `#18181A` |
| 5–6 | 两页状态栏各 1 点 | `#18181A` |

判据：页面底 / 状态栏 / 书架页底**三类位置、共 6 个采样点逐字节相同**，均为 `#18181A`。（原记录写「三处」，按三类位置读；采样点数是 6。）

#### #3 字号乘算与不裁切——✅ 已验

| 对象 | 1.0x | 1.6x | 倍数 | 0.8x | 倍数 |
|---|---|---|---|---|---|
| 设置页行高 h | 66 | 105 | 1.59x（105/66=1.5909） | 54 | **0.82x**（54/66=0.8182） |
| 设置页墨高 | 51 | 83 | 1.63x（1.6274） | 41 | 0.80x（0.8039） |
| 书架标题 h | 73 | 117 | 1.60x（1.6027） | 58 | 0.79x（0.7945） |
| 底栏书架项 h | 49 | 79 | 1.61x（1.6122） | 39 | 0.80x（0.7959） |

- **图标不缩放**：1.6x 下图标 `26×100` 与 1.0x 完全一致，只有 y 位移——图标走 `HosSizes.icon`（vp），不随 fp 放大，属预期。
- **大字体不裁**：底栏图标/文字间隙 `13px → 7px` 未重叠；书卡标题 2 行完整显示、无省略号。
- **口径校正**：0.8x 不是严格线性乘算（设置页 54/66 = 0.82、墨高 41/51 = 0.80），只写「0.8x」会给读者「精确 0.8 倍」的错觉；本表把实测倍数一并列出。

#### #4 底栏、书架与详情页交互——✅ 已验

- 底栏 **5 项**（图标 + 文字），TAB **依次落到 5 个槽位**（走查命令见 `docs/facts/device-ui-cheatsheet.md`；本页 §6 只收令牌门禁命令）。
- 选中态墨量（墨滴计数，替代像素采样）：`1648 → 3435`（**2.08x**）、`1768 → 4146`（**2.34x**）、`1373 → 2918`（**2.13x**）——三组同向放大，说明选中态换的是视觉而不只是字色。（2.3450 按截断记 2.34，另两条按四舍五入；口径不一，结论不变。）
- 书架交互：点卡进阅读器、长按进详情、菜单 → 选择模式（顶栏 5 图标 + 浮动卡「已选 1 本·共 1 本」）、下拉刷新状态机 `1 → 4`。
- 详情页动作行：5 个按钮 `[56..211][239..492][520..675][703..858][886..1041]`，最右 **1041 < 1256**（不超屏）；点「分组」弹出选择分组层。核算：宽 `155×4 + 253 = 873`，4 段间隙 `28×4 = 112`，`56 + 985 = 1041` ✓。
- 强调色：`#006CDE` 族（开关 / 滑杆 / 链接 / 弹窗按钮），**无 `#317AF7` 残留**。

#### #5 本轮仍未验（保留，不许当结论）

| # | 项 | 现状与原因 |
|---|---|---|
| 1 | **冷启动暗色白帧** | 「系统亮色 + 应用强制暗色」下仍整屏 `#FFFFFF` 约 **1.4 s**；根因：`startWindowBackground` 在 `setColorMode` 生效前由系统解析。2026-12-01T16:19 复验：判定为系统启动窗所画（hilog 时序见 §8.1.1），应用侧无解，已登记为已知限定，见 `known-deviations.md` 设计缺口节 |
| 2 | **系统深色下首帧** | 无法验证：镜像无系统设置应用；`param set persist.ace.colorMode` / `persist.sys.colorMode` 均 `errNum 1002` |
| 3 | **系统大字体 1.75x** | `persist.sys.font.scale` 参数不存在且拒写（`errNum 1002/1001`）；只有应用内字号档可测 |
| 4 | **搜索框光标色** | 2px 宽闪烁，静态快照未命中，**无法判定**；建议改看 `Search` 组件 `caretColor` 配置 |
| 5 | 其余 40+ 页面 | 只做令牌迁移，未逐屏点检（同 §8 第 4 条） |

#### 8.1.1 冷启动白帧定因（2026-12-01T16:19 追加）

**定因结论**：白帧**不是应用窗口画的**——是系统在应用 config 生效之前，按**系统** `colorMode` 解析 `startWindowBackground` 画出的启动窗。设备 `1256x2760`、`emulator 7.0.0.107` / API 26、树 sha `m1int`。

**hilog 原始时序**（`hdc shell hilog -x`；`aa force-stop` 后冷启动；`colorMode=0` 即 DARK）：

```
16:19:17.692 Legado: onConfigurationUpdate colorMode=0
16:19:17.694 Legado: EntryAbility onCreate
16:19:17.xxx AppKit: configuration_ {"0#ohos.system.colorMode":"dark","0#ohos.system.colorMode.isSetByApp":"isSetByApp"}
16:19:17.743 WMSAttribute: GetAbilityColorMode: winId 96, colorMode: dark, hasDarkRes: 1
16:19:17.770 WMSAttribute: UpdateColorMode: winId 96, colorMode: dark
16:19:18.151 截图 = #FFFFFF
16:19:19.620 截图 = #18181A（书架）
```

**三帧读数**：`16:19:18.151` = `#FFFFFF`（此时应用窗口已是 dark，仍白 → 白帧非应用窗口所画）；`16:19:19.620` = `#18181A`（书架，暗色已生效）。

**白帧区间 1.0–1.9 s 及其测量限制**：`snapshot_display` 单次约 **1.45 s/帧**，间隔取样定位不到边界，故只给区间 **1.0–1.9 s**，**不得写成单值 1.4 s**；错相位连拍在 `launch+1.46 s` 取到的已是 `#18181A`。

**配置侧**：`entry/src/main/module.json5:23-24` 的 `startWindowBackground: $color:start_window_background`；base 值 `#FFFFFF`（`entry/src/main/resources/base/element/color.json:3`），dark 值 `#18181A`（`entry/src/main/resources/dark/element/color.json:3`）——**深色资源存在**，只是启动窗在 config 生效前就按系统亮色解析了 base。

**为什么应用侧无解**：`EntryAbility.onCreate` 首行的同步 `setColorMode` 实测已生效（时序里 `onConfigurationUpdate colorMode=0` 早于 `onCreate`），但对**已画出**的启动窗无影响；只有系统 `colorMode` 本身为 dark 时该帧才会是 `#18181A`，而本模拟器**无法验证系统暗色**（`persist.ace.colorMode` / `persist.sys.colorMode` 写入返回 `errNum 1002`）。故该条从「待修」改判为**平台边界，已登记**（见 `docs/known-deviations.md` 设计缺口节）。

**不回归实测**：亮色 `s:1` 与跟随系统 `s:0` 三次冷启动均为 桌面 → 白启动窗 → 应用 `#FFFFFF`，未变黑。

**附带澄清**：此前记录称 `pages/Index.ets` 仍有硬编码 `#F5F5F3`——`grep -rn F5F5F3 entry/src/main/ets/pages` 返回 **0 命中**；启动页着色已是 `HosColors.background`（`ui/theme/HosTokens.ets:57` = `$r('app.color.page_background')`，暗色 `#18181A`）。

## 9 工具事实：设备色表 ≠ previewer 的 `resources.txt`（2026-12-01 挖出）

**事实**：同一个 id `ohos_id_color_background`，在**设备运行期 dark 分区**解析为 `#000000`；而 SDK 26.0.0 previewer 的 `previewer/common/resources/entry/resources.txt` 把该 id 的 dark 值写成 `#ff18181a`。**两者不一致**。

**取证链（为什么只能是设备侧 = `#000000`）**：

1. `HosColors.background` 绑的就是这个 id（`ui/theme/HosTokens.ets`）；
2. 深色下，状态栏运行期 `getColorSync`（同 id）、页面底、书架页底**三处同值** = `#000000`（§8.1 #1 的读数即此阶段）；
3. 资源回落语义：dark 分区**没有**该 id 会回落 base = `#ffffff`——回落只会得到白。既然拿到的是黑，只能是**设备 dark 分区里该 id 就是 `#000000`**。

**为什么不能直接 dump**：设备侧 `/system` 不存在、无 `resources.index`、无装包权限跑探针 → 拿不到色表本体，只能靠「绑定 id + 多处同值 + 回落方向」反推。

**结论（改口径，不改历史读数）**：

- **previewer 的 `resources.txt` 不能当设备真值表**。它描述的是 SDK 预览器的资源表，设备 ROM 可另行覆盖。
- 要**精确控制**的色值（页面底色、强调色）→ **改绑 app 资源**（`resources/base` + `resources/dark`），不依赖 `sys.color.*` 的设备取值；语义色（文字/边框/图标）继续走 `sys.color.*`，只要求跟随主题、不要求逐字节可控。 2026-12-01T16:33 校正：该改绑**已完成**——`HosColors.background` 现绑 `$r('app.color.page_background')`（`ui/theme/HosTokens.ets:57`，文件头 `:39-44` 记「改绑 app 资源」+ 2026-12-01 设备实测；`:54-55` 同记原因），本条「改绑 app 资源」是当时待办，不再是债。
- 因此 §8.1 #2 的页面底色目标值是 **`#18181A`**（app 资源值），而不是设备 sys id 的 `#000000`；两者不是同一个来源，不能互相校验。
- 复核方式：改绑后再采页面底 / 状态栏 / 书架页底三类位置像素，应同值（本轮 6 点 = `#18181A`）。**原始像素日志未落盘**，本页只留读数，重跑为准。
- **与 §2 数字的关系（防误读）**：改绑后的 `#18181A` / `#006CDE` 写在 `resources/base` 与 `resources/dark` 里，**不是 `.ets` 字面量**——`check-ui-tokens` 只扫 `.ets`，所以 §2 的 hex 计数不受影响（仍 15 值 / 5 行 / 13 种）。它们也不算「豁免」：app 资源是比 `sys.color.*` 更可控的一层，符合「颜色只能来自令牌层」的规则。
