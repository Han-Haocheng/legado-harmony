# help-h6-font-loader（逻辑层 1:1 · help 其它域批 H6：FontLoader）

来源：任务卡 #753（侦察 #698 批 H6 · case help-h6-font-loader）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-753-help-h6`，被测 FontLoader，落点 `entry/src/main/ets/help/`（上游 `app/src/main/java/io/legado/app/help/`）。

## 被测面（1 目标文件）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `FontLoader.kt` | 196 | `help/FontLoader.ets` | isFontFileName（`(?i).*\.[ot]tf` 全串匹配）/ listFontFilesInDir / fontDir / FontFolderRead（NotConfigured/Loaded/Empty/Unreadable）/ FontScanResult / scanFontFiles（私有字体目录 + 配置文件夹同名优先合并）/ importFontFiles（名字判定 + 流拷贝 + 日志）/ readFontFolder / readTreeFontFolder（documentId → treeDocumentId → DocumentFile 三取法） |

## 复用核对

- `node scripts/find-reuse.mjs FontLoader` 未登记；产品 `help/` 无 FontLoader 实现；`ReadStyleRepository`/`HighlightRuleAssetTransfer` 的 fontDir 是各自内联路径（非同名能力复制，本批不强行改引）。
- `FileDoc` 复用产品 `service/localBook/import/Models.ets#FileDoc`（唯一真源，不另定义）。
- FontLoader 接线（issue #759）：`data/repository/ReadStyleRepository.ets#fontDir` 已改引 `FontLoader.fontDir`；`HighlightRuleAssetTransfer` 只接收 fontDir 参数、无 FontLoader 调用点（核对无改引必要）；`ThemeConfigViewModel` 与字体选择 UI（上游 FontSelectGrid/FontSelectSheet）未移植，用户可见入口待 UI 域接线。

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 1 个上游 pin 文件（FontLoader.kt），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；FontLoader 8 场景 / 71 项 |
| golden sha256 | `82fcc1173266cb04955c3b86f4a23d205c8ae1c95fde59c477229eae82eccfd8` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（71/71 项、8/8 场景）、`missingScenarios=0`、`totalItems=71`（FontLoader） |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 2 条（FontLoader.ets / service/localBook/import/Models.ets） |

## 场景表（8 场景 / 71 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s01_is_font_name | 15 | 正则矩阵 14 例（.ttf/.otf/大小写/后缀错/换行/目录后缀/尾点）+ count |
| s02_list_dir | 4 | 目录仅列字体文件（目录名 .ttf 被 isFile 过滤、顺序排序）；缺失/文件 → null；空目录 → size=0 |
| s03_scan_null_folder | 5 | fontDir=font / null；folder=NotConfigured；私有字体含目录条目（listFileDocs 无 isFile 过滤）；无日志 |
| s04_scan_file_folder | 4 | file:// 目录：folder=Loaded；同名以配置文件夹优先（priv1Size=5）；字体/非字体/目录过滤；无日志 |
| s05_unreadable | 6 | 不存在路径 / 指向文件 → Unreadable + 私有字体回落 + 日志「字体文件夹不可访问: …」（临时根路径归一化为 <ROOT>） |
| s06_empty_folder | 3 | 空目录 → folder=Loaded(空)，字体回落私有；无日志 |
| s07_content_tree | 21 | content:// tree 五分支（A documentId 命中 / B treeDocumentId 命中 / C DocumentFile 空表 → Empty / D 三取法全抛错 → Unreadable / E 首取法空表继续第二取法）+ 日志与调用记录 |
| s08_import_fonts | 13 | 7 个 URI（字体/流失败/非字体/displayName 抛错/嵌套名取 basename/大写扩展名/lastPathSegment 回落）→ imported=4、目录文件与内容、日志、openedStreams；mkdir 失败 → 0 + 日志；filesDir=null → 0 无日志 |

## 平台替身与证据边界（FontLoader · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H6」）

- `FontLoader.ets`：`java.io.File` → 路径 string + @kit.CoreFileKit fileIo；`Context.getExternalFilesDir(null)` → 调用方传 filesDir（与 AppModule 既有 C 类口径「externalFiles 无对应物以 filesDir 顶替」一致），`fontDir(filesDir)` = filesDir/font；SAF（android.net.Uri / DocumentsContract / DocumentFile / contentResolver）→ 可注入端口 `FontPlatform`（getDocumentId/getTreeDocumentId/treeChildren/documentFileChildren/displayName/readBytes）；`AppLog.put(msg[,e])` → `Logger.warn(msg)`（只记消息文本）；`Uri.lastPathSegment` → lastPathSegment（decodeURIComponent，失败保留原文）。
- **可证范围**：s01–s08（文件名判定、纯目录扫描、file:// 目录读取/合并、四分支合并、三取法顺序与降级、导入拷贝/日志/异常）。
- **失效范围**：默认平台 `DefaultFontPlatform` 的 content:// 三取法在鸿蒙无对应 API（显式抛错 → Unreadable，需宿主注入 FontPlatform 才能读选择器内容）；真实 SAF provider 行为、真实 File I/O 权限/ROM 差异、Stream 分块拷贝、多语言 AppLog 记录、FontLoader 的 UI 接线（未接线）。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（android.content.Context / android.net.Uri / DocumentsContract / DocumentFile / FileDoc + listFileDocs + treeChildren / isContentScheme / AppLog）。**golden 基于 stub，不等于真实 Android 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（FontLoader + service/localBook/import/Models#FileDoc 产品真身；CoreFileKit→node:fs 垫片 / AppLog→__logState / SAF 平台端口场景内替身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

1/1 目标文件全部转写，无未转文件。

## 复现

```bash
node cases/help-h6-font-loader/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h6-font-loader/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h6-font-loader/golden.json --actual out/case/help-h6-font-loader/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/FontLoader.ets` | `12565cfb848233513e52dab3c038e1ec1da4a2094afeecbfffdeee79d30a99b9` |
| `cases/help-h6-font-loader/golden.json` | `82fcc1173266cb04955c3b86f4a23d205c8ae1c95fde59c477229eae82eccfd8` |
| `cases/help-h6-font-loader/actual.json` | `19efbce3f9c136aa17d703283f095807f2ed86109638cfb1bd84fa1a3251a5c3` |
| `cases/help-h6-font-loader/harness/Main.kt` | `2ed35f2c8ac9f8d2d6938930d6b862d46279d096dd2dae8bef0c4fba3dfc3073` |
| `cases/help-h6-font-loader/src/scenarios.ts` | `b1465ff057babc0fbafcb7bbe5281d771f2d540ea5f981ec70acfcf42e3c5979` |
| `cases/help-h6-font-loader/src/prepare.mjs` | `672fad3b8c77c1befc2fb630f959cac7a1f0ce290c3ec66959748c3b8ac019bf` |
