# refresh-toc-usecase —— 书架「检查更新」（RefreshToc）后端链路证据

被测物（产品真身，非转写）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/domain/usecase/RefreshTocUseCase.ets` | 用例本体（上游 `RefreshTocUseCase.kt` 63 行，pin `2e2c63c` 的端口化 1:1 落地） |
| `entry/src/main/ets/ui/main/bookshelf/RefreshTocPorts.ets` | 端口装配（AppModule/WebBook/BookHelp/applyTagGroupRules） |
| `entry/src/main/ets/ui/main/bookshelf/BookshelfViewModel.ets` | `checkUpdateAll`（并发上限/筛选/汇报，上游 `upToc`+`enqueueTocUpdate`+`startUpTocJobLocked`） |

## 证据边界（不许夸大）

- **无 golden**：闭包按 `--root <repo>/app` 抽会拉入 `model/webBook/WebBook.kt`（509 行）与 `AnalyzeUrl`/Rhino 的 JS 规则面，命中 s-tier 步 3c（外部库可行性闸）与 3d（自研耦合闸）
  → 按 PIPELINE 降级「人写移植 + 端口装配」。这与同域的 `ChangeBookSourceUseCase.ets`（249 行，同样无 case）先例一致。
- **s1 只证明步骤序**：去注释后逐锚点比对上游 `.kt` 与本端 `.ets` 的调用序列（25 锚点），不证明 Kotlin 语义逐位等价。
- **s3 是行为重放，不是 ArkTS 运行时等价**：把产品 `.ets` 逐字复制成 `.ts`（只改写 import 指向替身），用假端口驱动；
  替身面 = `Book`/`BookChapter`/`BookSource`/`BookType`/`addType`/`removeType` + 全部端口（WebBook/BookHelp/ReadBook/标签规则/仓库）。
  因此只覆盖「用例编排 + 端口调用序 + 结果读数」，不覆盖目录抓取、规则解析与真实落库（PIPELINE 硬性规则 8）。
- **mode=runner**：`gate-harmony-slice.mjs` 对 `mode!=="stages"` 的 case 判为「非切片」并排除，本 case 不进切片进度与等价覆盖率。

## 复现

```bash
node cases/refresh-toc-usecase/verify.mjs --json     # s1 步骤序 diff / s2 源级判据 / s3 行为重放
node cases/refresh-toc-usecase/verify.mjs --stage s3 # 只跑行为重放
```

判据：退出码 0 且 `pass=true`、`items=51`（s1 25 锚点 + s2 6 判据 + s3 20 断言）。上游工作副本缺失时 s1 记 SKIP（exit 0）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/refresh-toc-usecase/verify.mjs` | `b99c3a671989f0664b9d83084b8a7abfce98396346240719bc0de142a6da65dc` |
| `cases/refresh-toc-usecase/case.json` | `17378e6440e167ed21d0b8519e549484a55a70b90d92e1c007e60dded50e4119` |
| `entry/src/main/ets/domain/usecase/RefreshTocUseCase.ets` | `d65aebcd6f69d9bf0ffacecb7b28edc74d01eb155768f720fb2936ba29517877` |
| `entry/src/main/ets/ui/main/bookshelf/RefreshTocPorts.ets` | `1f2e80a1231af7402bd1c7da63a99ff746e3cd9f0fed9de27594399500177522` |

本 case 无 golden：上表锁的是**被测物与 harness 本体**（产物改动即哈希变化，便于复核）。
复验方式：重跑下方命令，并对上表重算 `sha256sum`。


## 未覆盖（登记，不阻塞）

- 目录抓取真身（`BookChapterList.analyzeChapterList` 的 `lastCheckCount/totalChapterNum/latestChapterTitle` 写入）本 case 用替身模拟；其真身另有既有链路（不在本卡写域）。
- 书架「未读角标 / 更新圆点 / 类型标签」的**渲染**未做（数据面已就位：`BookUiItem.totalChapterNum/lastCheckCount` + `isNew()/getUnreadChapterNum()`）。
- 设备点检（模拟器/真机）未做（装机与点检归 device 角色）。
