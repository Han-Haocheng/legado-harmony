# manga-page-source-extract — 漫画页图源抽取与绝对化

- 层归属：**逻辑层**（上游 `BookHelp.flowImages` + `NetworkUtils.getAbsoluteURL` 的纯函数面：漫画页图源 URL 的抽取与归一）。
- 上游：
  - `data/repository/manga/MangaChapterPageLoader.kt`（90 行；`load` 调 `BookHelp.flowImages(chapter, content).distinctUntilChanged().toList()`，随后构造 `MangaPageContent(url, index, total)`）
  - `help/book/BookHelp.kt:352-359` `flowImages`（`AppPattern.imgPattern.findAll` → `groupValues[1]`，空串跳过 → `NetworkUtils.getAbsoluteURL(chapter.url, src)`）
  - `utils/NetworkUtils.kt:166-176`（null/空 base → `relativePath.trim()`；`substringBefore(",")`）与 `:180-200`（abs/data/javascript 短路 + `URL(base, rel)` RFC 3986 解析）
  - `constant/AppPattern.kt`（`imgPattern`，只匹配双引号 `src`）
- 实现：`entry/src/main/ets/data/repository/manga/MangaChapterPageLoader.ets#extractImageUrls`（`58-82`）与 `entry/src/main/ets/service/source/engine/Utils.ets#getAbsoluteURL`（`23-31`）。

## 证据边界（必读）

**本案证明「岗位产品代码在该 oracle 场景集上逐值一致」，不等于与原 Android 实现等价。**

- golden 由 `src/oracle.mjs`（按上游语义**独立手写**、不复用产品实现）经 `gen-golden --lang js-ts` 两次 stdout 逐字节一致性校验后冻结；actual 由 `cases/_shared/runner.mjs` 把**岗位产品文件复制成 `.ts`**（只换 import 后缀）后在 Node 上离线重放。两条路径独立，比对面是 `results[{case,value}]`。
- 离线面 = 抽取正则 + URL 归一（`getAbsoluteURL` / `resolveUrl`）。**未覆盖**：真实 HTTP 拉取（`WebBook.getContentAwait`）、章节内容缓存与 `ChapterKey` 常驻、`LoadedChapter.close` 释放、`MangaPageContent` 的 `total` 字段（上游第三参，本端未传）。这些必须设备定论。
- **#375 已收敛（不再登记为差异）**：上游在 `load` 调用点对 `flowImages` 加 `.distinctUntilChanged()`（去**连续重复**，非全量去重；`MangaChapterPageLoader.kt:33-35`），本端 `extractImageUrls`（`58-82`）已合并实现同一语义。`s02_consecutive_dups` 的 `urls`（产品口径）与 `distinct`（上游订阅侧口径）两列因此恒等；`s13_nonconsecutive_dups`（`1,2,1`）把「不是全量去重」这一半语义固定在读数上。
- 边界替身：`Book` / `BookChapter`（`src/stub-entities.ts`）与 `AppModule`（`src/stub-appmodule.ts`，`load` 未触达），都落在转写面外。

## 判据结果（2026-12-15 实测）

| 项 | 值 |
|---|---|
| `verify-fidelity verdict` | **PASS** |
| `fidelityPct` | **100** |
| `sameItems / totalItems` | **53 / 53**（>0，非 `NO_ITEMS` 假通过） |
| `sameScenarios / totalScenarios` | 13 / 13 |
| `missingScenarios` | **0** |
| `gen-golden` 稳定性 | 两次 stdout 逐字节一致（`stable=true`） |

> 口径注：判据行写 **53/53 项、13/13 场景**（fidelity 100%（53/53 项、13/13 场景））。

## 转写面（重要）

| 文件 | 面 | 状态 |
|---|---|---|
| `data/repository/manga/MangaChapterPageLoader.ets#extractImageUrls` | 逻辑层 1:1（上游 `BookHelp.flowImages` + 调用点 `distinctUntilChanged` 去连续重复的同步等价） | **有 golden**（本 case） |
| `service/source/engine/Utils.ets#getAbsoluteURL / resolveUrl` | 逻辑层 1:1（上游 `NetworkUtils.getAbsoluteURL`） | **有 golden**（本 case） |
| `MangaChapterPageLoader.ets#load / retain / clear` | 控制层（缓存 LRU 与保留策略） | **无 golden**：判据是「模型对齐 + 操作结果可断言」，设备侧断言 |
| 上游 `AppPattern.imgPattern` 正则本身 | 常量 | 逐字照抄（只匹配双引号；单引号是上游既有局限，`s03` 固定为反例） |
| 真实 HTTP 拉取 / 章节内容缓存 / 资源释放 | 平台 + 协程面 | **平台 API 面，无 golden**，必须设备定论 |

## 场景（13 / 53 项）

| # | 输入 | 覆盖点 |
|---|---|---|
| s01 | 相对路径 + 根路径 + 协议相对 + 绝对 | `URL(base,rel)` 四条分支 |
| s02 | 连续重复 src（`1,1,2,2,2,3`） | 去连续重复；`urls` 与 `distinct` 两列收敛（均为 `1,2,3`） |
| s03 | 单引号 src / 无 src / 空 src | 正则既有局限 + 空串跳过 |
| s04 | 前后空白 / `javascript:` / `data:` base64 / base 带选项段 | trim 与三类短路 |
| s05 | 空 base | 只 trim，不绝对化 |
| s06 | 相对 base | 解析失败回落 rel |
| s07 | src 前后有其它属性 | 前向匹配边界 |
| s08 | 无 img 的内容 | 空列表（`load` 抛「章节内容为空」的前置面） |
| s09 | 大写 HTTP + 相对带 query | scheme/path 与 query 保留 |
| s10 | `file://` base | 非 http(s) base 分支；空 authority 序列化按 Java URL（`file:/manga/p.png`，2027-01-02 #686 依据 U6 golden c23 `http://`+`x`→`http:/x` 的 Java 探针修正 oracle） |
| s11 | 跨行标签 | 正则换行容忍 |
| s12 | base 带 fragment + 空 rel | `#` 保留 + 空 rel 不产项 |
| s13 | 非连续重复 src（`1,2,1`） | 只去连续重复、不做全量去重（三项全留） |

## 复现（cwd = 仓根）

```bash
"$APK2HAP_BIN" case --case manga-page-source-extract --refs refs --json
node scripts/gate-harmony-slice.mjs --case manga-page-source-extract --json
```

单步：

```bash
node cases/manga-page-source-extract/prepare.mjs
"$APK2HAP_BIN" gen-golden --lang js-ts --main cases/manga-page-source-extract/src/oracle.mjs \
  --out out/case/manga-page-source-extract/golden --json
node cases/manga-page-source-extract/prepare.mjs          # 冻结 golden.json
node cases/_shared/runner.mjs --case manga-page-source-extract > out/case/manga-page-source-extract/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/manga-page-source-extract/golden.json \
  --actual out/case/manga-page-source-extract/actual.json --items results --field value --json
```

## 固定产物

| 文件 | 说明 |
|---|---|
| `golden.json` | oracle 产物冻结（13 场景 / 53 项）；`prepare` 逐字节校验后落库 |
| `replay-plan.json` | `cases/_shared/runner.mjs` 的复制/替换清单（产品文件只换 import 后缀） |
| `src/stub-entities.ts` / `src/stub-appmodule.ts` | 边界替身，转写面外 |
| 产品真身 | `MangaChapterPageLoader.ets` sha256 `f868bb79…3edf7f`、`service/source/engine/Utils.ets` sha256 `c4ecd9e2…40137`（`prepare` 逐条断言） |
