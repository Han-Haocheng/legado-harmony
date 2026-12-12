# b3-repoimpl-wave1

RepositoryImpl 口径 B 第三波第一批（Goal #162，B3 数据面 7 接口中的前 4 个）。
被测对象：4 个 cache 族 Impl 真身（产品 .ets 复制为 .ts 在 Node 直跑），17 场景上游语义硬断言。

## 逐接口 pin → 落点

| 上游（data/repository/*.kt，pin 2e2c63c3） | 本端落点（entry/src/main/ets/data/repository/） | 方法数 |
|---|---|---|
| BookCacheCleanupRepository.kt（20 行，实现 BookCacheCleanupGateway） | BookCacheCleanupRepository.ets（接口）+ BookCacheCleanupRepositoryImpl.ets | 2 |
| BookCacheManageRepository.kt（45 行） | BookCacheManageRepository.ets（接口）+ BookCacheManageRepositoryImpl.ets | 7 |
| BookContentProcessRepository.kt（50 行，实现 BookContentProcessGateway） | BookContentProcessRepository.ets（接口）+ BookContentProcessRepositoryImpl.ets | 6 |
| BookCacheMaintenanceRepository.kt（248 行，实现 BookCacheMaintenanceGateway） | BookCacheMaintenanceRepository.ets（接口）+ BookCacheMaintenanceRepositoryImpl.ets | 4 gateway + BookHelp 等价面 4（getCachedFileNames/countCachedChapters/clearBookCacheDir/moveBookCacheDir，上游 BookHelp.kt:775-779 承载） |

BookGroupMutation / BookImport / BookExportSettings 本批不做（另行派工）。

## 场景表（17）

| # | 场景 | 断言 |
|---|---|---|
| 01 | Cleanup clear 书不存在返回 false | miss=false（上游 :13-20） |
| 02 | Cleanup clear 命中删书目录返回 true | hit=true 且目录消失 |
| 03 | Cleanup clearAll 删根重建 | 根目录重建存在 |
| 04 | Manage flowBooks/flowSelectableGroups | 2 书/1 组 |
| 05 | Manage getAllBooks/getBook 命中与未命中 | 2/b1/null |
| 06 | Manage getChapterCount/getVolumeCount | 2/1 |
| 07 | Manage getChapterCacheInfo 逐书投影 | 2 条 |
| 08 | ContentProcess getForChapter null 映射 -1 | 0 条（TODO 缺口登记） |
| 09 | ContentProcess nextOrder=max+1 | 2 |
| 10 | ContentProcess setEnabled 后 flowForChapter | 1 条 |
| 11 | ContentProcess delete 软删后不可见 | 0 条 |
| 12 | Maintenance scanOrphanedChapters 分组 | 孤儿组=orphan（新布局 subject 命中） |
| 13 | Maintenance deleteOrphanedChapters 重判后删 | deletedEntries=1 |
| 14 | Maintenance scanRecountTargets | 1 书/1 章可重算/0 未解（c1 有已存字数被排除） |
| 15 | Maintenance recount 缺口显式抛错 | BMC-GAP-1（不造空实现） |
| 16 | Maintenance getCachedFileNames | 00000-a1.nb,00001-a2.nb（images 豁免） |
| 17 | Maintenance countCachedChapters | 2（新布局两章目录均命中） |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256 前 16 |
|---|---|
| cases/b3-repoimpl-wave1/case.json | 3c025cdf1ff152dc |
| cases/b3-repoimpl-wave1/src/prepare.mjs | 371c4aceaa016315 |
| cases/b3-repoimpl-wave1/src/scenarios.ts | 628d0d92fadfd74b |
| cases/b3-repoimpl-wave1/golden.json | 88a0fd6ecae8311c |

## 证据边界（替身可证/失效范围）

- **@kit.CoreFileKit 替身**：内存文件系统（fileIo 同步面 listFile/stat/readText/writeText/unlink/rmdir/mkdir/rename/open/write/close）。
  可证：路径拼接语义、目录/文件判定、递归删除行为与真身一致。失效：fd 生命周期简化（openSync 分配 fd 映射）、
  权限位、低存储/EBUSY 等真实文件系统行为不在本 case 证明内。
- **findOrphanSubjects 的历史布局行为（照抄不许修，上游注释登记）**：候选=目录 或 *.nb 文件，但孤儿 subject 是
  「去 .nb 主体名」，按条目名回查时历史 *.nb 文件永远查不到 → 被丢弃。新布局目录能命中。fixture 的孤儿是目录（带子文件），
  与「历史 *.nb 文件永远删不掉」的上游行为一致（A/B 类偏差登记见 docs/known-deviations.md 缓存维护节）。
- **缓存根 C 类偏差**：上游 externalFilesDir/book_cache → 本端 filesDir/book_cache（构造注入 bookCacheRoot），
  不随「卸载留外部存储」残留。替身失效范围以 BookCacheMaintenanceRepositoryImpl.ets 文件头登记为准。
- **busyBookUrls C 类偏差**：CacheBook/ReadBook 未落地，provider 默认空集合（无忙碌书等价）；CacheBook 落地后必须接线。
- **实体仅作类型面**：Book/BookChapter 等实体在场景中用 plain literal + getFileName 同签名替身（getFileName 公式
  与上游 BookChapter.kt:168-171 同：`%05d-md5(title).suffix`，title 固定 → 文件名预计算），不构造实体实例；
  实体字段 1:1 由 model 面自有 case 覆盖，不在本 case 证明内。
- **Maintenance 的 BookHelp 等价面 4 方法**不在 gateway 内（上游属 BookHelp），本批收进 BookCacheMaintenanceRepository
  接口（消费方 AppModule sink/BookshelfManageController/CacheBook.MaintenanceSavePort 经此类型调用），上游依据 BookHelp.kt
  对应方法，已在接口注释登记。

## 复现

```bash
apk2hap case --case cases/b3-repoimpl-wave1   # cwd=仓根；stages: prepare → replay → fidelity
```
