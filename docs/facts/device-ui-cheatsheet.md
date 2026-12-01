# 前端面设备验证小抄（uitest / RDB / persistent_storage）

树 sha：`feat/m1-integration @ 504c886`（全 sha `504c8863243e977068a4f5e3dd2d785cbdff6152`）｜日期：2026-12-01｜状态：**实测**（本机模拟器一轮点检中逐条跑过）｜设备：`127.0.0.1:5555`（`emulator 7.0.0.107(SP8DEVC00E999R4P11)`，API 26）｜bundle：`io.legato.kazusa`｜口径：一台模拟器、一次点检；不是真机、不是多设备抽样。用于**前端面**（显示与操作）的设备验证：断言一律走组件树 + 数据库/状态读取 + persistent_storage，**禁止按坐标点击**（AGENTS §9 原则 4）。

## 提要（10 条）

- 组件树只认 `uitest dumpLayout` 的 JSON（`{attributes,children}`），属性在 `node.attributes`；断言靠 `type`+`bounds`+`text` 组合。
- `-e` 只支持 `uniqueId`，取不到 `accessibilityText` —— 不要拿它做 a11y 断言。
- 交互走 `keyEvent`（2049 TAB 移焦 / 2054 ENTER 激活 / 2013,2014,2012,2015 DPAD / Back / Home），**不用坐标**。
- `uitest uiInput text` 只往**当前焦点**输入框注入：先 TAB 聚焦，且模拟器 IME 首次配置必须已走完。
- 焦点判据只有一条：`dump` 中 `focused=true` 的叶子节点；元素无 `focusable` → 键盘永远到不了 → 判「无法判定」并记 a11y 缺陷。
- 数据库一律 `sqlite3 -readonly`，且必须给**完整文件名**：`…/entry/rdb/` 对 shell(uid 2000) 只有 `--x`（可穿越、不可 `ls`）。
- 设置**不在** `preferences/`，在 `haps/entry/files/persistent_storage`（XML）。
- `persistent_storage` 异步写：动作后等 1–2 s 再读，否则读到旧值。
- 重启类断言用 `force-stop` 冷启动，做**两次**；只信「两次重启后仍保持」。
- 库级/状态级断言必须给数字（如 `book_groups` 0→1、`shelfLayout` 1→0），不写「已生效」；读数与本页命令原文落 `docs/facts/` 证据页并带树 sha 与日期。

## 10 条命令（原文）

```text
1 组件树：hdc shell uitest dumpLayout -p /data/local/tmp/x.json；hdc file recv … 拉回
2 JSON 结构 {attributes,children}，属性在 node.attributes(type/text/bounds/clickable/focused/id)
3 -e 只支持 uniqueId，取不到 accessibilityText；断言靠 type+bounds+text 组合
4 交互（禁坐标）：keyEvent 2049=TAB 移焦 / 2054=ENTER 激活 / 2013,2014,2012,2015=DPAD / Back / Home
5 文本：uitest uiInput text "x" 注入当前焦点输入框；需先 TAB 聚焦，且模拟器 IME 首配已走完
6 判据：dump 中 focused=true 的叶子节点即焦点；无 focusable 的 Row/AppText 键盘永远到不了 → 判「无法判定」并记 a11y 缺陷
7 库：hdc shell 'sqlite3 -readonly /data/app/el2/100/database/<bundle>/entry/rdb/legado.db "select count(*) from books"'
8 前提：shell(uid 2000) 对 …/entry/rdb/ 只有 --x（可穿越、不可 ls），必须给完整文件名；文件 rw-rw- 可读，务必 -readonly
9 设置：/data/app/el2/100/base/<bundle>/haps/entry/files/persistent_storage（XML，**不是** preferences/）
10 该文件异步写，动作后等 1–2s 再读：cat … | grep -o 'shelfSortCode">[0-9]'
```

## 补充说明（本轮仓库核对）

| 条 | 补充 | 仓内锚点 |
|---|---|---|
| 1–2 | `dumpLayout` 的 JSON 是 `{attributes,children}` 树；`focused`/`clickable` 都在 `attributes` 里，节点无独立 `focusable` 字段 —— 所以「键盘到不了」要靠「TAB 若干次后无 `focused=true` 新叶子」反证 | — |
| 3 | `accessibilityText` 不进 `dumpLayout`；a11y 标签正确性只能靠代码审（`.accessibilityText(...)`）+ 读屏人测，**不能**用 `-e` 断言 | `ui/main/bookshelf/BookshelfScreen.ets:251/263/272` |
| 6 | 典型不可达元素：排序面板 `Row`；顶栏三图标在 504c886 上补 `.focusable(true)` 后 TAB3 落到「更多」（读数见 `device-shelf-check.md` §2）。**例外**：本 SDK 上 `Row + focusable(true)` 不产生 tab 停靠点（实测 9 行 TAB×15 全部不可达），例外成立的条件是**组件本身天然可聚焦**（`Button` / `ListItem` / `MenuItem`）——交互行改用这类组件承载整行，而不是靠 `focusable`（口径 `docs/ui-baseline.md` §5.5） | `ui/main/bookshelf/BookshelfScreen.ets:252/264/273`、`546/564/581` |
| 7 | `<bundle>` = `io.legato.kazusa`（`AppScope/app.json5`）；库文件名 `legado.db`（`entry/src/main/ets/common/Constants.ets:2 DB_NAME`）；表名 `books` / `book_groups` 与 `data/BookGroupDaoImpl.ets:18` 的 SQL 一致 | `AppScope/app.json5`、`entry/src/main/ets/common/Constants.ets:2` |
| 9 | 键名 `shelfLayout` / `shelfSortCode` 由 `PersistentStorage.persistProp` 声明，落盘即 `persistent_storage` XML；`preferences/` 为空**不代表**未落盘 | `entry/src/main/ets/pages/Index.ets:61/65` |
| 10 | `shelfSortCode` 取值语义见 `SHELF_SORT_*`（0 时间 / 1 最近阅读 / 2 书名 / 3 手动 / 4 双击 / 5 作者 / 6 添加时间） | `ui/main/bookshelf/BookshelfViewModel.ets:14-21` |

## 相关

- 证据页：`docs/facts/device-verified.md`（像素能力探针 A–H，单主题）
- 证据页：`docs/facts/device-shelf-check.md`（书架 M2 前端面点检）
- 已知偏差：`docs/known-deviations.md`「环境与工具链」中「可交互的非 Button 元素必须 `.focusable(true)` + `.accessibilityText(...)`」一条
