# help-h2-bigdata（逻辑层 1:1 · help 其它域批 H2：RuleBigDataHelp + BookChapterExtensions）

来源：任务卡 #715（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H2）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-715-help-h2`。上游路径前缀 `app/src/main/java/io/legado/app/help/`，产品路径前缀 `entry/src/main/ets/help/`。

## 被测面（2 目标文件 + 2 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `RuleBigDataHelp.kt` | 145 | `help/RuleBigDataHelp.ets` | 书源/RSS 规则大变量落盘：put/get/has Book/Chapter/Rss + `clearInvalid`；md5 目录 `ruleData/{book,rss}/...`、`bookUrl.txt/origin.txt`、value=null 删值 |
| `book/BookChapterExtensions.kt` | 16 | `help/book/BookChapterExtensions.ets` | `getDanmaku`（章节变量优先、空串命中、null 回落 RuleBigDataHelp）/ `putDanmaku` |
| `crypto/CryptoUtils.kt` | 55 | —（闭包依赖，供 MD5Utils） | 上游依赖真身 |
| `utils/MD5Utils.kt` | 26 | 复用产品 `utils/MD5Utils.ets` | md5 编码 |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 4 个上游 pin 文件（RuleBigDataHelp / BookChapterExtensions / CryptoUtils / MD5Utils），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；14 场景 / 37 项 |
| golden sha256 | `17b1440188967f3713a460803e64833642eee536424dbcdbab265ae9018b6c6d` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（37/37 项、14/14 场景）、`missingScenarios=0`、`totalItems=37` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 4 条（RuleBigDataHelp / BookChapterExtensions / BookChapter / MD5Utils） |

## 场景表（14 场景 / 37 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_book_roundtrip | 3 | 写/读/存在性 + bookUrl.txt 内容 |
| s2_book_null_deletes | 3 | value=null 删值文件、has=false、bookUrl.txt 保留 |
| s3_null_key | 2 | key=null 与 key="" 同一 md5；has |
| s4_has_flags | 2 | has 前后 |
| s5_chapter_roundtrip | 3 | 章节变量读、缺失 null、书级 bookUrl.txt |
| s6_chapter_null_deletes | 1 | 章节 value=null 读回 null |
| s7_rss_roundtrip | 3 | RSS 读值 + 源级/链接级 origin.txt |
| s8_rss_null_deletes | 2 | value=null 删值但 origin 两文件保留 |
| s9_missing | 3 | book/chapter/rss 缺失分支返回 null |
| s10_clear_invalid_book | 4 | 有效书保留、无效书/无 bookUrl 目录清空内容但目录保留、stray 删除 |
| s11_clear_invalid_rss | 3 | 同形（origin 判定） |
| s12_empty_value | 2 | 空串值 ≠ null（文件存在且读出空串） |
| s13_danmaku_local | 4 | initial=null；putDanmaku → hello；null 回落 null；空串命中不回落 |
| s14_danmaku_fallback | 2 | 章节变量缺失 → RuleBigDataHelp 章节大变量；本地写入覆盖文件 |

## 平台替身与证据边界（平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H2 四档登记」）

- `RuleBigDataHelp.ets`：`appCtx.externalFiles` → `configure(filesDir)` 或 `AppModule.context.filesDir`（`<root>/ruleData`）；`File/FileUtils` → `@kit.CoreFileKit` fileIo（目录删除语义按 FileUtils.delete 复刻）；`withContext(IO)` → async/Promise（`clearInvalid` 返回 Promise）；`appDb.bookDao.has / rssSourceDao.has` → `AppModule.book.has / AppModule.rssSources.getByKey`（可注入 hook）。**可证范围**：上述 s1–s12；**失效范围**：真实 Android externalFiles 与 filesDir 的卸载残留差异、真实设备文件系统/跨进程持久化、未接真 Room DAO。
- `BookChapterExtensions.ets`：`variableMap["danmaku"]` → 解析产品 BookChapter.variable JSON 区分缺失与空串；`putDanmaku` 委托产品 `putVariable`。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 4 个上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（AppDatabase/appDb、FileUtils、externalFiles/getFile、Hutool Base64、kotlinx.coroutines、appCtx、BookChapter）。**golden 基于 stub，不等于真实 Android 文件/DAO 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（CoreFileKit 为 node:fs 垫片、AppModule/BookChapter 边缘依赖为同形替身，BookChapter/MD5Utils 为产品真身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

2/2 目标文件全部转写，无未转文件；产品侧删除了 `model/rss/RssBigData.ets` 并在 `BaseRssArticle.ets` 改引 `RuleBigDataHelp`（§5.1 替换即删除）。

## 复现

```bash
node cases/help-h2-bigdata/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h2-bigdata/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h2-bigdata/golden.json --actual out/case/help-h2-bigdata/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/RuleBigDataHelp.ets` | `14580b65660af95d310236067d4bba6f916a0b0f6258934b0581c79974ac9c11` |
| `entry/src/main/ets/help/book/BookChapterExtensions.ets` | `51f59ac481928955268a720cecf2f75629bce335552ab0e5d4828d97b7dc2234` |
| `entry/src/main/ets/data/entities/BookChapter.ets` | `97f6740671f8326c20e50cb6316784f8dc380e263619b5d7074d7e199cf52e80` |
| `entry/src/main/ets/utils/MD5Utils.ets` | `a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54` |
| `cases/help-h2-bigdata/golden.json` | `17b1440188967f3713a460803e64833642eee536424dbcdbab265ae9018b6c6d` |
| `cases/help-h2-bigdata/actual.json` | `160df54e792998f1b0f89ee77d435e3a87348bd3858b773e0a5a07d686927a58` |
| `cases/help-h2-bigdata/harness/Main.kt` | `7e51fed06ffe0550e9985e7cadeb5fd0711bf81f6e0ec5dbcc1cbf6fa87d4b12` |
| `cases/help-h2-bigdata/src/scenarios.ts` | `b4d8e236aee3a264ba2dc4904937fa37d009c056f015b33aff2f71fb9989c26a` |
| `cases/help-h2-bigdata/src/prepare.mjs` | `626a74df1edded857f3917c5dcc7ad5f5dbd152eb367d87541fd5134f053ede6` |
