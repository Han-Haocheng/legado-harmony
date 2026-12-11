# case: repoimpl-wave1（RepositoryImpl 第一波：root 高频族 8 接口 + 导出器）

## 范围

| 项 | 值 |
|---|---|
| 上游 | `data/repository/{Bookmark,TxtTocRule,ReplaceRule,TagGroupRule,DictRule,RuleSubscription,ReadAloudVoice,HttpTts}Repository.kt`（pin 2e2c63c3）+ `help/readaloud/speech/HttpTtsCatalogExporter.kt` |
| 被测 | 本仓 `data/repository/*RepositoryImpl.ets` 8 个实现 + `domain/usecase/SyncHttpTtsCatalogUseCase.ets` + `help/readaloud/speech/HttpTtsCatalogExporter.ets` |
| 模式 | runner（g1 上游方法面活体对照 / g2 本地实算硬断言 / g3 golden 保真） |
| 场景 | **45 个 / 45 项**（Bookmark 5、TxtTocRule 6、ReplaceRule 8、TagGroupRule 4、DictRule 4、RuleSubscription 4、ReadAloudVoice 5、HttpTts 7、Exporter 2） |
| 期望数字 | g1 方法面逐名 diff 差集 0/0（上游缺失时 SKIP）；g2 全部硬断言 PASS；g3 fidelity totalItems=45 全等 |

## 三阶段口径

1. **g1 upstream**：从上游仓现场正则抽取每个 `*Repository.kt` 的 `fun` 名集合，与本仓
   `data/repository/*Repository.ets` 接口方法集合做双向 diff（上游有本地无 = 缺实现；本地有上游无 = 多写）。
   这是「1:1 逐字对齐」的方法名面证据，直接连 pin 的上游源码，非快照。
2. **g2 data-local**：把被测 8 个 Impl + 2 个小件连同其依赖（实体 / DAO 接口 / 领域模型）按原目录树
   复制为 `.ts` 由 Node 直跑（`--experimental-strip-types` 语义），DAO 用本 case 的 Fake 替身
   （内存行集 + 调用日志），按上游语义逐场景断言（断言值注释里带上游 `文件:行`）。
   45 个场景的期望值**硬编码在 run.mjs 里**（来自上游源码阅读），不是从 golden 反推。
3. **g3 fidelity**：g2 的 actual 与 `golden.json` 逐叶比对（`totalItems=45`，防漂移）。

## 证据边界（转写面，重要）

| 部分 | 是否真身 | 说明 |
|---|---|---|
| 8 个 `*RepositoryImpl.ets` + 2 个小件 | 是（产品真身复制） | 被测主体；`AppDatabase.withTransaction` 走 case 替身（见下） |
| `data/AppDatabase` | 否（替身） | 真身依赖 @kit.ArkData/@kit.AbilityKit 与全量建表链，Node 不可载。替身只提供 `withTransaction(fn) = await fn()` 的顺序语义（单线程下与真身等价：嵌套由调用方结构保证）。**失效范围**：真身的嵌套去重（内层复用外层事务）与 RDB 回滚不在本 case 证明内。 |
| 8 个 DAO 接口 | 是（契约真身复制） | Fake 替身按接口方法面实现，调用日志是「转发到哪个 DAO 方法」的证据 |
| 实体（Bookmark/TxtTocRule/ReplaceRule/TagGroupRule/DictRule/RuleSub/ReadAloudVoiceEntity/BookVoiceBindingEntity/HttpTTS） | 是（真身复制） | 无装饰器，strip-types 可载 |
| `model/audio/ReadAloudTypes.ets`、`help/config/settings/SettingsEnums.ets`、`domain/model/readaloud/BookVoiceBinding.ets`、`domain/model/readaloud/SpeechHash.ets`、`utils/JavaRegexCompat.ets`、`domain/usecase/SyncReadAloudVoicesUseCase.ets` | 是（真身复制） | enum 由 deEnum 机械展开（node strip-types 不支持 enum） |
| SQL / RDB 会话 | 否 | Fake 内存行集承载；SQL 口径证据在各自 DAO/仓储 case（不在本 case 重复） |

## 复现

```
PATH="$HOME/.local/bin:$PATH" apk2hap case --case cases/repoimpl-wave1 --json
# 或分阶段：
node cases/repoimpl-wave1/src/prepare.mjs
node --experimental-strip-types cases/repoimpl-wave1/src/scenarios.ts
PATH="$HOME/.local/bin:$PATH" apk2hap verify-fidelity --golden cases/repoimpl-wave1/golden.json \
  --actual out/case/repoimpl-wave1/actual.json --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case repoimpl-wave1 --json
```

golden.json 由 stages[replay] 的 actual 冻结（改实现不许改 golden；重新冻结须先过方法面口径）。

## 固定产物 sha256（fixture 锚）

> 被测产品真身以 git 树为准（本 case 不内嵌产品文件哈希）；上表三处锚的 sha256 由 CI cheap-checks 与
> gate-harmony-slice 复算防漂移。golden.json 由 stages[replay] 的 actual 冻结（--update 语义等价），
> 禁止为迁就实现改动 golden。

| 锚 | sha256（前 16 位，复算命令 sha256sum） |
|---|---|
| cases/repoimpl-wave1/case.json | 8ebbd0db02e9bf42 |
| cases/repoimpl-wave1/src/prepare.mjs | ff92b5f488d35ae9 |
| cases/repoimpl-wave1/src/scenarios.ts | 1fb95edf03955f14 |
| cases/repoimpl-wave1/golden.json | 95214b5f94dab5b7 |


```
node cases/repoimpl-wave1/run.mjs --stage all --json
node cases/repoimpl-wave1/run.mjs --update   # 重建 golden.json（g2 实算覆写）
```

## 与上游的形态差异（唯一允许集）

- Flow → Promise 一次性快照（上游 flow*/observe* 全部为 Flow）；suspend → async。
- vararg → 数组/逐条循环；`Collection<Long>` → `number[]`；`Set<Long>` → `Set<number>`。
- `HttpTtsRepository.getAllSync/getNameSync`：上游 Room 同步查询，本端 DAO 全异步 →
  **C 类偏差（快照语义）**：Impl 维护「最近一次快照」，写操作与 getAll 后刷新；可证范围=写/读后
  与上游同值，失效范围=启动后未做任何读写时的首轮读（调用方消费顺序总是先写或 getAll）。
- `HttpTtsCatalogExporter`：Gson JsonArray → JSON.stringify（null 字段会显式落键，读取方两者都接受）。
- `BookmarkDao.getByBook` 按上游「书名+作者」定位（此前 port 类收 bookUrl 是本端 MVP 偏差，本波按上游改回，
  ReaderView 调用点同步改为 book.name/book.author）。
