# 备份与恢复

导出与 Android 端 Legado 同构的 **ZIP 备份包**；恢复支持 Android 端 ZIP 与鸿蒙端历史单文件 JSON。

## 导出格式（对齐上游 `help/storage/Backup.kt`）

ZIP 根目录，无外层目录，每个文件都是 JSON 数组：

| 文件 | 内容 | 上游对应 |
| --- | --- | --- |
| `bookshelf.json` | `Book[]`（字段对齐上游 `data/entities/Book.kt`） | `appDb.bookDao.all` |
| `bookmark.json` | `Bookmark[]` | `appDb.bookmarkDao.all` |
| `bookGroup.json` | `BookGroup[]` | `appDb.bookGroupDao.all` |
| `replaceRule.json` | `ReplaceRule[]` | `appDb.replaceRuleDao.all` |
| `txtTocRule.json` | `TxtTocRule[]` | `appDb.txtTocRuleDao.all` |
| `readConfig.json` | `ReadConfig[]`（只有一份，上游是排版配置列表） | `readStyleGateway.exportConfigsJson()` |

规则逐条对照上游：

- **空列表不写文件**（上游 `writeListToJson` 的 `if (list.isNotEmpty())`）。`readConfig.json` 例外，无条件写出。
- 文件名、字段名与上游一致；`bookshelf.json` 里 `Book` 的 3 个鸿蒙端本地列（`id` / `addTime` / `readTime`）会随行导出，Android 端 GSON 忽略未知字段。
- 压缩用 `zlib.compressFile(stageDir, zip, { keepTopLevelFolder: false })`，条目落在 ZIP 根，与上游 `ZipUtils.zipFiles` 一致；Android 端 `Restore` 也按根目录取文件。
- 文件名 `backupYYYY-MM-DD.zip`，同上游 `getNowZipFileName()` 无 WebDAV 设备名时的结果。

### 未支持类别

鸿蒙端没有对应数据的上游备份项**不写入包**，但会在导出结果 `BackupExportResult.unsupportedFiles`
里逐项列出（文件 + 原因），不静默省略。完整清单见
`service/BackupExporter.ets` 的 `BackupExporter.UNSUPPORTED`，覆盖：`bookMarking.json`、
`bookSource.json`、`rssSources.json`、`rssStar.json`、`readRecord*.json`、`searchHistory.json`、
`sourceSub.json`、`httpTTS.json`、`httpTtsVoices.json`、`keyboardAssists.json`、`dictRule.json`、
`homepageModules.json`、`homepageCustomSets.json`、`highlightRule.json`、`highlightTagRule.json`、
`tagGroupRule.json`、`servers.json`、`directLinkUploadRule.json`、`shareReadConfig.json`、
`themeConfig.json`、`coverRule.json`、`config.xml`、`bubblePackages/`。

## 恢复

两条路，行为不变：

- **Android ZIP**（`readAndroidZip`）：只取 `replaceRule.json` / `bookGroup.json` / `txtTocRule.json`，
  先清空再写入；`bookGroup.json` 跳过负 id 的内置分组。
- **鸿蒙端历史单文件 JSON**（`importFromFile` + `parse`）：只接受 `.json`，覆盖书签与替换规则并应用阅读设置。

> 已知缺口：鸿蒙端自己导出的 ZIP 目前只能经 `readAndroidZip` 部分回读（规则/分组/分章规则），
> `bookshelf.json` / `bookmark.json` / `readConfig.json` 还没有导入实现。

## 行为

- **导出**：弹系统保存框，默认名 `backupYYYY-MM-DD.zip`；用户取消返回 null
- 写出失败直接抛错，暂存目录与临时 zip 在 `finally` 里清理，不留半套文件
- 限制：历史 JSON 备份 > 8 MB 直接拒绝（防呆）

## 代码

| 文件 | 职责 |
| --- | --- |
| `service/BackupExporter.ets` | 写包：数据快照 → 逐类 JSON → ZIP → picker 保存（对照上游 `Backup.backup()`） |
| `service/BackupService.ets` | 对外入口（`exportToFile` / `exportZipBackup`）+ 两条恢复路径 |
| `pages/Index.ets` | `openBackup`（确认框）、`doExport`、`doImport` |
| `view/BookshelfView.ets` | 顶栏「备份」入口 |
| `data/*Repository` | `queryAll` / `deleteAll` 供备份恢复使用 |

## 未验证

- 真机上的保存框/选择框授权行为（picker 返回的 URI 读写权限时长）
- `zlib.compressFile` 的 `keepTopLevelFolder=false` 在真机产出的条目名（本地构建无法验证包内布局）
- 同一天重复导出同名 `backupYYYY-MM-DD.zip` 时 picker 的行为（覆盖 / 自动改名 / 报错）
- Android 端实际导入鸿蒙端产出的 ZIP 的端到端验证
