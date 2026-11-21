# JVM → Kotlin/Native 改写清单（编译上游时实际撞到的）

> 来源：第 1/2/3 轮测量（model+utils 42 文件、domain 209 文件、data/entities 58 文件）。
> 只统计**真实编译诊断**，不是静态猜测。工具链：CPF Kotlin 2.2.21-1.3.0（ohosArm64）。

## 1. 语义类（Kotlin/Native 与 JVM 不同，必须改写法）

| # | 现象（编译原文） | 上游出处 | 改法 |
| --- | --- | --- | --- |
| 1 | `Unresolved reference 'System'`（domain 37 处，entities 82 处） | `System.currentTimeMillis()` / `System.nanoTime()` | `kotlin.time.TimeSource` / `kotlinx.datetime.Clock`；纳秒计时用 `TimeSource.Monotonic` |
| 2 | `Unresolved reference 'java'`（domain 20 处 / 11 文件） | `SimpleDateFormat`、`Date`、`Locale`、`AtomicLong`、`UUID`、`java.io.File` | 时间→kotlinx-datetime；原子→kotlinx.atomicfu；UUID→`kotlin.uuid.Uuid`；File→okio |
| 3 | `Cannot access 'fun String.codePointBefore(Int)': it is private in file` | 文本工具 | 手写 `codePointBefore`（用 `codePointAt(i-1)` 语义实现） |
| 4 | `'val stackTrace: NativePtrArray': it is private in 'kotlin.Throwable'` / `'fillInStackTrace' overrides nothing` | `exception/NoStackTraceException.kt` | 不再继承 Throwable 覆写内部成员；改为 `class X : Exception()` 或用 `@HiddenFromObjC` 无关方案：需要关闭栈捕获就删掉覆写 |
| 5 | `Cannot access 'interface Serializable': it is internal` / `Illegal annotation class 'Serializable'` | 缺 kotlinx-serialization 插件（不是语义差异） | 加 `org.jetbrains.kotlin.plugin.serialization` + 运行时（见版本表） |
| 6 | `@JvmInline` 无法解析（全仓 2 处） | value class 注解 | 去掉 `@JvmInline`，保留 `value class` |
| 7 | `@Parcelize` / `Parcelable` / `IgnoredOnParcel` 无法解析（entities 19+14+17 处） | Kotlin Parcelize 插件（Android 专属） | 移除 Parcelize；跨进程数据改序列化（kotlinx-serialization） |

## 2. 平台/库类（缺依赖或缺实现）

| # | 缺失符号 | 数量（domain / entities） | 归属 | 结论 |
| --- | --- | ---: | --- | --- |
| 1 | `androidx.room.*` 注解（ColumnInfo/Index/Entity/PrimaryKey） | entities 346 | Room | **CPF 的 Room fork 包名是 `androidx.room3`**，改 import 后可编（实测 1,260→709） |
| 2 | `Keep`(40) / `Stable`(19) | domain 59 | androidx.annotation / Compose runtime | 加 `org.jetbrains.compose.annotation-internal` 或删注解；`@Keep` 在 K/N 无意义，可删 |
| 3 | `GSON` / `JsonObject` | domain 64 | Gson（JVM） | 换 kotlinx-serialization；`JsonObject` 需要适配层 |
| 4 | `IO` / `java.io` | domain 33 | java.io | 换 okio（KMP） |
| 5 | `Character` | domain 23 | java.lang.Character | 用 `Char` 扩展或手写 |
| 6 | `MD5Utils`（java.security） | domain 26 | 自研工具 | 换 okio HashingSink / 自写（已有 C 侧 crypto 桥可复用） |
| 7 | `R` / `getString` | entities 20+16 | Android 资源 | 资源迁 moko-resources 或删默认值 |
| 8 | `data` / `help` / `utils` / `AppPattern` / `CacheManager` | 实体/domain 大量 | 上游其它层 | 属「分层依赖」，不是语言问题 |

## 3. 统计口径（三轮）

| 轮次 | 范围 | 文件/行 | 错误 | 其中 JVM 语义类 | 备注 |
| --- | --- | ---: | ---: | ---: | --- |
| R1 | model+utils 纯 Kotlin | 42 / 4,010 | 1,031 | ~67（含 System 37） | 工具链本身 OK（探针 0 错） |
| R2 | domain 全层 | 209 / 15,345 | 2,125 | 67 | 125 文件 0 诊断（60%） |
| R3-A1 | data/entities（无 Room） | 58 / 4,385 | 1,260 | System 82 | 52/58 是 Room 实体 |
| R3-A2 | entities + room3 包名改写 | 58 / 4,385 | 709 | System 82 | Room 注解可用；Parcelize/R/GSON 仍在 |

**结论**：语义类改写是**有限集合**（7 类、总量百级），平台库类才是主要工作量（GSON/okio/Room/资源/自研工具）。
## 4. Room + KSP 在 ohosArm64 上的实测规则（2026-11-21）

### 能跑通的部分
```
KSP fork：2.2.21-2.0.5（CPF Maven，插件 marker 存在）
任务名：:shared:kspKotlinOhosArm64（kspOhosArm64 有歧义）
KSP1 / KSP2 都能跑（ksp.useKSP2=true/false），产物一致
生成物：ProbeDb_Impl.kt / ProbeDao_Impl.kt / ProbeDbConstructor.kt
生成代码零 JVM 依赖（只 import androidx.room3.* / androidx.sqlite.* / kotlin.*）
```

### 两条反直觉但确定的写法规则
```
1. @Database 必须配 @ConstructedBy(XxxConstructor::class)（非 Android 目标强制）
2. 构造函数在 commonMain 写 expect object 且必须带 body：
     expect object XxxConstructor : RoomDatabaseConstructor<XxxDb> {
         override fun initialize(): XxxDb
     }
   **平台侧不要写 actual** —— Room 的 KSP 会生成 actual object。
   手写 actual 会报：
     [ksp] ...: The @ConstructedBy definition must be an 'expect' declaration
   （KSP1/KSP2、compiler alpha01/3.0.0 全部一致 → 是设计约束，不是版本 bug）
```

### 未解决：compiler 与 runtime 的 API 代差
```
room3-compiler 3.0.0-alpha01 生成：
  suspend fun createAllTables(connection: SQLiteConnection)  + performClear()
CPF fork runtime 3.0.0-alpha01-1.1.0-02 提供：
  fun createAllTables(connection: SQLiteConnection): Unit    （非 suspend，无 performClear）
→ 约 10 条编译错误（suspend 不能覆盖非 suspend / performClear 未解析）
```
CPF Maven 上 `room3-runtime` 有 fork 版（带 ohos 变体），`room3-compiler` 只有上游原版；
**fork 运行时没有对应的 fork compiler** → 需要逐版本试配对，或自建 compiler，或手写 DAO。
（当前正在跑 9 组 runtime×compiler 配对矩阵。）
