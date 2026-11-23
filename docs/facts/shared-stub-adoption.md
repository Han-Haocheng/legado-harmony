# 共享 gson 桩实战验证：13/13 命中，但该切片仍不划算

树 sha：`harmony/ohos7`｜日期：2026-11-23｜状态：**实测（编译 + 双进程 golden）**｜来源：`.refs/b2/shared-stub-adoption.md`

## 结论

1. **共享库有效**：`AiToolAwareGenerationUseCase` 闭包 22 文件 / 2,980 行，需桩 20 个符号，**gson 13/13 全部由现成 `_shared-stubs/gson` 覆盖**，共享库**零增量**（24 个 Java 原样复制，`find -newer` 命中 0 个被改文件），闭包核心 `GsonExtensions.kt`（234 行）一行未改直接编译通过。
2. **试验 golden 稳定**：`stable=true, runs=2`，sha `bf8b7e22…`；第二个独立进程复核 `crossProcessSame=true`、`BYTES_SAME=1`。
3. **但该切片仍不该做**：不可覆盖 0% 只是"gson 那部分"，真实阻碍是 ① `kotlinx.serialization` 是**硬边界**（`@Serializable` 需编译器插件；替身运行期显式抛 `UnsupportedOperationException`，宁可失败不造假数据）；② 剩余 6 个工程符号会**链式拖出** `AiChatConversation`/`AiMemory`/`AiModelProfile` 等实体，与 gson 无关。full 22 文件闭包在 30 分钟内不收敛。

## 四条可复用发现

1. **注册型 adapter 只在顶层类型生效**：`Gson.java` 的 `typeAdapters` 只按顶层 `typeOfT` 查表，反射绑定字段时不查。所以"字段级定制 adapter"在共享库里天然不生效——切片不能靠它做字段级改写。
2. **`kotlinx.serialization` 属签名替身**：只能保证编译，不能保证运行期行为（显式抛错）。任何依赖它的切片，证据面自动缺一块。
3. **工程边界桩可机械生成**：rule 类去掉 `@Parcelize`/`Parcelable` 是纯规则变换（删 `import android.os.Parcelable`、删 `@Parcelize`、改父类型列表），可固化进 `prepare.mjs`，不必手写 7 个文件。
4. **"可覆盖"不等于"值得做"**：符号覆盖率是必要条件，Gate B（`evidenceCost/body`、`stubFiles ≤ 2×includeFiles`）才是充分判据。

## 原始报告（全文）

# 共享桩实战复评：AiToolAwareGenerationUseCase + shared gson

> 任务：验证 `cases/_shared-stubs/gson`（24 个 Java）能否真正替代手写桩。
> 结论先行：**gson 家族 13/13 全覆盖、不可覆盖 0%**，闸门放行；试验编译通过并产出**跨进程逐字节一致**的 stable golden；
> **共享 gson 一个类都没改**，额外成本是 6 个非 gson 小桩 + 7 个工程边界桩（机械剥离 `@Parcelize/Parcelable`）。

## 1. 静态复评（不写代码这一阶段的事实）

| 项 | 实测 |
|---|---|
| 入口 | `app/src/main/java/io/legado/app/domain/usecase/AiToolAwareGenerationUseCase.kt`（115 行） |
| 闭包（缩根 `--root <repo>/app`） | **22 文件 / 2,980 行**（include 9 / coupled 13；includeLoc 1,625 / coupledLoc 1,355）；无 `tools/` 污染 |
| 未解析符号 | **26 个 / 7 族** |
| 族分布 | gson **13**、java.io 4、kotlinx.serialization 3、kotlinx.coroutines 2、kotlinx.collections.immutable 2、java.lang 1、kotlin.math 1 |
| `manualExtractions`（工程侧边界） | **15 个**（5 个 gateway/stream 声明 + 6 个 rule 类 + 4 个 util 成员），与 gson 无关 |

### 1.1 gson 13 符号 vs 共享库已有类

| gson 符号 | 共享库对应类 | 判定 |
|---|---|---|
| `Gson` | `com/google/gson/Gson.java` | 可覆盖 |
| `GsonBuilder` | `GsonBuilder.java` | 可覆盖 |
| `JsonElement` | `JsonElement.java` | 可覆盖 |
| `JsonObject` | `JsonObject.java` | 可覆盖 |
| `JsonParseException` | `JsonParseException.java` | 可覆盖 |
| `JsonSyntaxException` | `JsonSyntaxException.java` | 可覆盖 |
| `JsonDeserializer` | `JsonDeserializer.java` | 可覆盖 |
| `JsonDeserializationContext` | `JsonDeserializationContext.java` | 可覆盖 |
| `Strictness` | `Strictness.java` | 可覆盖 |
| `ToNumberPolicy` | `ToNumberPolicy.java` | 可覆盖 |
| `internal.LinkedTreeMap` | `internal/LinkedTreeMap.java` | 可覆盖 |
| `reflect.TypeToken` | `reflect/TypeToken.java` | 可覆盖 |
| `stream.JsonWriter` | `stream/JsonWriter.java` | 可覆盖 |

**gson 族覆盖率 13/13 = 100%，无需新增任何 gson 类。**

### 1.2 三列总表（把 26 个未解析符号全部归类）

需要桩的符号 = 26 − 6（JDK/kotlin 标准库，javac/kotlinc 原生可解析）= **20 个**

| 列 | 符号 | 数量 | 占比 |
|---|---|---|---|
| **可覆盖（共享库现成）** | gson 13（上表）+ `kotlinx.coroutines.flow.Flow` 1（`cases/_shared-stubs/coroutines/Flow.kt`） | **14** | **70%** |
| **需新增** | `kotlinx.serialization.{Serializable,SerialName,json.Json}` 3、`kotlinx.collections.immutable.{ImmutableList,persistentListOf}` 2、`kotlinx.coroutines.flow.flow` 1 | **6** | **30%** |
| **无法覆盖** | —（`java.io.*` 4、`java.lang.reflect.Type` 1、`kotlin.math.ceil` 1 属 JDK/标准库，不算桩缺口） | **0** | **0%** |

**不可覆盖比例 0% ≤ 20% → 闸门放行（未 blocked）。**

### 1.3 与「22 文件全闭包」试验的差距（如实记录）

全闭包编译还需要 15 个**工程符号**桩（gateway 接口 5 + rule 类 6 + util 成员 4）。其中 gateway 接口会继续拖出
`AiChatConversation` / `AiChatMessage` / `AiMemory` / `AiModelProfile` 等实体，形成链式成本，**与 gson 无关**。
本试验因此把范围收敛到「gson 真正承载的闭包子集」（`GsonExtensions.kt` 234 行原样 + 6 个 rule 类 + `MapExtensions`），
这也是「gson 能否替代手写桩」这个问题的最小充分证据面。

## 2. 试验设置（`.refs/b2/shared-stub-adoption/trial/`）

| 组成 | 来源 | 是否改动 |
|---|---|---|
| `com/google/gson/**`（24 java） | **原样复制** `cases/_shared-stubs/gson` | **零改动** |
| `utils/GsonExtensions.kt`（234 行） | 闭包原样（未改一行） | 否 |
| `utils/MapExtensions.kt` | 闭包原样 | 否 |
| `data/entities/rule/{BookList,BookInfo,Content,Explore,Review,Search,Toc}Rule.kt` | 仓库真实文件，**机械剥离** `import android.os.Parcelable`/`import kotlinx.parcelize.Parcelize`/`@Parcelize`/`: Parcelable` | 仅去平台注解 |
| `kotlinx/coroutines/flow/Flow.kt` | 复制 `cases/_shared-stubs/coroutines/Flow.kt` | 否 |
| `kotlinx/coroutines/flow/FlowBuilders.kt` | 自写：`flow { }` 冷流构建器（真实现，8 行） | **新增** |
| `kotlinx/collections/immutable/ImmutableList.kt` | 自写：`ImmutableList` + `persistentListOf` + `toImmutableList`（真实现，25 行） | **新增** |
| `kotlinx/serialization/{Annotations,json/Json}.kt` | 自写：注解 + `Json`；**运行期显式抛 `UnsupportedOperationException`**（诚实失败，不造假数据） | **新增** |
| `androidx/annotation/Keep.kt`、`androidx/compose/runtime/Stable.kt` | 自写注解替身（运行期无语义） | **新增** |
| `Main.kt` | 8 场景 harness（toJson/fromJson/泛型/严格模式/流写出/注册 adapter/parser） | **新增** |

## 3. 编译与 golden 结果

```text
gen-golden --lang jvm --src .refs/b2/shared-stub-adoption/trial/src
  -> {"ok":true,"stage":"stability","stable":true,"runs":2}
      sha256 = bf8b7e22431e45feda2a3daae8dc9dcc536e6d009ab3b171ecef8b4a018585a1
第二次独立进程：
  crossProcessSame = true ; BYTES_SAME = 1
```

golden 场景（8 个，全部由**原样 GsonExtensions** 驱动）：

| 场景 | 观测 |
|---|---|
| s1_instances | `INITIAL_GSON/GSON/GSONStrict` 三个实例都构造成功（`com.google.gson.Gson`） |
| s2_to_json | Map 插入序保留 + data class 字段序（`{\"b\": 2, \"a\": 1, \"s\": \"x\"}`） |
| s3_from_json | `fromJsonObject<Row>` → `true:7/李四`；`fromJsonArray<Row>` → `true:2:1,2`（泛型 Type 路径可用） |
| s4_strictness | `{\"id\":\"42\"}` 绑到 Int 字段失败（`false:null`）；非法 JSON → `JsonSyntaxException` |
| s5_types | `genericType<Map<String,Int>>()` 得到 `ParameterizedType`；`fromJson(..., JsonObject::class.java)` 可用 |
| s6_stream | `writeToOutputStream` 写出 58 字节，内容与 `toJson` 一致 |
| s7_registered_adapter | **真实闭包用法**：`GSON` 上按规则类注册的 `jsonDeserializer` 生效（对象 → `书名/作者`；字符串包裹的 JSON → `.chapters`） |
| s8_parser | `JsonParser.parseString` 保留键序（`{\"b\":2,\"a\":[1,true,null]}`） |

## 4. 新增桩清单（仅这些，gson 零增量）

| 文件 | 类型 | 说明 |
|---|---|---|
| `kotlinx/coroutines/flow/FlowBuilders.kt` | **真实现** | `flow { }` 冷流；建议收进 `_shared-stubs/coroutines` |
| `kotlinx/collections/immutable/ImmutableList.kt` | **真实现** | 拷贝语义不可变列表；建议新建 `_shared-stubs/collections-immutable` |
| `kotlinx/serialization/Annotations.kt` | 签名替身 | `@Serializable/@SerialName` 只让源码可编译 |
| `kotlinx/serialization/json/Json.kt` | **显式不支持** | 运行期抛 `UnsupportedOperationException`（需编译器插件，手写不可能等价） |
| `androidx/annotation/Keep.kt` | 签名替身 | R8 注解，运行期无语义 |
| `androidx/compose/runtime/Stable.kt` | 签名替身 | Compose 注解，运行期无语义 |
| 7 个 `*Rule.kt` | 机械剥离 | 仓库真实文件去掉 `@Parcelize/Parcelable`，字段与 companion 全部保留 |

## 5. 结论：共享库是否真能降低 a lot 成本

**能，但边界要写清楚。**

- **省掉的**：gson 族 13 符号 / 24 类，此前同类切片（`ai-sse-utils`）手写 18 个桩里 gson 占 8 个 Java + 若干 Kotlin；
  本试验 **gson 侧一行没写**，直接把闭包原样 `GsonExtensions.kt` 编译通过并产出可对拍 golden。这是可复用资产，不是一次性收益。
- **没省的**：`kotlinx.serialization` 是**硬边界**——没有编译器插件生成 serializer，手写替身最多做到「能编译」，
  任何运行期调用都会失败（本试验选择显式抛错而不是返回假数据，避免产生假 golden）。
- **新增成本**：6 个小桩合计约 60 行，且 3 个（flow builder、collections.immutable、Keep/Stable）明显可跨切片复用。

## 6. 发现（建议回流到规则/README）

1. **注册型 adapter 只在「顶层类型」生效**：`Gson.java:114/286` 走的是 `typeAdapters.get(typeOfSrc/typeOfT)`，
   反射绑定字段时不查该表。这解释了 s4 的失败，也与 README「无 adapter 工厂链」一致，但值得写得更直白：
   **「按类注册的 adapter 对嵌套/字段类型不生效」**，否则切片会误以为能靠它做字段级定制。
2. **`@Serializable` 是编译期插件契约**：签名替身可让 22 文件闭包编译，但不能让 `AiMessagePartJson` 工作；
   若后续切片要跑序列化路径，必须另案（或转 TS 侧实现），不能靠桩。
3. **工程边界桩可机械生成**：7 个 rule 类的 `@Parcelize/Parcelable` 剥离是纯 sed 规则，可固化成 `prepare.mjs` 步骤，
   不必手写 7 个文件（本次为验证概念手动做了一次）。

## 7. 建议的下一步（供你裁决，我不自行改共享库）

1. 把 `flow { }` 收进 `_shared-stubs/coroutines/Flow.kt`（或新 `FlowBuilders.kt`），并在 README 矩阵补一行。
2. 新建 `_shared-stubs/collections-immutable`（`ImmutableList/persistentListOf/toImmutableList`）并补矩阵。
3. `gson/README.md` 支持矩阵补一句「adapter 仅顶层生效」。
4. `kotlinx.serialization` 单独目录 + 在矩阵里标「**签名替身，不可运行**」，防止被当成可用能力。

## 8. 复现命令

```bash
node cli/extract-closure.ts --root /mnt/d/Project/legado-with-MD3/app \
  --entry src/main/java/io/legado/app/domain/usecase/AiToolAwareGenerationUseCase.kt \
  --out .refs/b2/shared-stub-adoption/closure-min \
  --report .refs/b2/shared-stub-adoption/closure-report.json --json

node cli/gen-golden.ts --lang jvm \
  --src .refs/b2/shared-stub-adoption/trial/src \
  --main .refs/b2/shared-stub-adoption/trial/src/Main.kt \
  --out .refs/b2/shared-stub-adoption/trial/golden --json
```