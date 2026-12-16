# 设备实测：Flutter 前端 B1 书架/设置/事件闭环（含返修轮——同页两轮读数）

树 sha：`fix/b1-settings-route + fix/b0-event-producer @ c2576d2`（全 sha `c2576d2128b9924695cb8ec936de1a5c918ac691`，PR #523/#524 合入 main）｜日期：2026-12-16（初检 17:32–17:47、返修复检 18:00–18:12 CST）｜状态：**实测**（本机模拟器，两轮装机点检；一轮判红两项 → 返修 → 复检全绿，按「已修复并挂修复 PR 号」口径同页保留两轮读数）｜设备：`127.0.0.1:5555`，`emulator 7.0.0.130(SP8DEVC00E999R4P11)`（API 26）｜bundle：`io.legato.kazusa`｜取证方式：`hdc install -r` / `aa start --ps flutterHost 1` / `uitest dumpLayout` + `uiInput`（触控兜底，坐标全部来自 dump bounds）/ `snapshot_display` / `hilog -x` / RDB 三件套直拉 + 本地 `sqlite3` / preferences XML 直读

> 本页是 B1 前端试点（issue #518：0258a8e 书架闭环 + 90c02ef 设置页族）的设备侧验收，与 `docs/facts/device-flutter-bus.md`（B0 桥接总线单主题页）互补——B0 页只证总线地基（首帧/23 能力/回写前空库），本页证 B1 四项功能闭环。热证据（截图 / dump / hilog / RDB 副本 / preferences XML）在 `.tmp-work/refs/device-flutter-bus-b1/`（初检根目录 + `recheck-c3c4/` 返修轮，`.tmp-work` 已 gitignore 不入库），本页按段摘录并给指针。

## 产物基线（两轮）

| 轮 | HAP | sha256 前缀 | 安装 |
|---|---|---|---|
| 初检（90c02ef） | `flutter-b1/out/legado-3.26.68-main-90c02ef.hap`（207,730,570 B） | `e03f00df496dd8fa`（全 `e03f00df496dd8fa635a48e7488b3a855b0126d039bc8cbdf3908e2ffbbf8b11`） | `hdc install -r` → install bundle successfully，unsigned 直装 |
| 返修复检（c2576d2） | `bus-b0/out/legado-3.26.68-main-c2576d2.hap`（207,776,386 B） | `96e15e568106ced2`（全 `96e15e568106ced2e4834f977fd9927f02cee688c1ce724f161db1326c9efaab`） | 同上 |

bm dump（两轮同）：versionName=`3.26.68` / versionCode=`32668` / appSignType=`none` / appProvisionType=`debug`。

## 初检轮（90c02ef）——四项读数表

| 项 | 判据 | 实测读数 | 判定 |
|---|---|---|---|
| ① 书架列表 | listBooks 渲染 ↔ RDB books 行数/字段对账 | 造数方式如实登记：bus `shelf.addBook` 未接 UI、Dart VM service `evaluate` 不可用（error 113，见 device-flutter-bus.md §3），走 **RDB 直写回推**（force-stop → 拉 db/wal/shm 三件套 → 本地 sqlite3 INSERT 1 行 book_url=`local://b1-device-check` → `wal_checkpoint(TRUNCATE)` → db 回推 + wal/shm 清零回推，防旧 wal 帧回放覆盖）。busReadout `phase=ready caps=23 books=1 subscribed=14 events=0 registry ok`；卡片渲染「B1点检书 / device-check / 已读第 0 章 · 第三章」；RDB books=1，bus↔RDB 字段映射（bookUrl↔book_url、durChapterIndex↔dur_chapter_index、group↔group_id 等，ShelfMethods.ets:15-27 bookRow 投影）全一致 | **真** |
| ② 进度回写 | upReadProgress +1 章后 Flutter 重拉 + RDB 同步变 | 触控兜底（坐标来自 dump）：卡片菜单钮 (507,713) → 「进度回写 +1 章」(717,741)；卡片文案 **已读第 0 章 → 已读第 1 章**；RDB **dur_chapter_index 0→1**、dur_chapter_time 0→1797414170723（db-after-progress/） | **真** |
| ③ 设置页 | 点齿轮 → SettingsPage 渲染 + settingsReadout 读写回读 | **不可达**：main.dart（90c02ef）`MaterialApp` 只有 `home: ShelfPage()`，无 `routes`/`onGenerateRoute` 表，shelf_page.dart:230 `pushNamed('/settings')` 落 **onUnknownRoute**；设备读数：dump 派生坐标 (1196,307) 点齿轮 3 次，每次 hilog 确认指针送达（`C02805/InputKeyFlow SendMsg:9187, pointerAc:2→4`），界面零变化、hilog 零 route 错误行（debug dart 异常不落 hilog，观察面为「无导航、无变化」）；settingsReadout（settings_page.dart:63）未取得运行时读数 | **假（接线缺陷，已修复，PR #523 / 2381cfc）** |
| ④ 事件订阅 | busReadout subscribed 与事件计数；sourceChanged 触发重拉 +1 | 订阅面真：`subscribed=14`（bus.subscribe RPC 回包）+ hilog 四连 `registry installed: 23 methods` → `legado/bus + legado/bus/events handler` → `bus attached (23 capabilities)` → `events sink attached`；**events=0**：sourceChanged 全仓唯一生产点 = 漫画换源（MangaReaderActionRepository.ets:389 `AppEventBus.post(new SourceChangedEvent)`），battery/time 等无生产者、无系统广播接线，空书架换源不可达 → 触发链路断，重拉分支（shelf_page.dart:78）已接线但无源可证 | **订阅面真 / 触发链不可达（生产侧未接线，已修复，PR #524 / 28c4663）** |
| 回归 | 默认入口 pages/Index 冷启动 | force-stop → 不带 --ps 冷启动正常（书架/全部/空态文案/添加书籍/四 Tab）；附加读数：native Index 书架与 Flutter 书架同库同源（同一造数书两侧都渲染） | **真** |

初检轮判定：①②真、**③假**（onUnknownRoute 不可达）、④半（订阅面真/触发链不可达）→ 两项打回实现侧修复。

## 返修轮（c2576d2）——③④ 复检读数表

| 项 | 修复 | 实测读数 | 判定 |
|---|---|---|---|
| ③ 设置页可达 + 读写回读 | main.dart 补 `routes` 表（PR **#523** / **2381cfc**） | 齿轮 (1196,307) 点击 → **SettingsPage 渲染**（Header「设置」+ 三 Tab 通用/主题漫画朗读/单本配置 + settingsReadout 节点在场，rc-settings.json）；点「读取」→ `settings.read ok: entity=read keys=117`；inputText 键 `autoReadSpeed` 值 `42` → 「写入并回读」→ 持久层 **`autoReadSpeed: n:42`**（42==42 一致） | **真（已修复，PR #523 / 2381cfc）** |
| ④ 事件链路三环齐 | upReadProgress 落库后 `AppEventBus.post(new NotifyMainEvent(true))`（PR **#524** / **28c4663**，ShelfMethods.ets:224） | 基线 events=0（rc-shelf-fresh.json）→ 同②路径回写 → **三环齐**：busReadout `events 0→1` ✓、卡片 已读第 **1→2** 章（重拉发生）✓、RDB **dur_chapter_index 1→2**（dur_chapter_time→1797415872593，db-after-c4/）✓ | **真（已修复，PR #524 / 28c4663）** |
| 回归 | 同前 | force-stop → 默认冷启动 pages/Index 正常（书架/全部/B1点检书/第三章/四 Tab） | **真** |

> **口径注（③持久层）**：设置不走 RDB——ConfigPrefStore = `@ohos.data.preferences`（AppConfigStoreDaoImpl.ets:2），实体名 `legado_settings`（Constants.ets:4 PREF_NAME），盘上路径 `/data/app/el2/100/base/io.legado.kazusa/haps/entry/preferences/legado_settings`；值带类型前缀（`n:`=number / `s:` / `b:1` 等，AppConfigStoreDaoImpl.ets:46-50）。`persistent_storage.xml`（5 个 shelf* 键）是 PersistentStorage 另一套体系，与 AppConfigStore 无关，不混读。
>
> **口径注（④topic 归属）**：busReadout 只显示计数不显示 topic；本轮设备可达生产点唯一 = upReadProgress → `NotifyMainEvent`（sourceChanged 唯一生产点仍是漫画换源、不可达），events+1 归属 notifyMain 由生产侧唯一性推定，**非设备侧 topic 级读数**。

## 失效范围

- 读数只覆盖 `emulator 7.0.0.130`（API 26）单机两轮会话；真机、多设备、多用户（`el2/<userId>` 非 100）未抽样。
- ② ④ 的进度/事件链建立在 RDB 直写造的 1 本本地书（`local://b1-device-check`）上；书源/网络书与漫画换源路径（sourceChanged 真生产者）不在本页范围。
- ③ 的回读断言取实体 `read` 键 `autoReadSpeed`（10→42）；三面板其余键与单本配置面板（readBookConfig）未逐键覆盖。
- RDB 对账按「拉取时刻」快照；造数书与进度值是本轮点检的数据前提（`B1点检书` dur 终态 2）。
- uitest 对 Flutter 语义镜像节点的可见性随 SDK/引擎版本可能变化（B0 页 §2 同款局限）；本轮读数在 7.0.0.130 上成立。

## 热证据指针（`.tmp-work/refs/device-flutter-bus-b1/`，不入库）

- **初检轮（根目录）**：README.md（汇总）｜截图 b1-shelf-1book / b1-after-progress / b1-after-settings-tap / b1-default-index / b1-shelf-final｜dump b1-shelf / b1-menu-open / b1-after-progress / b1-after-settings-tap / b1-settings-retry* / b1-index / b1-shelf-final｜hilog-launch（LegadoBus 四连）+ hilog-settings-tap / hilog-flutter-error（route 错误空证）+ hilog-full-settings*（指针送达证据）｜db-before / db-verify / db-while-running / db-after-progress / db-final
- **返修轮（recheck-c3c4/）**：README.md（汇总）｜截图 rc-shelf / rc-settings / rc-settings-write / rc-event-chain / rc-default-index｜dump rc-settings / rc-settings-read / rc-settings-write / rc-shelf-fresh / rc-after-write / rc-index 等｜hilog-launch.log（LegadoBus 四连）｜legado-settings.xml（autoReadSpeed n:42 + cfg_keys）｜persistent-storage.xml（无关体系对照）｜db-after-c4/（dur=2 终态）
