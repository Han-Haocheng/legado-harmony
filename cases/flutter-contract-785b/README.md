# flutter-contract-785b —— #789（#785-b）Flutter 契约投影扩展：书架 / 应用信息 / 缓存

被测物（产品真身）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/bridge/methods/ShelfMethods.ets` | `bookRow` 12 字段（+`customCoverUrl`/`totalChapterNum`/`lastCheckCount`）；`applyBookPatch` 补 `customCoverUrl` 写入（listBooks/getBook/updateBook 共用） |
| `entry/src/main/ets/bridge/methods/AppMethods.ets` | `app.info` 补 `bundleName` = `bundleInfo.name`（SDK `bundleManager/BundleInfo.d.ts:35-45`） |
| `entry/src/main/ets/bridge/methods/CacheMethods.ets` | `cache.chapters` 补 `cached`/`bytes`；`cache.overview` 补 `author`/`cachedCount`/`cachedFileCount` |
| `entry/src/main/ets/data/repository/BookCacheMaintenanceRepository.ets` | 接口补 `chapterCacheBytes(book, chapter)`（本端平台补充） |
| `entry/src/main/ets/data/repository/BookCacheMaintenanceRepositoryImpl.ets` | `chapterCacheBytes` 实现：取已缓存正文文件 size（卷/未缓存/无文件为 0） |
| `docs/flutter-contract-requirements.md` | 三处需求表行 + 复用对照/统计节同步新字段 |
| `flutter_module/lib/bus/bus_registry.g.dart` / `bus_typed.g.dart` | 生成器产物（`node scripts/gen-flutter-bus.mjs` 重生成，非手改） |

## 证据边界（不许夸大）

- **无 golden / 无 fidelity**：本 case 断言的是 **Flutter 契约投影字段 / 派生口径 / 注册表与文档同步**（控制层契约面），不是 1:1 数据层/模型层等价性证据；数据/模型实体（`Book.ets` / `BookChapterCacheInfo.ets`）的 1:1 证据在各自既有 case。
- **断言是源级读 + 结构比对**：`verify.mjs` 去注释后匹配字段赋值/调用点/生成物字符串，**不执行产品 .ets**，也不证明 ArkTS 运行时行为等价（PIPELINE 硬性规则 8）。
- **上游依据**（pin `2e2c63c`）：`data/entities/Book.kt:68`（customCoverUrl）/`:100`（lastCheckCount）/`:103`（totalChapterNum）；`ui/book/cache/manage/BookCacheManageViewModel.kt:439-481`（`author` `:465`、`cachedCount` `:467`、`cachedFileCount` `:468`）、`:491-515`（buildChapterItems：卷恒已缓存）；SDK `bundleManager/BundleInfo.d.ts:35-45`（`name` 即 app.json5 的 bundleName）。
- **未验证项**：未构建、未跑 reach/设备点检；Flutter 手写页（`cache_manage_page.dart` / `about_page.dart` / `book_info_edit_page.dart`）按任务边界未改，页面上的字段消费与缺口文案由前端车道后续接入；`chapterCacheBytes` 只统计正文文件字节（章节目录图片缓存未移植，不计入）。

## 复现

```bash
node cases/flutter-contract-785b/prepare.mjs
node cases/flutter-contract-785b/verify.mjs --json
node scripts/gen-flutter-bus.mjs --check
node scripts/gate-harmony-slice.mjs --case flutter-contract-785b --no-cache --json
```

判据：prepare exit 0；verify exit 0、`total=27 / passed=27 / failed=0 / scenarios=6`；`gen-flutter-bus --check` rc=0（registry 数由 verify 从 `--check` 输出动态实取，不写死；断言与 methods/*.ets 实测一致且 ≥142）；门禁 `pass=true`、`fail=0`、`skip=0`。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/flutter-contract-785b/case.json` | `aff8f78fad0aedc42a6ba4b09730ffcb29745eed7d8af4cf7821e76ee05e887f` |
| `cases/flutter-contract-785b/prepare.mjs` | `9780cc33b3f530e985d996b464dd05bda3802baf5890a4c242979dc4e3c9962e` |
| `cases/flutter-contract-785b/verify.mjs` | `8a22a72f3f8d4cca99727613dd3920826f0cfe3e63e2fd9ed1e6ef4bcd2fbee1` |
| `entry/src/main/ets/bridge/methods/ShelfMethods.ets` | `246d2b2862a11396590dd914c0559dbb4c519d9859f38b6b0180576a5f536ddf` |
| `entry/src/main/ets/bridge/methods/AppMethods.ets` | `5df031fcaad4f2ccf2a55d2f81ea16b5eb18575bc64d766bed35e7cd260517ee` |
| `entry/src/main/ets/bridge/methods/CacheMethods.ets` | `fe504873f092fe41a7d699f52f89977a53fd8fffe476eef05dfc0ac22f8abcd9` |
| `entry/src/main/ets/data/repository/BookCacheMaintenanceRepository.ets` | `c420c9691b3506783617fa757d956ed5be962138cdbfee26d42aa0b632501701` |
| `entry/src/main/ets/data/repository/BookCacheMaintenanceRepositoryImpl.ets` | `4306e53a533028082f4443db30c2c76c907815a7d3273f98d3d40b77b6906d06` |
| `docs/flutter-contract-requirements.md` | `fe855199f8b7b006fa048ca64d838ab08a18ea987dad61c2101a56a4cee4ee68` |
| `flutter_module/lib/bus/bus_registry.g.dart` | `887681c1abdf5636a9fb25a2798fe48989aab3380aa7b7f757b007a27a4c2e39` |
| `flutter_module/lib/bus/bus_typed.g.dart` | `437cf8d9facbaa49b396b76514048e4160aae1d99efef826469335ec956585b3` |

上表锁的是被测物与 harness 本体；产物改动即哈希变化，便于复核。`prepare.mjs` 同步钉住其中 5 个产品文件（`assertProductPins`，钉形①），产品漂移即 fail-closed 退 2。

## 断言结构（6 场景 27 项）

| 场景 | 断言内容 |
|---|---|
| s1 书架行投影 | `bookRow` 恰好 12 字段、新增 3 字段直取 Book 同名字段、保留原有 9 字段、三方法共用、全文件仅一份定义 |
| s2 书架补丁 | `applyBookPatch` 含 `customCoverUrl` 分支且走 `paramString` 写回、保留 `customTag`/`customIntro` |
| s3 app.info | `payload` 写 `bundleName` 取自 `bundleInfo.name`、无硬编码字面量、注册表 returns 含 `bundleName`、文档行同步 |
| s4 cache.chapters | 行输出 6 字段、卷恒已缓存/非卷走 `isChapterContentCached`、`bytes` 取 `chapterCacheBytes`、书不存在返回空列表、注册表 returns、维护仓储接口/实现 |
| s5 cache.overview | 行输出 7 字段、实参取 `book.author`/`cachedCount`/`nbCount`、排序口径保持、注册表 returns、文档行同步 |
| s6 注册表/文档同步 | 注册表方法数与 `gen-flutter-bus --check` 动态实取一致（≥142、无重复）且关键方法在册（不写死数字）、`bus_registry.g.dart`/`bus_typed.g.dart` 三方法已同步、文档登记投影扩展且旧口径已删 |

## 未覆盖（登记，不阻塞）

- golden / fidelity：投影契约无 Kotlin 可比产物，不产 golden（本 case 不主张等价性）。
- 构建 / 整树 reach / 设备点检：由 Lead 在唯一构建树与设备车道执行。
- Flutter 手写页面字段消费：`cache_manage_page.dart` / `about_page.dart` / `book_info_edit_page.dart` 未改（前端车道后续接入）。
