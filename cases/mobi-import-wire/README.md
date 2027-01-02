# mobi-import-wire —— MOBI 导入闸接线（#345 收口）

本 case 替换 #345 时代的 `cases/mobi-import-fail-loud`（同 PR 删除旧 case）：旧闸口 fail-loud 拒识被删除，
`.mobi/.azw3/.azw` 改为真实接线——导入放行、解析分派到 `MobiBookParser`（不再回落 `TxtBookParser`）。

被测物（产品真身）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/service/MobiBookParser.ets` | 新增薄适配器：`BookParser` 契约 + `upBookInfo`，异步委托 `MobiFile.getChapterList/getContent`（抛错/null 归一） |
| `entry/src/main/ets/service/ImportService.ets` | 删整批拒绝闸/`collectUnsupportedMobiNames`/`isMobi` 早返回；`parseChaptersFor` 分派链插入 `Book.isMobi(book) ? this.mobiParser : this.txtParser` |
| `entry/src/main/ets/di/AppModule.ets` | `MobiBookParser` import / `private static mobiParser` / init `new MobiBookParser()` / `parserOf` 在 UMD 后、TXT 回退前加 MOBI 分支 |
| `entry/src/main/ets/service/localBook/import/ImportPlatform.ets` | `mobiUpBookInfo` 由空实现改为委托 `MobiBookParser.upBookInfo(book)` |
| `entry/src/main/ets/help/book/BookExtensions.ets` | 识别面（`importSuffixFilters` / `isMobiFileName` 与 `.mobi/.azw3/.azw` 后缀）未动，仅被静态读数引用 |
| `entry/src/main/ets/model/localBook/MobiFile.ets`、`entry/src/main/ets/lib/mobi/**`、`entry/src/main/ets/utils/Charsets.ets` | 合成 PDB smoke 真解析链（产品真身转 `.ts` 重放） |

## 场景表（7 场景 / 60 项）

| # | 场景 | 项数 | 断言 |
|---|---|---|---|
| s01 | `import-given-files` 放行并进入写链 | 12 | `.mobi/.azw3/.azw/.MOBI` + mixed + txt 对照均 `threw=false`，`ImportPlatform` spy 调用串 = `construct|prepare|createLocalBook|importFilesBatch` |
| s02 | `parseChaptersFor` 分派 | 8 | `sample.mobi` → `mobiParser` 被调、`txtParser` 零调用、落 1 章且回写 `totalChapterNum=1`/`latestChapterTitle=C1`；`sample.txt` 对照 → 仅 `txtParser` 被调 |
| s03 | 阳性对照（篡改副本） | 4 | 把 MOBI 分支条件改成 `false` 的 `ImportServiceTampered.ts` 必须回落 `txtParser`（`mobiParser` 零调用）；若篡改失效则与 golden 不符而 RED |
| s04 | 合成 PDB `kf6_basic` 真解析 smoke | 5 | `MobiBookParser.parseChapters` → `MobiFile` → `lib/mobi`：1 章、标题 `卷首`、url `0:filepos:0000000000`、正文 `AAABBBCCCZZ`（无原始 `<img`/`recindex:`） |
| s05 | 合成 PDB `exth` `upBookInfo` smoke | 6 | metadata 落库：`name=EXTH Title`、`author=Alice`、`intro=A desc`；`coverUrl` 落 `cacheDir/covers/<md5Encode16>.jpg` 口径 |
| s06 | 坏样本归一 | 4 | 文件缺失：`parseChapters` 不抛且返 `[]`、`loadChapterContent` 返空串、`upBookInfo` 置 `intro=书籍导入异常` |
| s07 | 源级接线静态读数 | 21 | ImportService/AppModule/ImportPlatform/MobiBookParser/BookExtensions 的锚点、顺序、旧闸符号归零与后缀表保留 |

## 证据边界（不许夸大）

- **0 真实 `.mobi/.azw3` 样本**：s04/s05 的 PDB 字节复用 `cases/mobi-b6/fixtures.json#kf6_basic` 与 `cases/mobi-b5/fixtures.json#exth` 的合成记录流，运行时写进 `out/case/mobi-import-wire/fixtures/` 的临时 `.mobi`。只证明这组合成样本上的接线与解析链，**不代表**真实 MZ/AMZ 书兼容；`lib/mobi` 的逐文件 1:1 证据在 `cases/mobi-b5`、`cases/mobi-b6`，`MobiFile` 编排证据在 `cases/model-m3-localbook`。
- **golden 是手写接线期望，不是上游 Kotlin 产出**：无真实上游输入输出对拍物（上游对 mobi 有真解析而非「拒识/接线」），golden.json 来自接线契约与上述合成 fixture 的已知节文本/元信息；它证明的是**本仓接线行为**，不作为 1:1 算法等价证据。
- **Node `--experimental-strip-types` 重放产品 `.ets` 复制出的 `.ts`**：证明 ETS 语义一致，**不等于**原 Android 运行时等价，也不是 ArkTS 编译器 / 真机运行时等价（PIPELINE 硬性规则 8）。
- **ImportPlatform 是 spy 替身**（`stubs/ImportPlatformSpy.ts`：只记录 `construct/prepare/createLocalBook/importFilesBatch`，`bookStore.writtenUrls()` 恒空）：可证「导入不再在写链前被拒」；失效范围＝真实 `RdbBookStore` 落库与 `LocalBook` 规划语义（由导入规划 case 与设备点检覆盖）。
- **Smoke 替身**（`smoke-stubs/`）：`kf6_basic` 节语料为纯文本（b6 golden 实测 `AAA/BBB/CCC/ZZ`，无 HTML 标签），`selectInDocument` 恒返回 `[]`、`outerHtmlOf` 回原文；因此 DOM 选择器/隐藏节点/图片 `recindex`/链接 `filepos` 改写路径**未在重放面**。`HtmlFormatter.format` 直通、`ImageKit` 直接抛错（由产品 `encodeCoverJpeg` 的 catch 归一到 null）、`LocalBook/FileUtils` 为最小替身（`getBookPFD` 用 `existsSync`，`getCoverPath` 用 Node md5）。失效范围＝真实 jsoup DOM、封面编解码与真实 `LocalBook` 语义。
- **s07 只读源码**：断言锚点与顺序，不执行 `.ets`、不证明运行时行为；产品依赖 sha 由 `prepare.mjs` 的 44 条钉保证（漂移即 exit 2）。
- **已知范围外缺口（保留原状）**：`MobiFile` 静态单例缓存按 `bookUrl` 复用且不重置 `fileDescriptor/mobiBookField`；阅读页 `ReaderView` 的 `imageParser` 联合类型未含 `MobiBookParser`，正文 `recindex:` 图片无字节通道（降级占位）；未做模拟器/真机点检。

## 复现

```bash
node cases/mobi-import-wire/prepare.mjs
node cases/_shared/runner.mjs --case mobi-import-wire
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/mobi-import-wire/golden.json --actual out/case/mobi-import-wire/actual.json --json
PATH="$HOME/.local/bin:$PATH" apk2hap case --case cases/mobi-import-wire --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/gate-harmony-slice.mjs --case mobi-import-wire --json
```

判据：`apk2hap case` 三 stage 全 PASS；`verify-fidelity` 输出 `verdict=PASS`、`fidelityPct=100`（60/60 项、7/7 场景）、`missingScenarios=0`、`totalItems=60`；`check-case-pin-drift --changed` PASS。

## 固定产物 sha256

| 文件 | 行数 | sha256 |
|---|---|---|
| `cases/mobi-import-wire/case.json` | 79 | `8b61d6958d35384f235a9558a0bd58d687315953f206f16a7c56c01e03c863c0` |
| `cases/mobi-import-wire/prepare.mjs` | 168 | `49bd0de9b5108e43be638d7fbd449ff197d0512b127f1a80711fb0014007cc6e` |
| `cases/mobi-import-wire/replay-plan.json` | 259 | `4ee692e5eeb38e9944798cb7b9e03ad12ef54a1bbbbe16e2e510c096b70e4e77` |
| `cases/mobi-import-wire/replay-import.ts` | 297 | `4f5980fe4c0b814b349eeaa9c7213bd728d6f55e48a98f0279ddd5ecb7d39305` |
| `cases/mobi-import-wire/golden.json` | 217 | `b3fba9f6eb34b7b90e6ef0fe3f778f26bd50691a28a94016522a3f543a4307c5` |
| `cases/mobi-import-wire/stubs/EntitiesStub.ts` | 56 | `3dbeef4b7853a5ab921341c92137974123dccd058688dce9895ad7ce9b373e98` |
| `cases/mobi-import-wire/stubs/ParsersStub.ts` | 38 | `db5627cc99f83a541d50c36fd816738f1eb1b967e5782cf07e75d9753275bd3b` |
| `cases/mobi-import-wire/stubs/ImportPlatformSpy.ts` | 26 | `9f54ab888d9bf7655d9e25e250abad498b0b57b8060b8f23b3f0e9b1d555220a` |
| `cases/mobi-import-wire/stubs/KitStubs.ts` | 6 | `0927a861849a31854a26759d6ddc981f99585868f4b892f42aa7c7e929e29a9e` |
| `cases/mobi-import-wire/stubs/SupportStub.ts` | 28 | `2eebddf810638fe3b8c0473fab04752b2532cc9b61f641f9c4be9e10dcfbce46` |
| `cases/mobi-import-wire/smoke-stubs/SmokeStubs.ts` | 100 | `6b5825cefc0d261a2cdb16f0887b088e9c6e867933e27c4cfd02649c7c8cf1ce` |
| `cases/mobi-import-wire/smoke-stubs/KitCoreFile.ts` | 25 | `6a78f56819d125a038396f28c1451fec799880d987c9e3410703cdceb928b9ce` |
| `cases/mobi-import-wire/smoke-stubs/KitImage.ts` | 10 | `3c7cc89c590949fb32896396506c15f8592e7a0382d81b540c886fa5e8141b83` |
| `cases/mobi-import-wire/smoke-stubs/KitArkTs.ts` | 15 | `0501fe4d3c82b564ee0ff34b0c410c36714e1c96e51c8b5e32eda321bd0bcc12` |

产品依赖的 44 条 sha256 钉见 `prepare.mjs` 的 `PRODUCT_PINS`（含本次改动的 4 个产品文件与 smoke 链 40 个文件）。

## 未覆盖 / 风险登记

- 无真实 `.mobi/.azw3` 样本与真机/模拟器点检（本 case 只做 Node 重放与源级读数）。
- 合成 PDB 仅覆盖 `kf6_basic`（分节纯文本）与 `exth`（metadata/封面落点）两个 fixture + 缺失文件坏样本；KF8/TOC/组合图片路径等其他 fixture 由 mobi-b5/b6 覆盖，不在本接线 case 重复。
- `ReaderView` 的 `imageParser` 未纳入 `MobiBookParser`（recindex 图片通道缺口按 #763 计划保留原状，另卡）；`MobiFile` 单例缓存语义未改。
- 旧 case `cases/mobi-import-fail-loud` 已删除（同 PR 替换即删除）；`docs/facts/gate-matrix.md` 的历史新增名单属快照，未在本卡改写。
