# 备份与恢复

鸿蒙端的备份导出为与 Android 端 Legado **包布局一致**的 ZIP（根目录、逐类 JSON），导入同时接受 Android ZIP 与鸿蒙端历史单文件 JSON。本端有对应数据的类别共 **7 类**（6 张业务表 + 1 份阅读排版）；写包清单与导入清单分别由 `service/backup/BackupPlan.ets`、`service/backup/RestorePlan.ets` 决定，本端做不了的类别统一登记在 `service/backup/BackupSupport.ets`，不静默少文件。

> 文中代码路径相对 `harmony/entry/src/main/ets/`；「上游」指本仓库 Android 侧 `app/src/main/java/io/legado/app/`。

## 1. 支持范围

导出计划由 `buildBackupPlan` 生成：本端固定 **28 步**；上游 31 步里的 `directLinkUploadRule.json`、`coverRule.json`、`bubblePackages` 需要有对应配置才加，本端三个 `has*` 恒 false，31 步在当前接线不可达。导入计划固定 **32 步**，每步带 `present`（包里有没有这个条目）。两份计划列的都是上游全部类别，本端真正能落地的是下表 7 类，其余按 §2 记账。

| 类别（包内文件） | 导出：数据来源 | 导入：落库方式 |
| --- | --- | --- |
| 书架 `bookshelf.json` | `books` 全量（`BookRepository.queryAll()`），`Book[]` | 解析后按 `book_url` 做 `INSERT OR REPLACE`；`group` 按「备份 groupId → 本地 group_id」映射重写，映射不到落 `0`（全部） |
| 书签 `bookmark.json` | `bookmarks` 全量（调用方先查），`Bookmark[]` | `INSERT OR REPLACE`（主键 `time`），重复导入只覆盖 |
| 划线/笔记 `bookMarking.json` | `book_markings` 按书架逐本查后汇总，`BookMarking[]` | `INSERT OR REPLACE`（主键 `time`）；缺 `bookUrl` 的行按书名 + 作者在本包书架里反查，反查不到丢弃。跨端格式见 §3.3 |
| 分组 `bookGroup.json` | `book_groups` 全量，`BookGroup[]` | 逐条 insert 到本地自增 `group_id`（**不是** replaceAll）；跳过负 id 内置分组，见 §3.1 |
| 净化规则 `replaceRule.json` | `replace_rules` 全量（调用方先查），`ReplaceRule[]` | 先 `deleteAll` 再逐条 insert；id 归零，由本地自增分配 |
| 分章规则 `txtTocRule.json` | `txt_toc_rules` 全量，`TxtTocRule[]` | 先 `deleteAll` 再逐条 insert；不保留备份 id |
| 阅读排版 `readConfig.json` | 单份 `ReadConfig`，写成一元数组 | 取数组第一项覆盖当前排版；文件缺失或空数组不写库（§5.2） |

- 书架、分组、分章规则由 `BackupExporter.collect()` 从仓储读全量；书签、净化规则、阅读排版由 `pages/Index.ets` 的 `doExport()` 先查好再传入。
- `bookshelf.json` 会带本端本地列 `id` / `addTime` / `readTime`；上游 Gson 忽略未知字段，回读本端包时这三个字段保留（阅读时长、「按添加时间」排序不丢）。
- 本端没有「备份时忽略本地书」开关，本地书照样进包（等价上游该开关关闭）。
- 写库不在 `BackupService` 里：导入解析结果由 `pages/Index.ets` 的 `doImportAndroid()` 落库，顺序是净化规则 → 分组 → 书 → 书签 → 划线 → 分章规则 → 排版。
- 另一条导入路径：`BackupService.importFromFile` 读鸿蒙端 v1 单文件 `.json`，只恢复书签、净化规则、阅读排版，上限 8 MB；与 ZIP 路径互不影响。

## 2. 未支持清单

清单唯一出处是 `service/backup/BackupSupport.ets` 的 `reasonMap()`（原因文本用 `BackupSupport.unsupported(fileName)` 取）。当前 25 项：24 个类别（含新版 `bubblePackages/` 目录）+ 旧版单文件 `bubblePackages.zip`。**不要在本文件或别处复制这张表**；增删类别只改这一处。

- 导出侧：28 步里固定能写 7 类，其余 21 步 + 计划里被 `has*` gate 掉的 3 项（`directLinkUploadRule.json`、`coverRule.json`、`bubblePackages`）逐项进 `BackupExportResult.unsupportedFiles`，共 24 项；数据为空、按上游规则跳过的另进 `skippedEmptyFiles`。
- 导入侧：32 步里 7 类以外全部进 `AndroidBackupData.unsupportedFiles`，共 25 项，**与包内有没有该文件无关**；文件存在但解析失败的另进 `skipped`。
- 「未支持」多数是本端没有该功能（书源、RSS、HTTP TTS、主题包等），不是备份格式问题。新增一类支持要改导出/导入的接线（`BackupExporter.payloadOf`、`BackupService.SUPPORTED_IMPORT_FILES`、`applyStep` 与 `pages/Index.ets` 落库），并从 `BackupSupport` 清单删掉对应项；`BackupPlan` / `RestorePlan` 只列上游步骤，一般不用动。
- `service/backup/` 下另有四个上游纯逻辑转写目前没有调用方：`BookRestorePlanner`、`ReadRecordMerge`、`RestoreConfigNormalizer`、`ConfigXml`。因此 `config.xml` 两个方向仍按未支持处理（`ConfigXml` 尚未接进导出/导入流程）。

## 3. 与上游的行为差异

### 3.1 导入时跳过负 id 内置分组（有意偏离）

上游 `BookGroup` 只存用户分组，`Book.group` 的负 id 代表「在读 / 未读 / 本地」等**虚拟内置分组**，恢复时原样保留。本端 `book_groups` 没有这些行，`RestoreDataParser.groups` 直接跳过 `groupId` 缺失或 `< 0` 的行；书在「备份 groupId → 本地 group_id」映射里找不到对应项，`group` 落 `0`（全部）。这样不会凭空多出一批空分组，代价是这些书导入后统一归「全部」，需要手工重新分组。导出方向无影响：本端库里本来就没有负 id 行。

### 3.2 导出 replaceRule / txtTocRule 时重映射 id（有意偏离）

上游这两张表的主键默认值都是 `System.currentTimeMillis()`，实际是十几位时间戳；本端 `replace_rules` / `txt_toc_rules` 的 id 是 `1..N`。原样导出会撞上 Android 库里的规则 id：两边 `insert` 都是 `OnConflictStrategy.REPLACE`，撞上就**静默覆盖对方已有规则**（用 1..N 小 id 的规则包、其他 Legado 变体备份尤其容易撞）。

所以导出副本把 id 换成 `Date.now() + 序号`（`BackupExporter.exportReplaceRules` / `exportTxtTocRules`），本地库的自增 id 不动。代价是同一批规则两次导出会得到不同基数，Android 重复导入会各插一份（上游因 id 稳定而幂等）；这里优先保证不覆盖对方数据。

### 3.3 划线笔记跨端不互通（已知缺口）

| | 鸿蒙端 | 上游 Android HEAD |
| --- | --- | --- |
| 表 | `book_markings` | `book_marks` |
| 主键 | `time`（毫秒） | `id`（String） |
| 定位/样式 | `bookText` / `content` / `chapterIndex` / `chapterPos` 平铺 | `anchorJson`（锚点）/ `styleJson`（样式） |
| 其他列 | `bookName` / `bookAuthor` / `bookUrl` / `chapterName` / `note` | 同左 + `enabled` / `createdAt` / `updatedAt`，无 `chapterPos` / `bookText` / `content` |

- **鸿蒙 → Android**：包里是经典平铺格式。Android 的新实体要求非空 `id`（String 主键）与 `anchorJson`，Gson 读这份文件拿不到这两列，这批划线无法落库；上游对 `bookMarking.json` 的插入只捕获 `SQLiteConstraintException`，不能指望它一定被安静跳过（异常形态未验证，见「未验证」）。
- **Android → 鸿蒙**：新格式没有 `time`。`RestoreDataParser.bookMarkings` 丢弃所有 `time` 缺失的行，并在 `skipped` 记 `bookMarking.json（无可落库的划线：缺 time 或关联不到书）`。即使是经典格式，包里缺 `bookshelf.json` 或书名 + 作者匹配不到时也会整批丢弃。
- 结论：书架、书签、分组、规则、排版可以互通，**划线笔记两个方向都不通**。这不是解析 bug，是两端实体字段不同源（本端 MVP 沿用改版前字段，上游已切到锚点/样式 JSON）。
- 迁移时机：等本端阅读页接入真正的文本划线、需要把锚点/样式序列化落库（新增 `anchorJson` / `styleJson` 或等价列）时，一起做双向映射，并保留对经典格式的读兼容（历史备份）；不要只改导出侧。

## 4. 数据表与备份文件

### 包布局

- ZIP 根目录、无外层目录；每个条目是一个 UTF-8 JSON 数组（`readConfig.json` 也是一元数组）。
- 条目顺序 = `BackupPlan.steps` 顺序；写包在 `filesDir/backup` 暂存，临时包是 `cacheDir/tmp_backup.zip`，`finally` 里清理。
- 打包调用 `zlib.compressFile(stageDir, zipPath, { level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION, keepTopLevelFolder: false })`；`keepTopLevelFolder:false` 是条目落在 ZIP 根的关键（Android `Restore` 按根目录取文件）。
- 文件命名 `backupYYYY-MM-DD.zip`（`BackupExporter.nowZipFileName`，与上游无 WebDAV 设备名时同名）。

| 表 | 主键 | 对应备份文件 | 说明 |
| --- | --- | --- | --- |
| `books` | `id` 自增；`book_url` 唯一 | `bookshelf.json` | 导入按 `book_url` 覆盖；本地 `id` 不参与恢复 |
| `chapters` | (`book_url`, `chapter_index`) | 无 | 不备份、不恢复；章节由书源/本地文件重建（上游同样不备份章节） |
| `bookmarks` | `time` | `bookmark.json` | |
| `book_markings` | `time` | `bookMarking.json` | 见 §3.3 |
| `book_groups` | `group_id` 自增 | `bookGroup.json` | 见 §3.1；重复导入会新增重复分组（§5.3） |
| `replace_rules` | `id` 自增 | `replaceRule.json` | 导出 id 重映射见 §3.2 |
| `txt_toc_rules` | `id` | `txtTocRule.json` | 导出 id 重映射见 §3.2 |

`readConfig` 不是表：整份配置序列化后存在 `preferences` 的单键 `read_config_json`，备份时写成一元数组 `readConfig.json`。它是第 7 个导出文件，但不在上表 7 张表内。

## 5. 已知限制与排查

### 5.1 空列表不写文件

- 6 个 list 类（书架、书签、划线、分组、净化规则、分章规则）为空时**不写条目**，与上游 `writeListToJson` 的 `if (list.isNotEmpty())` 一致；导出结果记入 `BackupExportResult.skippedEmptyFiles`。
- `readConfig.json` 是 `text` writer，不受此规则约束，恒写出一元数组（没有用户配置时是默认 `ReadConfig`）。
- 导入侧：`present=false`（包里没这个条目）记 `skipped: "<file>（不存在）"`，不报错。
- 排查「导出包少了文件」：先看 `BackupExportResult` 的 `writtenFiles` / `skippedEmptyFiles` / `unsupportedFiles`，再对照 §2。目前这些明细只写日志，UI 只提示「备份已导出」/「已取消」。

### 5.2 readConfig 缺失 = null

- `readConfig.json` 不存在或为 `[]` 时，`AndroidBackupData.readConfig` 保持 `null`，`pages/Index.ets` 不调用 `saveReadConfig`，当前排版不受影响；`skipped` 会记 `（不存在）` 或 `（空列表）`。
- 用 `null` 而不是默认 `ReadConfig` 是刻意的：上游允许「不备份阅读配置」，拿默认值写库会把用户排版重置成出厂。
- 另一处限制：上游 `readConfig.json` 是排版样式列表（内置预设 + 用户自建样式；共享排版另存 `shareReadConfig.json`），本端只有一份，导入只取**第一项**；它不一定是用户在 Android 上当前选中的样式（当前样式由 `config.xml` 的 `styleSelect` 决定，本端不解析 XML）。第一项若是内置预设，导入后排版会变成该预设。

### 5.3 id 重映射、导入 id 与重复导入

- 导出重映射的原因见 §3.2：避免覆盖 Android 已有规则；本地库 id 不变。
- 导入侧本地 id 重新生成：`replaceRule` 解析时 id 归零，`replace_rules` 自增分配；`txtTocRule` 不保留备份 id，`TxtTocRuleRepositoryImpl.insert` 在 `id <= 0` 时用 `Date.now()`。注意 `Date.now()` 只有毫秒精度，同一毫秒内连续导入多条分章规则会撞主键、被 `INSERT OR REPLACE` 压成一条（代码可推、未实测）。
- 重复导入同一份备份：书架（`book_url` 唯一）、书签与划线（`time` 主键）是覆盖；净化规则、分章规则先 `deleteAll` 再插，等价替换；**分组每次都会新增**（`BookGroupRepositoryImpl.insert` 不去重），所以重复导入会多出同名分组，书会指向最后一次插入的那组。
- 划线导出是「按书架逐本查后汇总」（`BookMarkingRepository` 暂无 `queryAll`）：`bookUrl` 不在书架里的孤儿划线不会被导出（删书只清章节、不清划线）。data 层补上 `queryAll` 后应换成一次全表查询。

### 5.4 排查清单

- 导出返回 `null`：用户取消了系统保存框，不是失败。
- 导出抛错：picker、写盘或压缩失败会直接抛出；暂存目录与临时 zip 已在 `finally` 清理。
- 导入后划线没了：见 §3.3，Android 新格式会整批丢弃（`skipped` 有记录）。
- 导入后书全在「全部」：见 §3.1，内置分组或缺失分组映射不到本地 group_id。
- 导入后排版没变：`readConfig` 为 `null`（§5.2），或包内第一项本来就等同当前配置。
- 旧 `.json` 恢复只能恢复书签 / 净化规则 / 阅读排版，超过 8 MB 直接拒绝，且只认 `.json`（ZIP 请走「从 Android 备份恢复」）。
- 备份面板第一项「导出备份」的副标题仍写「写成 JSON 文件」，实际导出的是 ZIP；界面文案尚未同步，行为以本文为准。

## 代码位置

| 文件 | 职责 |
| --- | --- |
| `service/BackupExporter.ets` | 导出：读快照 → 按计划逐类写 JSON → `zlib.compressFile` → picker 保存；未支持/空列表记账 |
| `service/BackupService.ets` | 对外入口（`exportToFile` / `exportZipBackup`）；Android ZIP 解压 + 按 RestorePlan 分派；旧单文件 JSON 读取与解析 |
| `service/backup/BackupPlan.ets` / `RestorePlan.ets` | 导出 28 步 / 导入 32 步清单（上游 `Backup.kt` / `Restore.kt` 的转写） |
| `service/backup/BackupSupport.ets` | 未支持清单与原因文本（唯一出处） |
| `service/backup/RestoreDataParser.ets` | 包内 JSON → 本地模型，逐字段兜底与丢弃规则 |
| `service/backup/BackupConfig.ets` | `dbIsNotIgnored` / `keyIsNotIgnore` 判定（本端恒不忽略） |
| `pages/Index.ets` | 备份面板三入口、`doExport` / `doImportAndroid` / `doImport` 的落库编排 |
| `data/DbHelper.ets`、`data/*RepositoryImpl.ets` | 7 张表结构与 `queryAll` / `insert` / `deleteAll` |

## 未验证

- 真机上的保存框 / 选择框授权行为（picker 返回 URI 的读写权限时长）与取消路径。
- `zlib.compressFile` 的 `keepTopLevelFolder=false` 在真机产出的条目名（本地构建无法验证包内布局）。
- Android 端实际导入鸿蒙产出的 ZIP 的端到端结果，尤其 `bookMarking.json` 的失败形态（§3.3）。
- 同一天重复导出同名 `backupYYYY-MM-DD.zip` 时 picker 的行为（覆盖 / 自动改名 / 报错）。
