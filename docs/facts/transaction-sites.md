# 多行写入事务站点：13 处清单 → 最终处置（2026-11-30 收口）

树 sha：`feat/m1-integration @ 2174d512c`｜日期：2026-11-30｜状态：**实测（代码审查口径，未构造故障注入）**
证据落盘：`.tmp-work/handover/06-transaction-sites.md`（过程清单，含每处改前/改后失败残留差异）。

## 1. 结论

**13 处站点全部有处置，剩余可包事务的站点 0 处。**

| 处置 | 处数 | 说明 |
|---|---|---|
| 已包 `AppDatabase.withTransaction` | 7 | 数据层多行/多表写 |
| 文件系统改造（临时文件 + rename / 回收站） | 4 | 事务包不住文件系统，改原子落盘 |
| 不适用（写是单语句，上游也无事务） | 1 | `#10` 误判，见 §4 |
| 无调用点但修了 7 条 SQL 缺陷 | 1 | `#2`，事务本体在上游未移植的 `HttpTtsRepository` |

同时修掉 **2 处「DAO 自开事务 → 不可嵌套」** 根因（不改现在不会红，但下次把调用包进外层事务必抛「已在事务中」）。

## 2. 判据与复算

原清单判据（已知有误，见 §4）：扫 `.ets` 方法体内 DB 写调用（`executeSql`/`INSERT`/`UPDATE`/`DELETE`/dao 写方法）计数 ≥ 2。

复算命令（只读，仓根执行）：

```bash
# 当前仍在事务入口内运行的多行写（应只剩 DAO 单语句与文件系统助手）
grep -rn 'withTransaction' --include='*.ets' entry/src/main/ets | wc -l

# 仍自开事务的方法：本批写域内已清零；写域外仍有 20 处（见 §6）
grep -rn 'store.beginTransaction()' --include='*.ets' entry/src/main/ets | grep -v 'AppDatabase.ets' | cut -d: -f1 | sort | uniq -c | sort -rn
```

## 3. 13 处逐条处置

| # | 站点 | 原判据 | 最终处置 | 证据 |
|---|---|---|---|---|
| 1 | `ReadAloudAudioStore.saveFrom` / `delete` / `deleteBook` | 记录行与音频文件双写 | **文件系统改造** | 临时文件 + `.trash-<ts>` 回收站；先移文件→删行→清回收站，删行失败移回 |
| 2 | `ReadAloudVoiceDaoImpl` 删+插整表重建 | 先 `deleteHttpVoices` 再 `upsertVoices` | **无调用点 + 修 7 条 SQL 缺陷** | 上游调用点 `HttpTtsRepository.kt` L41/52/79 未移植；DAO 层保持单语句，契约写进文件头 |
| 3 | `ImportService.parseChaptersFor` | `chapters` 覆盖写 + `books` 统计列 | **已包（按书一个事务）** | `chapterRepo.insert` + `bookRepo.update` 同一 `withTransaction` |
| 4 | `BookshelfAutoGroupRepository.applyPlan` | 建组 + 批量归组 | **已包** | 事务覆盖 `removeGroup` 清历史位 + `insert` + `bookDao.update(updates)` |
| 5 | `ReplaceRuleRepository.upGroup` | 批量改 `rule_group` | **已包** | 走 `updateAll()` 事务助手 |
| 6 | `ReplaceRuleRepository.delGroup` | 批量置 NULL | **已包** | 同上 |
| 7 | `ReplaceRuleRepository.topByIds` | 批量改 `sort_order` | **已包** | 序号先算完再一次性写，避免断号 |
| 8 | `ReplaceRuleRepository.update(rule[])` | 多行整行覆盖 | **已包** | 同上（`insert`/`addGroup`/`upOrder`/`bottomByIds`/`moveOrder`/`moveReplaceRule` 一并） |
| 9 | `RssRepositoryImpl` | `deleteOneByKey` 三表删 + 10 处多行改 `sourceGroup`/`customOrder`/`enabled` | **已包（11 个方法）** | 按一次调用一个事务，与上游 `SourceHelp` 每 key 一个事务一致 |
| 10 | `ImportBookshelfUseCase.importByJson` | 循环内 update/insert | **不适用（误判）** | 上游全文 0 处 `withTransaction`；`BookRepositoryImpl.insert`=1 INSERT+1 SELECT、`update`=1 UPDATE，单语句本身原子 |
| 11 | `ReadStyleRepository.importStylesIfBundle` | 多文件资产落盘 | **文件系统改造** | 两阶段：全部拷 `.tmp-*` → 成功后逐个 rename；拷贝阶段失败目标文件不动 |
| 12 | `ReadStyleRepository.exportStyles` | 外层 zip 直接写目标 | **文件系统改造** | 打 `.tmp-*` 后 rename；失败清临时，旧包不动 |
| 13 | `ReadStyleRepository.clearBgAndCache` | 逐个删未被引用的背景 | **文件系统改造** | 引用集 → 移入 `bg/.trash-<ts>` → 成功才真删；失败逐个移回 |

## 4. 判据的教训（本表最重要的部分）

**「方法里出现 ≥2 次写调用」不等于「多行写入」**：`#10` 的 `update`/`insert` 在 if/else 两分支里，每次只走一条，实际每本书只有一次写。
扫这类站点必须先看控制流（分支互斥 / 循环 / 顺序），再看调用次数；只数调用次数会产出「包了等于没包」的空事务。

## 5. 顺带修掉的根因（不改不会红，但下次必踩）

| 位置 | 问题 | 修法 |
|---|---|---|
| `BookChapterDaoImpl.insert` | 自开 `beginTransaction`，外层想把手写目录与书的统计包一起会抛「已在事务中」 | 改走 `withTransaction`（嵌套时复用外层） |
| `BookDaoImpl.replace` / `replaceAll` | 同上；导入接回、备份恢复一旦包外层即抛错 | 同上，并删除失效的 `rollbackQuietly()` |

两套事务入口不可交叉嵌套：`service/localBook/import/BookStoreRdb.runInTransaction` 是**同步**事务（自带 `txDepth`），`AppDatabase.withTransaction` 是异步入口，各数各的深度 —— 已写进 `AppDatabase.withTransaction` 注释。

## 6. 剩余同类隐患（不在本批写域，实测计数）

本批只处理了「清单内 13 处」与两处根因。全仓实测仍有 **20 处方法自开事务**（`grep 'store.beginTransaction()'` 排除 `AppDatabase.ets`），与 `BookChapterDaoImpl.insert` 同型：**一旦被包进任何外层 `withTransaction` 就会抛「已在事务中」**。

| 文件 | 自开事务方法数 |
|---|---|
| `data/ReadRecordRepositoryImpl.ets` | 9 |
| `data/BookSourceDaoImpl.ets` | 7 |
| `data/BookRepositoryImpl.ets` | 1 |
| `data/BookSourceRepositoryImpl.ets` | 1 |
| `data/AiProfileDaoImpl.ets` | 1 |
| `service/localBook/import/BookStoreRdb.ets` | 1（**同步**事务，自带 `txDepth`，属另一套入口，见 §5） |

处置方式与 `BookChapterDaoImpl.insert` / `BookDaoImpl.replace` 完全相同：改成 `AppDatabase.withTransaction`，语义不变、变为可嵌套。**迁移前不要把这些方法包进外层事务。**

## 7. 已知误差

- 全部结论来自**代码审查**，未构造故障注入实测（无法在无 ArkTS 运行时环境触发中途失败）。
- 「改前会留下什么」是按表语义推导的，不是观测到的现象。
- `#2` 的事务契约随上游文件未移植而无法验证，属**待验证**。
