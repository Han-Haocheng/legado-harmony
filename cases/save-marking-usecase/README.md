# case: save-marking-usecase（S 档人写移植）

> **证据边界**：golden 由 5 组**替身**驱动——`cases/_shared-stubs/gson`（Gson 替身）、
> `_shared-stubs/coroutines`（Dispatchers/withContext/调度器，以及 **`Sync.kt` 的 `Mutex`/`withLock`**）、
> `_shared-stubs/room`（Room 注解声明）、`_shared-stubs/hutool`（Base64）与 `stubs/GsonBridge.kt`（GSON 入口）。
> 它证明「TS 转写与**该替身语义**逐项一致」，**不等于**与原 Android 实现等价：真实 Gson 的 Unsafe 反射绑定、
> 真实 Room 落库、真实协程调度、真实 CSPRNG 的 uuid 都在证据范围外（逐条见 §未验证 / 风险）。

## 范围

| 项 | 值 |
|---|---|
| 上游入口 | `app/src/main/java/io/legado/app/domain/usecase/SaveMarkingUseCase.kt`（147 行） |
| ROI 依据 | `docs/facts/s-tier-roi-scan.md:61`：闭包 22 / auto 44 / agent 64 / setup 1100 → 超自动转写硬线（closureFiles ≤ 20），按人写移植 |
| 闭包 | `--closure-mode minimal`、`--root <repo>/app` 缩根；报告 **19 文件 / 2183 行**（include 7 = 808、coupled 12 = 1375），落盘 include 7，closureSha256 `42e50f426c24a6180d102c7aef0513d4f60008fc973fe1dabed12747817d3e14` |
| 闭包 3c/3d 闸 | 3c：外部符号族 Gson 13 + coroutines 4 + crypto/JDK 5 → 走 `cases/_shared-stubs`（已自测的语义替身，见 §边界 stub），不手写透传桩；3d：`manualExtractions 13` 命中硬闸②，故**降级人写移植**（本 case 即该通道产物） |
| 编译面 | 落盘 7 个 include − `GsonExtensions.kt`（prepare.mjs 删除）= **6 个上游源文件 + harness**；「≥2 个真实文件」判据实测满足 |
| 上游被逐字对应的代码 | 约 187 行（use case 147 + `TextProcessAnchor`/`TextProcessStyle` 17 + `normalizeProcessText` 7 + `md5Encode(String)`/hex 约 16） |
| 转写产物 | `src/store.ts`（527 行，含 GSON/MD5/UUID/Mutex 工具替身）、`src/replay.ts`（344 行） |
| 场景 / 项 | **14 场景 / 42 项** |
| 期望数字 | fidelity **100%（42/42 项、14/14 场景）**，missingScenarios=0、totalItems=42；adapt 残留 **0**；diff 漂移 typeOnly/importPath/needsReview/cannotPair 全 **0**；`apk2hap case` `pass=true counts={pass:6,warn:0,fail:0,skip:0}` |

## 复现

复现环境与 CLI 说明见 `docs/facts/case-readme-standard.md` §1。

```bash
# 0) 闭包（一次性；--root 缩到 app/，cwd = 仓根）
"$APK2HAP_BIN" extract-closure --root /mnt/d/Project/legado-with-MD3/app \
  --entry src/main/java/io/legado/app/domain/usecase/SaveMarkingUseCase.kt \
  --out .tmp-work/refs/b1/save-marking-usecase/closure-min \
  --report .tmp-work/refs/b1/save-marking-usecase/closure-min.json \
  --closure-mode minimal --json

# 1) 全链路（prepare → golden → replay → fidelity → adapt → diff）
ARKTS_PORT_CASE_REFS=$PWD/.tmp-work/refs "$APK2HAP_BIN" case --case cases/save-marking-usecase --json

# 2) 单点复核
"$APK2HAP_BIN" verify-fidelity --golden cases/save-marking-usecase/golden.json \
  --actual out/case/save-marking-usecase/actual.json --json
node --experimental-strip-types cases/save-marking-usecase/src/replay.ts > out/case/save-marking-usecase/replay-check.json
```

工具是全局 CLI（apk2hap-cli`0.2.0），仓内无副本；`--out`/`--logs` 一律落 `out/case/save-marking-usecase/`。

## 固定产物（sha256）

| 文件 | sha256 | 字节 |
|---|---|---|
| `golden.json` | `771b843d33b45be6df6ce1a848ecf7ae433e54d1dc2eca0d60c5eaea719ba252` | 5303 |
| `actual.json` | `0e9045216b3a4d07e087a2297f53ab2b3b7ae8477f1b478c3c75c80b42d2c868` | 5302 |
| `src/store.ts` | `e620f762a093ede3c8004eea3daee573ff567be75fed6f4aaabe0802a132ba6e` | — |
| `src/replay.ts` | `6ac3f24c044253c772b4993a98f27316e847c1d1fed9c8f8be7a1734c2d3e886` | — |
| `harness/Main.kt` | `3b2399572db76fe08dcdefcb9938d1097cabcfa84293df609470005268b9a31f` | — |
| `stubs/GsonBridge.kt` | `4f72406d7e3e38f75cace3556ea00937cd9d6d5c917f91068d4f776d9fea6d39` | — |
| `manual-extractions.json` | `b5e6c97240bdf074c7734b9e0b9c4086c3b008b227ef7a15465dedd717f6d80c` | — |

`actual.json` 是 replay 的 stdout 直出，比 `golden.json` 少 1 字节（尾换行方向不同）；逐项比对由
`verify-fidelity` 按 `{scenario,pages:[{text}]}` 做，42/42 全等。

## 边界 stub

> **独立仓（2026-11-29）**：`stubs/upstream/*` 三份「上游原文逐字复制」不随本仓入库——`manual-extractions.json` 里写
> `${UPSTREAM_ROOT}/app/...` 占位，`prepare.mjs` 解析成上游工作副本的绝对路径（`APK2HAP_UPSTREAM_ROOT` > 缺省
> `/mnt/d/Project/legado-with-MD3`，缺文件 fail-closed 退 2），并把**已解析副本**写到
> `out/case/save-marking-usecase/manual-extractions.json` 供 golden stage 使用（gen-golden 不做环境变量展开；`out/` 已入库忽略）。

| 文件 | 规模 | 来源 | 替身语义 / 为什么需要 |
|---|---|---|---|
| `_shared-stubs/gson/*` | 24 个 Java | 共享桩 | Gson 的 JSON 树 + pretty 输出；gen-golden 无 `--classpath`，本机 JVM 无法引真实 gson jar，只能走「Java 源参与编译」的替身 |
| `_shared-stubs/coroutines/Scheduler.kt`、`Flow.kt`、`Sync.kt` | 105 + 106 + 52 | 共享桩 | `Dispatchers.IO`/`withContext`/`runBlockingStub`、`Flow`（网关 `flowAll`/`flowByBook` 的返回类型）、`Mutex`/`withLock`。`Sync.kt` 的 `withLock` 是 `suspend inline`（2026-11-29 对齐上游签名，块内 `find`/`upsert` 挂起点才能编过；修前本 case 自带一份仅差 `inline` 的局部副本，已删——见 `docs/known-deviations.md`「共享桩缺陷」） |
| `_shared-stubs/room/Annotations.kt` | 59 | 共享桩 | `Entity`/`Index`/`PrimaryKey`/`ColumnInfo` 声明，只让上游实体源可编译（不解析 SQL） |
| `_shared-stubs/hutool/Base64.java` | 1 个 Java | 共享桩 | `CryptoUtils.kt` 的 `base64ToByteArray`（本切片不调用，但同文件必须可编译） |
| `stubs/upstream/BookMarking.kt` | 46 | **上游原文逐字复制** | `book_marks` 实体；`copy(...)` 与字段名/默认值都在 golden 断言里 |
| `stubs/upstream/BookContentProcess.kt` | 60 | **上游原文逐字复制** | 只为让 `BookContentProcessEngine.apply()` 编译（该函数不在转写面，行为不进 golden） |
| `stubs/upstream/BookMarkingGateway.kt` | 23 | **上游原文逐字复制** | 用例点名的 Gateway 契约 |
| `stubs/GsonBridge.kt` | 63 | **本 case**（C 类替身） | 上游 `GSON` 与 `fromJsonObject`。Gson 替身的 `fromJson` 要求 POJO 有无参构造器，而 `TextProcessAnchor` 是「有必填构造参数」的 data class → 反序列化改走顶层注册的树解析 adapter；序列化仍由替身的反射绑定完成，builder 选项照抄上游（LONG_OR_DOUBLE / disableHtmlEscaping / setPrettyPrinting） |

**为什么 `GsonExtensions.kt` 要退出闭包**：它 import 了 6 个 `data/entities/rule/*Rule.kt`（每个还带 `android.os.Parcelable` +
`Parcelize`，无 parcelize 插件编不过），且它的通用 `fromJsonObject` 走替身反射绑定必然在 `TextProcessAnchor` 上失败。
prepare.mjs 从闭包副本删除它并打印 `removedFromClosure`，替换物是上表的 `GsonBridge.kt`（覆盖范围写在文件头注释里）。

## 转写面（重要）

**已转（1:1）**：`SaveMarkingUseCase` 的 `save` / `find` / `findById` / `delete` / 私有 `anchor()`；
`BookContentProcessEngine.normalizeProcessText`；`TextProcessAnchor` / `TextProcessStyle` 两个模型；
`MD5Utils.md5Encode(String)` 的 UTF-8→MD5→小写 hex；`BookMarkingGateway` 中被 use case 调用的 5 个方法。

**未转（逐条，均不计入完成度，也不声称有 golden 覆盖）**：

| 未转项 | 位置 | 理由 |
|---|---|---|
| `BookContentProcessEngine.apply()` / `resolveRange` / `findTargetRange` / `normalizeForMatching` / `findClosestOccurrence` | 同文件 209 行中的约 200 行 | 消费方是渲染管线（`ContentProcessor` / `TextChapterLayout`），属渲染核心；本用例只调 `normalizeProcessText` |
| `TextProcessAction` / `MarkingEffect` | `BookContentProcessModels.kt`（105 行中的约 88 行） | `MarkingEffect` 属视图侧（5×1 格效果选择）；`TextProcessAction` 只被引擎 `apply()` 消费 |
| `CryptoUtils` 的 base64 / hmac / hexToByteArray | `help/crypto/CryptoUtils.kt`（55 行中的约 39 行） | 本用例只用 `digest("MD5", …)` + `toHexString`，其余在转写面内无调用方 |
| `MD5Utils.md5Encode(InputStream)` / `md5Encode16` | `utils/MD5Utils.kt` | 转写面内无调用方 |
| `MapExtensions.kt` 全部 | `utils/MapExtensions.kt`（32 行） | 闭包顺带收进来的工具扩展，本用例不调用 |
| `GsonExtensions.kt` 全部 | `utils/GsonExtensions.kt`（234 行） | 见 §边界 stub：由 `GsonBridge.kt` 接替；`INITIAL_GSON` / `GSONStrict` / `fromJsonArray` / `writeToOutputStream` 未转 |
| `BookMarkingGateway.flowAll` / `flowByBook` | `domain/gateway/BookMarkingGateway.kt` | 订阅面属目录 Sheet / 管理页（视图侧），use case 不调用 |
| `data/entities/rule/*Rule.kt`（6 个）、`FileDocExtensions` / `StringExtensions` / `UriExtensions` | coupled 12 中的 9 个 | 只因 `GsonExtensions.kt` 才被拉进闭包；它退出后不再需要 |
| `MarkingDelegate.kt` | `ui/book/read/MarkingDelegate.kt` | **视图侧/编排**：划线手势、编辑态、命中预填、Sheet 交互 |
| `ReadBookViewModel.kt` 的调用点 | `ui/book/read/ReadBookViewModel.kt` | **编排**：阅读进度、章节切换、UI 状态机——本切片刻意不搬 |
| DI 装配 | `di/appModule.kt:584` `singleOf(::SaveMarkingUseCase)` | 产品接入由 Lead 另派（`entry/` 写域不在本切片） |

## 与上游的差异（3 处形式差异 + 1 处替身语义差）

1. `withContext(Dispatchers.IO)` → 恒等（块内无真实挂起点）；`suspend` → `async`。
2. `Mutex.withLock` → 本文件 `Mutex`（FIFO 等待队列，与 kotlinx 单线程模型一致）。**并发去重不在 golden 覆盖内**：
   替身调度器无抢占，两次并发 `save` 的可观察结果与顺序执行相同。
3. `kotlin.uuid.Uuid.random()` → `Uuid.random()`（Math.random 生成 UUID v4 字符串）。golden 只断言长度 36 / 形状 /
   版本位 4 / 两次新增不同，**不断言**随机值与密码学强度。
4. **Gson 替身的 serializeNulls 与真实 Gson 默认相反**：替身固定输出 null 字段，真实 Gson 默认省略。因此
   `anchorJson` / `styleJson` 里会出现 `"textColor": null` 这类键。解析侧（`TextProcessAnchor` / `TextProcessStyle` /
   `MarkingEffect.fromStyle`）读到的仍是 null，语义等价；但**字节形态与真机持久化不同**，这是本 case 最大的已知偏差（C 类）。

## 语义要点（易错处）

1. **归一化只剥行首尾**：`normalizeProcessText` 逐行 `trim { code ≤ 0x20 || == '　' }` 后再整体 trim；行内 TAB 保留
   （s5 用 `a<TAB>b` 钉住），全角空格 U+3000 只在两端被剥。
2. **同锚点原地更新**：id 与 createdAt 保原值，styleJson / anchorJson / note / bookUrl / enabled=true / updatedAt 全刷新；
   `chapterName` 走 `ifBlank { existing.chapterName }`——传空串保留旧值（s2），传值则覆盖（s3）。
3. **锚点比较用归一化文本**：`find` 先用 `getByBook(name, author, chapterIndex)` 收窄，再比 `chapterPosition` +
   归一化 `selectedText`；chapterIndex 参与 gateway 查询但不参与逐行比较（s6 / s7）。
4. **坏 anchorJson 不抛异常**：`fromJsonObject(...).getOrNull()` 把解析失败与缺字段都降级为 null → 该行跳过（s8）。
5. **空白文本 fail-closed**：`require(normalized.isNotBlank())` 抛 `IllegalArgumentException("Selected text is empty")`，
   且发生在拿锁之后、查库之前（s4 的 `calls=` 为空即证）。
6. **Int 是 32 位有符号**：颜色 0xFFFF0000 序列化成 -65536；TS 侧必须 `| 0` 回转（首版漏这一步，42 项里 5 项红）。

## 未验证 / 风险

1. 真实 Gson 的 Unsafe 反射绑定、`SerializedName`、字段命名策略、泛型 TypeVariable 解析全未覆盖；替身也**不保证**
   严格度与数字策略与真实 Gson 逐点一致（见 `_shared-stubs/gson/README.md` 的不保证项）。
2. 真实 Room 落库、`book_marks` 表索引/迁移、跨线程事务不在证据内（room 桩只提供注解声明）。
3. 并发双击去重：Mutex 替身的 FIFO 语义与真实 `kotlinx.coroutines.sync.Mutex` 只在单线程模型下等价；无抢占、无超时。
4. uuid 用 Math.random：格式与唯一性形状已断言，密码学随机性未验证；产品接入应映射平台 `util.generateRandomUUID`。
5. `isBlank` 用 JS 的空白类近似 Kotlin `Char.isWhitespace() || isSpaceChar()`：ASCII、U+3000、NBSP 实测一致，
   其他 Unicode 空白边界（如 U+180E）未对拍。
6. U+2028 / U+2029 的转义按 Gson 语义实现，但样本未含这两个码点，未实测。
