# 设备实测：书架（M2）前端面点检（uitest / 键盘 / RDB / persistent_storage）

树 sha：`feat/m1-integration @ 504c886`（全 sha `504c8863243e977068a4f5e3dd2d785cbdff6152`）｜日期：2026-12-01｜状态：**实测**（本机模拟器一次点检；不是真机、不是多设备抽样）｜设备：`127.0.0.1:5555`，`emulator 7.0.0.107(SP8DEVC00E999R4P11)`（API 26）｜bundle：`io.legato.kazusa`｜取证方式：`hdc shell uitest dumpLayout`（组件树 + `focused`/`clickable`/`bounds`）、`keyEvent` 键盘序列、`sqlite3 -readonly`（`books`/`book_groups`）、`persistent_storage` XML；**全程不用坐标点击**（AGENTS §9 原则 4）

> 本页从 `docs/facts/device-verified.md` 拆出独立成页：该页恢复为**像素能力探针 A–H 单主题**，前端面点检归本页。命令小抄见 `docs/facts/device-ui-cheatsheet.md`。

> **数据前提**：点检时书籍表为空（`books=0`），书架是**空书架**；因此「书架还是空的 / 书架还是空的，点右上角导入本地书籍」是**数据事实**（空态的正常渲染），**不是渲染缺陷**。空态的正确性正是靠这行文案与「导入本地书」按钮可读、可点、能拉起系统文件选择器才验证得掉。

### 1 点检结论（真）

- 顶栏三图标 `clickable` 且 `bounds` 不重叠；分组 Tab「全部」存在；空态三段文案齐备（`text` / `detail` / `actionText`），且「导入本地书」真的拉起系统文件选择器（`ModalPage`/`UIExtensionComponent`，页签「最近 | 浏览」）。
- 搜索图标激活后 `Search` 出现；建分组后 `book_groups` 0→1、Tab 变「全部 | shfa 0」。
- 搜索 `zzqqxx` 出现「没有找到匹配的书 / 换个关键词再试」。
- `force-stop` 重启后分组仍在（`book_groups=1`）。
- 设置持久化：`shelfLayout` 1→0 跨两次重启保持（`persistent_storage` XML，见 §3）。

### 2 修复前无法判定、修复后可验（真 a11y 缺陷）

| 缺陷 | 修复前（设备读数） | 修复后（设备读数） | 仓内锚点 |
|---|---|---|---|
| 顶栏「更多」不在 TAB 焦点序列 | 10 次 TAB 从未获得焦点 | 补 `focusable(true)` 后 TAB3 落到「更多」，ENTER 打开 12 项菜单 | `entry/src/main/ets/ui/main/bookshelf/BookshelfScreen.ets:268-273`（`.accessibilityText('更多操作')` + `.focusable(true)`；同段另两图标 `:252`/`:264`） |
| 排序面板 7 选项与升/降序行无 `focusable` | TAB×14 只在 `SheetPage` 容器循环；升/降序此前无可读标签 | 补 `focusable` + `accessibilityText` 后各行为可聚焦项、读屏有标签 | 同文件 `sortSheet()` `:529-589`：7 项 `ForEach(SHELF_SORT_OPTIONS)`（常量 `:36-38` = TIME/LATEST/NAME/MANUAL/DOUBLE/AUTHOR/ADDED）`.focusable(true)` `:546`、`.accessibilityText('排序 …')` `:545`；升序 `:563-564`、降序 `:580-581` |

修复提交：`ae1f8b7`（顶栏三图标 `focusable(true)`）、`504c886`（排序面板 7 选项与升/降序行补 `focusable` + `accessibilityText`）——即本页树 sha 所在提交。

**这些是真正的无障碍缺陷，不是为测试而加的钩子**：无 `focusable` 时，键盘用户与读屏用户**根本无法操作**顶栏三图标与整个排序面板；补 `.focusable(true)` + `.accessibilityText(...)` 是产品侧修复，`uitest` 点检只是把修复效果读出来。

> **附注（2026-12-01 后续实测 / 已合入口径）**：本页 §2 记录的是 `504c886` 树的实现（`Row + .focusable(true)`）。随后的设备实测发现**该写法在本 SDK 上不产生 tab 停靠点**（同一 `SheetPage` 内 `Button` 可停靠，而 9 个 `Row + .focusable(true)` 用 TAB×15 一个都进不去；`dumpLayout` 属性表里也没有 `focusable` 字段），排序面板 9 行已改为 `Button({ type: ButtonType.Normal, stateEffect: false })` 承载整行并提交 `3969245`；口径落 `docs/ui-baseline.md` §5.5（提交 `7738e49`）与 `docs/known-deviations.md`「环境与工具链」。**规则以 §5.5 为准**，§2 表格只反映 504c886 那次修复的读数。**待复核**：§5.5 只证明 `Row` 不可停靠，顶栏三图标是本页 §2 用 `SymbolGlyph + .focusable(true)` 拿到 TAB3 停靠的读数——`SymbolGlyph` 是否也依赖同一机制、会不会在别的 SDK 上失效，**未单独验证**；若复测发现同样不可停靠，顶栏也要换 `Button` 承载。

### 3 设置落盘与键位口径（含方向纠正）

设置**不落** `preferences/`（该目录始终为空），实际在 `/data/app/el2/100/base/<bundle>/haps/entry/files/persistent_storage`（XML，`PersistentStorage` 的落盘位置）。**此前「prefs 为空 → 从未落盘」的结论作废。**

设备实测 XML 现值（2026-12-01）：

```xml
<string key="shelfLayout">0</string>
```

```text
shelfLayout 语义：0 = 网格 / 1 = 列表（BookshelfScreen.ets:84 gridMode = shelfLayout === 0）
点检动作：列表 → 网格，即 1 → 0；重启后仍为 0（设备实测 XML 现值）
```

设备 XML 里同时存在旧 key `shelfSort`（值 `0`）与 `shelfSortCode`（`0`）/ `shelfSortOrder`（`1`）两个新 key（`pages/Index.ets:65-66` 注册，默认 `0`/`1`）。

**旧 key `shelfSort`（待修缺陷，不是无害残留）**：仍被 `BookshelfRouteScreen` / `BookshelfManagePanel` 以 `@StorageLink` 读写（`:53`/`:33` 声明，`:136-147`/`:57-100` 读，`:400`/`:150` 写），但 `PersistentStorage.persistProp` 已撤（`Index.ets:62-66` 只剩新 key 两行）→ 改它只在内存生效、重启丢失；旧 5 档 `0-4`（阅读时间/书名/添加时间/作者/手动）与新 7 档 `0-6`（进度时间/最新章节/书名/order/双时间/作者/加入时间，`BookshelfViewModel.ets:14-21`）语义不同。**属待修缺陷（两个屏的排序无法持久化），不是无害残留。** 误判风险：把 XML 里残留的 `shelfSort=0` 当成书架主屏当前档位（主屏只读 `shelfSortCode`）；或以为改 `shelfSort` 会持久化（不会）。收口方向：两个屏迁到 `shelfSortCode`/`shelfSortOrder` 后删除旧 key。

### 4 复算

按 `docs/facts/device-ui-cheatsheet.md` 的 10 条执行；复算判据三条：①`dumpLayout` 里 `focused=true` 的叶子节点随 TAB 逐次前进（第 3 次到顶栏「更多」）；②建组后 `select count(*) from book_groups` 与 Tab 文案同时变；③两次 `force-stop` 冷启动后 `persistent_storage` 中 `shelfLayout` 仍为动作后的值。

### 5 相关

| 文件 | 关系 |
|---|---|
| `docs/facts/device-verified.md` | 同一次设备会话的像素能力探针 A–H（本页从这里拆出） |
| `docs/facts/device-ui-cheatsheet.md` | 10 条设备验证命令小抄 |
| `docs/ui-baseline.md` §5.5 | 口径页：交互行用天然可聚焦组件承载（`Row + focusable` 在本 SDK 无效，提交 `7738e49`） |
| `docs/known-deviations.md`「环境与工具链」 | 登记「可交互的非 Button 元素必须 `.focusable(true)` + `.accessibilityText(...)`」 |
| `entry/src/main/ets/ui/main/bookshelf/BookshelfScreen.ets` | 顶栏图标与排序面板的 `focusable`/`accessibilityText` 修复现场 |
