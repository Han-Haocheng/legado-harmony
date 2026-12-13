# cases/backup-rss-domain — 备份 RSS 域 golden 校验（issue #183 A1）

被测物：entry/src/main/ets/help/storage/Restore.ets 的 RestoreDataParser.rssSources()
（rssSources.json → RssSource[] 的字段级兜底解析；恢复链路 BackupService.applyStep 的 rssSources 分支）。

## 证据边界

- golden 基于「上游真源 + 固定 fixture」：fields/expected 由 golden 阶段现场从上游
  RssSource.kt（pin 2e2c63c3）主构造 45 字段默认值抽取并推导，**不是本端实现的输出**（不自证）。
- 判据范围 = 本案数据面解析语义（字段兜底 + 无效行丢弃）；不声称与原 Android 实现整体等价。
- 不在覆盖范围：恢复落库（AppModule.rssSources.insertSources）、导出收集（BackupExporter.collect → flowAll）
  属运行时链路（PR 点检项）；rssStar.json 未接入，维持 BackupSupport 登记。
- 重放为 ETS 语义重放（PIPELINE 硬性规则 8）：不是 ArkTS 运行时等价证据。
- A4（ascii2native 等缺口 JS 符号）：上游 pin 与 gedoor 上游均无此符号（三路 grep + gh code search 0 命中），
  按「等价性声明口径」不虚构；缺的 java.* 符号全属 L3 宿主面（A2 范围），不在本快修车道。

## 复现

```bash
node cases/backup-rss-domain/gen-golden.mjs && node cases/backup-rss-domain/replay.mjs | head -3 && node cases/backup-rss-domain/verify.mjs
```

门禁：

```bash
node scripts/gate-harmony-slice.mjs --case backup-rss-domain --json
```

## 判据

| 阶段 | 判据 |
|---|---|
| golden | 上游 .kt 现场抽 45 字段默认值 → golden.json（缺上游 exit 3 = SKIP） |
| replay | 真实函数体 Node 重放（stdoutFile=actual.json，stdout 纯 JSON）；重放前仅纯文本剥除 const raw/list 两处类型标注与 as 断言，逻辑零改动 |
| fidelity | golden.expected vs actual 逐字段项；verdict=PASS、fidelityPct=100、missing=0、totalItems>0（含 2 条丢弃断言：无URL行/null行丢弃） |

## 自验读数（2026-12-13，分支 fix/logic-quickfix-a1a4）

- 三阶段：verdict=PASS fidelityPct=100 totalItems=137 missing=0（135 字段项 + 2 丢弃断言）
- golden.json sha256 见下（--update 语义由 golden 阶段现场重抽承担）

```text
golden.json sha256: 1edb16ea432801690c7bdb506c6c69051649915fe8d5f3599d63e86d44a8bbe3
```
