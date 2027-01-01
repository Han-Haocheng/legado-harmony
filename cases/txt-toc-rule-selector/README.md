# txt-toc-rule-selector（数据 / 逻辑 1:1 面 · 上游 golden）

上游（pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`）：

| 上游文件 | 行数 | 角色 |
|---|---|---|
| `app/src/main/java/io/legado/app/model/localBook/TxtTocRuleSelector.kt` | 66 | 选择器与计数（4 个纯函数场景的真源） |
| `app/src/main/java/io/legado/app/data/entities/TxtTocRule.kt` | 32 | 实体（fields + equals/hashCode） |
| `app/src/main/java/io/legado/app/data/entities/rule/TocRule.kt` | 34 | 规则实体 + `companion.jsonDeserializer`（三景的真源） |
| `app/src/main/assets/defaultData/txtTocRule.json` | 27 条 | 内置 TXT 目录规则资产 |

判层：`model/localBook`（逻辑层）+ `data/entities`（数据层）→ **1:1 面，必须有 golden**（`AGENTS.md` §4.1）。
本 case 属 issue #329（TXT 目录规则解析缺口补齐）；被测产品面是
`model/localBook/TxtTocRuleSelector.ets`、`data/entities/TxtTocRule.ets`、
`data/entities/rule/TocRule.ets` 的 `TocRule`（2027-01-02 #688 由 `BookSource.ets` 内联拆出为同名文件）、`help/DefaultData.ets` 的 `txtTocRules()`。

## 1. 场景表（8 场景 / 41 项 / fidelity 100%）

| 场景 | 页 | 判据 |
|---|---|---|
| `s01_same_score_low_serial_wins` | 2 | 两条规则命中数相同 → 序号小的胜；两种排列（ch1/loose2 与 loose1/ch2）都必须是序号 1 者，证明判定靠 `serialNumber` 而不是 pattern 宽窄 |
| `s02_invalid_pattern_skipped` | 2 | 非法正则（`第[`）在构造期抛错并被 `onInvalidPattern` 记账后跳过；全非法时 `best=null`，回调顺序 = 倒序遍历序（`invalid2,invalid1`） |
| `s03_min_gap_boundary` | 3 | `minGap` 是**严格大于**：k=5/minGap=5 → 只计 1 次；k=6/minGap=5 → 2 次；k=5/minGap=4 → 2 次 |
| `s04_empty_pattern` | 2 | 空匹配（`m.value.length === 0`）不计数（`num=0`）；单条空正则规则 → `best=null`；空正则 + 真规则 → 真规则胜 |
| `s05_default_toc_rules_27` | 28 | **27 条全量**逐条 `id|name|name|chapterRule sha256|serialNumber|enable`，外加集合级 `namesSha`/`chsSha`；产品 `DefaultData.txtTocRules()` 与上游资产逐条同值（禁只抽查前五条） |
| `s06_parse_object` | 1 | `TocRule.parse` 的 object 分支：`{"chapterName":"c1","chapterUrl":"u1","nextTocUrl":"n1"}` → 三字段就位、`nonNull=3` |
| `s07_parse_primitive` | 1 | primitive 分支：入参是 JSON **字符串** `"{\"chapterName\":\"c2\",\"isVip\":\"vip\"}"` → 内容再解析 → `nonNull=2`（这正是 issue #329 补的分支：改前该景 `nonNull=0`） |
| `s08_parse_null` | 2 | `null` 入参与 JSON 字面量 `null` 都返回 `null`（上游 `JsonDeserializer` 的 else 分支） |

页格式必须与 `src/Main.kt` 的 `esc` 逐字节一致（同一套 JSON 字符串转义：`\\\\` `\\"` `\\n` `\\r` `\\t` 与 <0x20 控制字符 → `\\uXXXX`）。

## 2. 上游副本与 pin 对拍

`git show <pin>:<path> | sha256sum` 实测（2026-12-15，上游工作副本 `/mnt/d/Project/legado-with-MD3`）：

| 上游路径 | pin blob sha256 | 本 case 副本 |
|---|---|---|
| `.../model/localBook/TxtTocRuleSelector.kt` | `cf858ca262d205c0d82d580be2f1d39a99eac678540e735c9f915d7720296fa1` | 逐字节相同（未抽取修改） |
| `.../data/entities/TxtTocRule.kt` | `9430631af95a4828e3c20031783133cf24ff96496d835bfb02206e39982b0ee7` | 抽取前相同；抽取后 `f0ddf20c3e9e60149582c83245226e872b22d9132c11ec9f0fa03e3954e44c91` |
| `.../data/entities/rule/TocRule.kt` | `effce50998e428af679448814c2c9ad393cac0f1fd400aac44e2cd67e806f407` | 抽取前相同；抽取后 `3f13ae2ad8167b6088774e6eb7674a494e3422bb2b74585468069d9b2c7d390e` |
| `app/src/main/assets/defaultData/txtTocRule.json` | `7af42b72fee4c44f8d213edd237e17710c916875037634bcc94ce19c41333a7c` | 逐字节相同（`upstream/txtTocRule.json`） |

手工抽取只删平台注解，不动字段与分支：

- `TxtTocRule.kt`：删 `@Entity`/`@PrimaryKey` 与两条 Room import；保留 `@SerializedName(value = "chapterRule", alternate = ["rule"])` 与 `equals/hashCode`。
- `TocRule.kt`：删 `@Parcelize`/`Parcelable` 与两条 android/kotlinx import；`companion.jsonDeserializer` 三分支逐行保留。

## 3. golden 生成（工具缺口登记）

**本 case 的 golden 不经过 `apk2hap gen-golden`**：闭包需要 `com.google.gson`（上游 `TocRule.jsonDeserializer`
与 `DefaultData.txtTocRules` 的解析器都是 Gson），而 0.2.1 的 jvm 分支只有 `--java-args`（javac 专用）
、没有「额外 classpath」旗标。改用等价的 kotlinc 直编 + java 直跑（两次输出逐字节相同才算稳定）：

```bash
cd <repo>                                        # cwd = 仓根
node cases/txt-toc-rule-selector/src/prepare.mjs

GSON_JAR="$HOME/.gradle/caches/modules-2/files-2.1/com.google.code.gson/gson/2.11.0/527175ca6d81050b53bdd4c457a6d6e017626b0e/gson-2.11.0.jar"
mkdir -p .tmp-work/case329
kotlinc -cp "$GSON_JAR" -include-runtime -d .tmp-work/case329/golden.jar \
  $(find cases/txt-toc-rule-selector/src -name "*.kt" | sort)
java -cp ".tmp-work/case329/golden.jar:$GSON_JAR" io.legado.app.model.localBook.Main \
  cases/txt-toc-rule-selector/upstream/txtTocRule.json > .tmp-work/case329/golden1.json
java -cp ".tmp-work/case329/golden.jar:$GSON_JAR" io.legado.app.model.localBook.Main \
  cases/txt-toc-rule-selector/upstream/txtTocRule.json > .tmp-work/case329/golden2.json
cmp .tmp-work/case329/golden1.json .tmp-work/case329/golden2.json   # 必须无输出
cp .tmp-work/case329/golden1.json cases/txt-toc-rule-selector/golden.json
```

实测环境：`node v26.15.0`、`kotlinc-jvm 2.4.21 (JRE 27.0.1.1)`、gson 2.11.0；
golden `sha256 = 30c344082546575a4048160c9c26a42a30cef91c666004f80ade7a6b28b4b5c2`、`5460` B（41 项 / 8 场景）。
`TXT_TOC_RULE_JSON` 环境变量与 `argv[0]` 二者其一给 json 路径即可。

## 4. 复现（复跑命令）

```bash
cd <repo>
node cases/txt-toc-rule-selector/src/prepare.mjs
node --experimental-strip-types cases/txt-toc-rule-selector/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/txt-toc-rule-selector/golden.json \
  --actual out/case/txt-toc-rule-selector/actual.json --json
# 期望：verdict=PASS / fidelityPct=100 / totalItems=41 / missingScenarios=0（NO_ITEMS 不算通过）

node scripts/gate-harmony-slice.mjs --case txt-toc-rule-selector --json
```

## 5. 证据边界（替身）

`prepare.mjs` 把三处平台 import 面换成 case 替身（只要求「导出名在场、模块可加载」，断言路径不调用它们）：

| 被测文件 | 被替换的 import | 替身 | 理由 / 失效范围 |
|---|---|---|---|
| `help/DefaultData.ts` | `ReadBookConfig / DictRule(Dao,Impl) / AppConfigStore / compatDsInt / AppDatabase / Logger / common / util` | `src/stubs/defaultDataImports.ts` | 本 case 只调 `txtTocRules()`（纯字面量构造）。**失效范围**：`readConfigs / dictRules / upVersion / 版本门控 / 落库` 在本 case **未被断言覆盖**（见 §6） |
| `data/entities/BookSource.ts` | `ExploreKind / FlexChildStyle / Cache / CacheManager / Logger / SourceScopeBindings / SourceScopeEvaluator / CacheDao` | `src/stubs/bookSourceImports.ts` | 本 case 只调 `TocRule.parse`（只依赖本文件内的 `TocRule/fromJson/nullableTextOf`）。**失效范围**：BookSource 的抓取/分组/JS 作用域面不在本 case |
| `utils/Charsets.ts` | `@kit.ArkTS` 的 `util` | `src/stubs/kitArkTs.ts` | 本 case 不跑编码路径；`KRegex` 只需要 `Utils.ts` 的类型面 |

**Gson boundary 替身**：harness 侧 `src/io/legado/app/utils/GsonCompat.kt` 用 `GsonBuilder().create()` 承载
上游 `GsonExtensions.kt:28-40` 的 `INITIAL_GSON`（上游那份另注册 MapFixed/Int/String 三个适配器）。
`TocRule` 的 10 个字段全是 `String?`，三个适配器都不参与该类型字段映射，故三景逐字段同值；
**失效范围**：任何依赖那三个适配器的输入（非字符串字段）不在本 case 证明内。

## 6. 转写面与未覆盖面（重要）

**已覆盖**：选择器两条纯函数（`selectTxtTocRule` / `countChapterLikeMatches`）、`TxtTocRule` 字段面（经 27 条对拍）、
`TocRule.parse` 三分支。

**本 case 未断言**（不许据此宣称等价）：

| 面 | 现状 |
|---|---|
| `TxtTocRule.equals/hashCode` | issue #329 已补；但其消费点（`BookSource.getTocRule() == source.getTocRule()` 等）不在本 case 输入面，**无数值 golden** |
| `TxtTocRuleDao.deleteDefault / minOrder / maxOrder` | 都是 RDB 读写，需真库；**本 case 无 DB** |
| `DefaultData.importDefaultTocRules` 与 `needUpTxtTocRule`/`upVersion` 门控 | 需 preferences + RDB；**未在设备上验证**（无 DB 读数），列未验证项 |
| `service/TxtFileAdapter.ensureDefaultTocRules` 表空兜底 | C 类替身，登记在 `docs/known-deviations.md`；其落库路径同样未在设备验证 |
| `TxtTocRuleDao.getByIds / enabled / disabled` | 上游有（`TxtTocRuleDao.kt:21-31`）、本端**故意不补**：全树无第二消费者（dao 的消费方只有 `TxtTocRuleRepositoryImpl` 与 `TxtFileAdapter`，两者都不走这三条）。按 issue #329 裁决登记为「无消费者缺口」，不写空实现、不加 golden |
| `TxtTocRule` 实体的 `fromJson / toJson` JSON 形态 | 上游靠 Room `@TypeConverters` + Gson（`BookSource.kt:300-325` 的 stringTo* 家族）；本端该实体只作 RDB 行映射（`TxtTocRuleDaoImpl.readRow`），**裁决不做** JSON 形态 —— 因此上游 `@SerializedName(alternate = ["rule"])` 的 `rule` 别名分支在本端**无消费面、无 golden** |
| 批量管理页项（规则多选 / 排序 UI） | issue #329 明确不做（属视图面，由批量管理页卡承接） |

## 7. 未验证项（交设备卡）

- `deleteDefault` 只清 `id<0`（内置规则 -1…-100）：SQL 面静态可读，**未在设备上跑**。
- `importDefaultTocRules`：「先 deleteDefault 再全量 insert」的落库后行数/字段（期望 27 行、`serial_number` 0…26）。
- `upVersion` 门控：冷启动 `needUpTxtTocRule()`（`txtTocRuleVersion < 4`）→ 迁移 → `markTxtTocRuleUpToDate()` 的顺序与「失败不写标记」。
- 以上三项均无 golden、无读数，属设备侧证据面。

## 8. 变异对照（meta 证据）

把 `.tmp/tree` 里 `BookSource.ts` 的 `TocRule.parse` 改回改动前形态（无 primitive 分支）后重跑：

- `verify-fidelity` -> `verdict=FAIL`、`fidelityPct=97.56`、`sameItems=40/41`、`sameScenarios=7/8`，差异只落在 `s07_parse_primitive`；
- 重跑 `node cases/txt-toc-rule-selector/src/prepare.mjs` 还原后 -> `verdict=PASS`、`fidelityPct=100`（41/41 项 / 8/8 场景）。

即本 case 真的钉住 issue #329 第 4 项改动，不是「看起来通过」。变异只发生在 gitignored 的 `.tmp/tree`，未进产品树。
