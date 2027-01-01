# data-d2-rule —— data 层批 D2：rule 实体 7 件（对账 + 拆分 + golden）

来源：任务卡 #688（承接侦察 #679 `.tmp-work/data-inventory.md` D2 批）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品基线 `origin/main` `9483b97`（2027-01-02）。上游前缀 `app/src/main/java/io/legado/app/`，产品前缀 `entry/src/main/ets/`。

## 裁定：拆出 7 个同名文件（选项 a）

- 上游 `data/entities/rule/` 是 7 个独立文件：`BookListRule.kt`（interface）、`SearchRule.kt`、`ExploreRule.kt`、`BookInfoRule.kt`、`TocRule.kt`、`ContentRule.kt`、`ReviewRule.kt`；
  只有 SearchRule / ExploreRule 实现 `BookListRule`（10 字段），其余 4 个是各自独立的 data class，无强耦合。
- 1:1 面要求同名对应；按 §5.1「拆旧同 PR 删除」，本 PR 把内联在 `data/entities/BookSource.ets` 的 7 个实体删除，落盘到 `data/entities/rule/` 同名 `.ets`，
  `BookSource.ets` 与 8 个产品消费点改 import，不留两套实现；公共 JSON 传输收敛到本目录唯一一份 `rule/RuleJson.ets`。
- 同批顺带对账解析面：7 个类统一为上游 `jsonDeserializer` 三分支（对象 / JSON 字符串 primitive / 其余 null）+ `StringJsonDeserializer` 字段强制 + `fromJsonObject` 坏输入捕 null；
  原实现只有 `TocRule.parse` 有 primitive 分支，其余 6 个类补上（golden s01–s06 的 `primitiveString` / `parseJsonString` 等项）。
  `BookSource.fromJson` 的 6 个规则字段也从 `fromJson` 改为 `fromJsonElement`（顶层同口径：对象 / JSON 字符串 / 其余 null）。

## 证据边界

- golden 由闭包内上游 Kotlin 真身 7 个 rule 文件 + `utils/GsonExtensions.kt`（`GSON` / `INITIAL_GSON` / `fromJsonObject`，供 6 个 `jsonDeserializer` 注册）
  经 kotlinc 编译执行产出（7 场景 / 140 项）；边界 stub 只经 `manual-extractions.json` 注入：`android.os.Parcelable`（空接口）、
  `kotlinx.parcelize.Parcelize`（注解）、`cases/_shared-stubs/gson` 共享 Gson stub。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 只改 import 后缀 / 接口名转 `import type`），
  覆盖 7 个 rule 实体 + `RuleJson.ets` 全部真身，无 case 侧替身。证明的是产品 ETS 语义与本案 stub 边界语义一致，
  **不是** ArkTS 运行时等价，也**不等于**原 Android 实现等价，不代表真实 Gson / Room / DAO 层等价。
- 替身可证范围：共享 Gson stub 覆盖 `fromJson`（String / JsonElement / Class / Type）、`fromJsonObject`、`toJson`、`JsonParser.parseString`、
  `JsonDeserializer` 注册分派、POJO 字段绑定（字段类型经 `deserializer` 读 String/Number/Boolean/Object/Array）、`StringJsonDeserializer` 口径的字段强制。
- 替身失效范围：(1) 共享 Gson stub 的 `serializePojo` 会写出 null 字段（真实 Gson 默认 `serializeNulls=false`），
  harness 的 `compactNoNulls` 只在上游侧剥掉 JsonNull 成员后再比，产品侧 `toJson` 必须自己省略 null（被 golden 强制）；
  (2) 真实 Gson 的 pretty JSON 字节形态与紧凑 `JSON.stringify` 的空白差不在断言内；
  (3) 非规范数字字面量的词法保留（如 `1.50`）不保证；(4) 上游数字/布尔 primitive 在 `BookSource.fromJson` 顶层会抛 `JsonSyntaxException`，本端统一返回 null；
  (5) `Parcelable` 生成实现与 `@Parcelize` 不搬；真实 Room TypeConverter / DAO / 调用方不在本 case。
- 未入 golden 的产品面：BookSource 其余 33 字段与实例方法（由既有 case 覆盖）；本次仅同步 `BookSource.fromJson` 的规则字段分派与 import。

## 范围（上游 7 文件 / 256 split 行）

| # | 上游（`data/entities/rule/`） | 行 | 产品落点 | 证据 |
|---|---|---|---|---|
| 1 | `BookListRule.kt` | 17 | `rule/BookListRule.ets` | golden s07（2 项，经 SearchRule/ExploreRule 投影） |
| 2 | `SearchRule.kt` | 39 | `rule/SearchRule.ets` | golden s01（23 项） |
| 3 | `ExploreRule.kt` | 42 | `rule/ExploreRule.ets` | golden s02（23 项） |
| 4 | `BookInfoRule.kt` | 43 | `rule/BookInfoRule.ets` | golden s03（23 项） |
| 5 | `TocRule.kt` | 34 | `rule/TocRule.ets` | golden s04（23 项） |
| 6 | `ContentRule.kt` | 44 | `rule/ContentRule.ets` | golden s05（23 项） |
| 7 | `ReviewRule.kt` | 37 | `rule/ReviewRule.ets` | golden s06（23 项） |

公共传输 `rule/RuleJson.ets`（本端新增、非上游文件）：`ruleFieldText`（Gson StringJsonDeserializer 口径）、
`ruleJsonElementObject`（jsonDeserializer 公共分派）、`ruleFieldJson`（toJson 省略 null）。

## 场景表（7 场景 / 140 项）

每个 rule 场景（s01–s06）各 23 项，结构相同：

| 项 | 断言 |
|---|---|
| defaults | 全字段默认 null（字段数 = 10/11/13/10/11/10 逐个 dump） |
| bindFull / fromJsonObject | 全字段 JSON 对象绑定（`fromJson` 路径与 `GSON.fromJson` 路径） |
| partialUnknown | 只给部分字段 + 未知字段被忽略，缺字段为 null |
| primitiveString | 入参是 JSON 字符串（`isJsonPrimitive`）→ 内容再解析成规则对象 |
| nullLiteral / arrayLiteral | 顶层 `null` / `[]` → null（jsonDeserializer 的 else 分支） |
| fieldCoercion | 字段给数字 / 布尔 / 对象 / 数组 / 空串 / null → 字符串强制口径 |
| serialize / serializePartial | `toJson` 紧凑 JSON 文本：键序 = 字段声明序、null 字段省略 |
| parseObject / parseJsonString / parseEmptyObject | 文本入口：对象 / JSON 字符串 primitive / `{}` |
| parseNullLiteral / parseArray / parseNumber / parseBool / parseEmpty / parseBad / parseNullInput | 顶层 null / 数组 / 数字 / 布尔 / 空串 / 坏 JSON / null 入参 → null |
| parseStringNonObject / parseStringArray / parseDoubleEncoded | primitive 内容是 `abc` 字符串 / JSON 数组文本 / 双重编码字符串 → null |

s07_book_list_rule（2 项）：`BookListRule` 接口 10 个公共字段经 SearchRule / ExploreRule 默认实例投影（全 null）。
## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/data-d2-rule --refs .tmp-work/refs --json --timeout 180000

# 单步（在仓根执行）
node cases/data-d2-rule/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/data-d2-rule/src/scenarios.ts
apk2hap verify-fidelity --golden cases/data-d2-rule/golden.json --actual out/case/data-d2-rule/actual.json --json
node scripts/gate-harmony-slice.mjs --no-cache
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=140`；`apk2hap case` 三 stage PASS。

golden 生成（开发期一次性；随后冻结入库）：

```bash
apk2hap gen-golden --lang jvm --src .tmp-work/refs/data-d2-rule/closure --main .tmp-work/refs/data-d2-rule/closure/Main.kt --manual-extractions cases/data-d2-rule/manual-extractions.json --out out/case/data-d2-rule/golden --json
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/data-d2-rule/golden.json` | `802b79674da11dc59bc5a029ce3f857b3e3763f7459f09a405775564b65a84a0` |
| `cases/data-d2-rule/actual.json` | `0b3878894bc7a9c1e1fb0bed87bb034d4fd39d7f369d6b7bfbf38737a266e193` |
| `cases/data-d2-rule/harness/Main.kt` | `3ae4feb90fc6c3e0fc2a06f934f1ed1f306dcec5f8e2aa6e792c4d750bcdd9b5` |
| `cases/data-d2-rule/manual-extractions.json` | `20b24c10d2384f30070381865d4993578ce15e2f922f61a8c4f0969eda47ddcb` |
| `cases/data-d2-rule/src/prepare.mjs` | `8f19d2f0c6129fe96842857ba4140a0d97fd38a16d4ae922e8f8c137f7a5e6e9` |
| `cases/data-d2-rule/src/scenarios.ts` | `35773c421b7bde39e8da966d79fc0ba9321349ca9a6c65a342167d73f1936664` |
| `cases/data-d2-rule/case.json` | `5908e1e267084850b4177d9f2ee89ed695abeaa2565806910217be821f29067a` |
| `entry/src/main/ets/data/entities/BookSource.ets` | `01c581cf6e23f9985bac52344fc717edfdc555dda29fe1b2bd6c7d5c6e62fd40` |
| `entry/src/main/ets/data/entities/rule/RuleJson.ets` | `69a65a224b6eee5eb68a805dd589abb4dadbbd9302f365510f0bc12b22259b73` |
| `entry/src/main/ets/data/entities/rule/BookListRule.ets` | `e99b62d2128d829a0221cf1c4d60e3049b8cbdb872475860a2d6aff5135970b5` |
| `entry/src/main/ets/data/entities/rule/SearchRule.ets` | `3a0b655aa28eed68cccb6e81b63d64d8dbcc471102b396b9a4233f0810a2d274` |
| `entry/src/main/ets/data/entities/rule/ExploreRule.ets` | `5caec0f7ac1e92941d2304551596267a28f6fc0e3587b9b85104708705032afe` |
| `entry/src/main/ets/data/entities/rule/BookInfoRule.ets` | `62f365e39dfe8fe576b17bbc49934f44de43b21e26a69607993ef3292e1493d3` |
| `entry/src/main/ets/data/entities/rule/TocRule.ets` | `cb68bf443cea9cb552353bf9bcf7d3ae69dfd176f92a4d7bc1bc4966390dcae2` |
| `entry/src/main/ets/data/entities/rule/ContentRule.ets` | `5256749bcb45d3af837d9a78ddd3c35c4a87a9de25b6845cbea3fc30a4aea535` |
| `entry/src/main/ets/data/entities/rule/ReviewRule.ets` | `f45fa5148d53691cd2db642900821f4b361b6a61ef99d887bfb63e5b6abf4766` |

## 转写面（重要）

- 7 个目标文件全部落盘同名 `.ets`，无未转文件；新增本端公共传输 `rule/RuleJson.ets`；`BookSource.ets` 删除内联 7 个实体（行数 1338 → 822）。
- 既有 import 同步（8 个产品文件，只改 import 路径，不动逻辑）：`data/BookDaoImpl.ets`、`data/BookSourceDaoImpl.ets`、`data/BookSourceRepositoryImpl.ets`、
  `model/webBook/BookChapterList.ets`、`model/webBook/BookContent.ets`、`model/webBook/BookInfo.ets`、`model/webBook/BookList.ets`、`service/source/schedule/SourceScheduler.ets`。
- 共享规则依赖的下游 case 同步：`data-d1-api`（钉 8 个新文件 + BookSource 新 sha）、`txt-toc-rule-selector`（改引 `rule/TocRule.ets` + `rule/RuleJson.ets`，删 BookSource 拷贝与旧 stub）、
  5 个 `readaloud-*` 与 `readaloud-wave1`（补 BookSource / BookDaoImpl 的 sha 钉）；均复跑 PASS。
- 已知未覆盖：Gson pretty JSON 字节形态、非规范数字字面量、上游数字/布尔 primitive 在 `BookSource.fromJson` 顶层的抛错语义（本端回落 null）；
  `ReviewRule` 列持久化差异（上游 `BookSource.Converters` 恒 null，本端正常读写）登记在 `docs/known-deviations.md`「data 层批 D2」节。

## 未验证风险

1. golden 来自共享 Gson stub，不是真实 Gson 库；与真实 Gson 的差异见「证据边界」。
2. 产品 `.ets` 只在 Node strip-types 下重放，未在本卡编译/可达性/设备上验证（整树构建与门禁由 Lead 统一跑）。
3. 8 个消费文件只改 import 行，未在本卡逐文件复测其业务路径（依赖整树构建与既有 case）。
4. `ReviewRule` 持久化差异未修（写域外），登记待收口。
