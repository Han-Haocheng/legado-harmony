# case: book-readconfig（Book 访问器 + ReadConfig 懒建）

> 覆盖上游 `Book.kt:179-383` 的 **38 个成员访问器**与 `val config` 懒建（`:197-204`），29 items（含 1 条 today 分支形态断言 `S5:today-form`，不进 golden）。
> 机制：把产品 `data/entities/Book.ets` 与 5 个依赖复制成 `.ts` 由 Node 执行（只证明 ETS 语义等价）。

## 为什么有替身（C 类，需登记）

| 替身 | 原因 | 可证范围 | 失效范围 |
|---|---|---|---|
| `@kit.ArkTS` → `kitArkTs.ts`（空 `util`） | 平台模块在 Node 不可用；`Charsets.ets` 只在 `forName()` 函数体内用 `util.TextDecoder` | Book/ReadConfig 的字段与访问器语义 | 任何真实字符集解码（本 case 不触发） |
| `export enum` → 常量对象 | node v26 strip-only 拒绝 enum（`ERR_UNSUPPORTED_TYPESCRIPT_SYNTAX`）；本轮实测 `--experimental-transform-types` 已不存在 | 仅 `common/Constants.ets` 的 `BookOrigin`/`ReadTheme` 数值枚举 | 依赖 enum 运行时反射/reverse mapping 的代码（产品不用） |

## 断言 ↔ 上游

| 场景 | 断言 | 上游 |
|---|---|---|
| S1 | null backing 上 `setPlayMode(1)` → `readConfig` 非空且 `getPlayMode()===1`；其它字段默认 0 | `:197-204` + `:225-231` |
| S2 | `openCredits/closeCredits/audioGain` 读写 | `:207-241` |
| S3 | `reverseToc/useReplaceRule/reSegment` 读写 | `:242-273` |
| S4 | `pageAnim`：null→0、自定义原值、负值→0、图片书→3；`imageStyle/ttsEngine` | `:274-301` |
| S5 | `startChapter` 非模拟读进度；`simulatedTotalChapterNum` 非模拟=total、模拟=min(total, days*每日)；`startDate`；`translationMode` | `:312-362` + `BookExtensions.kt:710` |
| S6 | `unreadChapterNum`、`delTag` 位与、`realAuthor`、`displayCover/displayIntro` 回落、`folderName` 前缀 9 位 + md5(16) 与缓存 | `:179-185`、`:364-383`、`BookExtensions.kt:609` |

## 无 golden 覆盖（明确声明）

- 真实字符集解码（`Charset`/`forName`）与 `md5Encode16` 的**内容**：只断言长度/前缀形态；`MD5Utils` 已真跑但未与上游 MD5 对拍。
- 本地日期与时区：today 分支只做形态断言（`S5:today-form` = `/^\d{4}-\d{2}-\d{2}$/`，不进 expectedItems、不写 golden，但仍按 ok/fail 判定，不静默丢弃）；`getStartDate` 的面已改确定性断言 —— 先 `setStartDate('2020-01-01')` 再断言 `getStartDate() === '2020-01-01'`（旧口径把宿主当天日期冻进 golden，逐日漂移）。跨时区/跨午夜仍不覆盖。
- `getPageAnim` 的全局默认值：本端 `ReadBookConfig` 会反向 import 数据层，Book 不能引，全局默认取 `PageAnim.coverPageAnim`（= `ReadBookConfig.ets:187` 初值 0）、图片书取 `PageAnim.scrollPageAnim`（3，`constant/PageAnim.ets` 单源）；用户改过全局翻页动画时行为不同，已在 `Book.ets` 注释与本 README 登记。

## 复现

```
node cases/book-readconfig/run.mjs --json      # PASS 29 items
node cases/book-readconfig/run.mjs --update    # 冻结 golden.json
```

变异对照：把 `S1:roundtrip` 期望 1 改成 2 → `fail=1, drift=1`。

## 与 AudioPlay 的关系

`AudioPlay.ets` 现在直接 `book.setPlayMode()` / `book.readSimulating()`，不再经 host 端口；
host 只保留 `stopPlay/loadPlayUrl/saveChapterRead/random/chapterCount/simulatedTotalChapterNum`（后者留作注入假日期的测试双）。