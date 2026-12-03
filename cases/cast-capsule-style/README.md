# case: cast-capsule-style（朗读胶囊样式 —— JVM golden + 产品侧 runner 两面）

**证据边界（重要）**：本 case 有**两个互不替代的证据面**，任何一面都不能替另一面作保。

| 面 | 对象 | 判据 | 结论 |
|---|---|---|---|
| A JVM golden（§4.1） | 上游 `CastCapsuleStyle.kt`（本类 12 字段 + isDefault + 日夜回退 + safe + copy） | `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=8` | 实测四项全中（8 项、8 场景） |
| B 产品侧 runner | `CastCapsuleStyleStore.ets` 三键 / signature / 夜间 resolved + `fromJson` 边界 | `pass=true`、44 项断言 | 实测 pass=true（44 项） |

面 A 比的是上游 Kotlin（kotlinc 真跑，两次逐字节一致）与产品 `.ets` 同一批 8 个场景的文本；面 B 是把产品 `.ets`
转成 `.ts` 在 Node 跑（只证 ETS 语义等价，**不是** ArkTS 运行时等价，PIPELINE 硬性规则 8）。
证据只到「与本案 golden/断言一致」这一步；不把结论外推到 Android 运行时——那一步不能由本 case 证明。

上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`：
- `app/src/main/java/io/legado/app/feature/reader/core/cast/CastCapsuleStyle.kt`（12 字段 + 8 成员方法：5 几何 + backgroundColor/backgroundImage/isDefault；companion 4 常量与 safe/Default）
- `app/src/main/java/io/legado/app/help/readaloud/cast/CastCapsuleStyleStore.kt`（3 键 + signature + 夜间 resolved）

闭包：`apk2hap extract-closure --root <repo>/app --entry src/main/java/io/legado/app/feature/reader/core/cast/CastCapsuleStyle.kt`
→ `refs/b2/cast-capsule-style/closure-min`，**2 文件**（CastCapsuleStyle.kt + 同包 CastCapsuleGeometry.kt），
`closureMode=minimal`、stubs 0、effectiveIncludeLoc 222；harness 由 `prepare.mjs` 拷进闭包，闭包内不预置 stub。
`case.json` 的 `upstream.paths` 只列闭包内的 `CastCapsuleStyle.kt`（`${refs}` 占位，工具按 refs 展开做就绪检查）；
`CastCapsuleStyleStore.kt` 不进闭包（见「转写面」），由 B 面 runner 取证。

## A 面 golden 覆盖（8 场景 / 8 项）

| 场景 | 断言 |
|---|---|
| `s1_defaults` | 12 字段默认值逐个（声明序，`cornerRadius=100\|…\|showPool=true`） |
| `s2_keyOrder` | 上游 `@SerializedName` 声明序（java 反射读注解）；对拍产品 `toJson()` 的键序与键名 |
| `s3_isDefault` | 新建实例与 `Default` 常量都是 true，`Default` 恒等自身 |
| `s4_fieldWiseNotDefault` | 12 个字段各改一个值 → `isDefault()` 全为 false（12 行） |
| `s5_bgColor` | 日间取 bgColor；夜间有值取 bgColorNight；夜间 0 回落 bgColor；双 0 取 0 |
| `s6_bgImage` | 夜间空串回落日间图；两者都空取空串 |
| `s7_safe` | `safe(null)` 回 `Default`（同一实例）；非空原样返回 |
| `s8_copy` | `copy()` 逐字段照抄（对拍产品 `clone()`） |

## B 面 runner 覆盖（44 项断言）

| 组 | 断言 |
|---|---|
| a 空库读 | 三类胶囊都取默认样式（12 字段逐个 ×3）；TYPES 顺序 `role\|placeholder\|bgm`；`PREFS` = `cast_prefs`；只开 1 个 prefs 文件；盘上空；signature = 0 |
| b 三键读写 | 写 role → 盘上键名 `capsuleStyle_role` + JSON 字面量逐字节断言（键序 = 字段声明序）+ 读回/日间 resolved/`fromJson` 回读一致；写 bgm 后 role 盘上值不变 |
| c signature | 连续两次写差值 = 1；`reset` 也 +1；reset 后回默认且盘上为默认 JSON；计数不进 prefs |
| d 夜间 resolved | 夜间值优先；折叠后 `bgColorNight=0`/`bgImageNight=''`；夜间未设回落日间；切回日间复原 |
| e resolved 缓存 | 同 signature + 同模式返回同一实例；写一次后缓存失效并取到新值 |
| f 默认判据 | `new CastCapsuleStyle().isDefault()`、`Default` 逐字段、改一个字段即 false、`safe(null)`/`safe(x)` |
| g fromJson | 缺字段取 data class 默认值（`{"cornerRadius":42}` → 42 + 其余默认）；坏 JSON / 空串 / null 一律 null |

期望值在 `replay.ts` / `golden-replay.ts` 里写成上游字面量，不 import 产品常量——默认值、键名、夜间回退被改坏才会红。

## 转写面（重要：未覆盖的部分不计入任何一面）

| 未覆盖 | 理由 |
|---|---|
| `CastCapsuleStyle` 的 5 个几何方法（cornerPx / avatarCornerPx / avatarDiameter / avatarLeft / avatarCenterOffset） | 纯「算位置」，2026-12-02 裁定归前端面/渲染核心（屏卡用 ArkUI 测量实现）；且都要 `CastCapsuleGeometry.avatarRatio`，本仓 Geometry 实现 0（`grep -rn 'CastCapsuleGeometry' entry/src/main/ets --include=*.ets` = 2 命中，均为 `CastCapsuleStyle.ets` 头注释自引） |
| `CastCapsuleStyleStore` 的 prefs / signature / resolved | 上游依赖 `appCtx`/`SharedPreferences`/`GSON`；`gen-golden` jvm 纯 Kotlin 路径只传 `-d <classes>`、运行期 classpath 只有 classes+kotlin-stdlib，external jar 进不来 → 这一层不进 golden，改由 B 面断言取证 |
| GSON 序列化实现本身 | golden 的 s2 读出的是**上游声明序**（反射读注解），不是 GSON 输出的对拍；GSON 真实输出只在下面旁证里量过，不进案卷 |
| 卡 B 底图（`saveImage`/`deleteImage`/`preload`/`CastCapsuleImageCache`） | 本轮不做（`cast_capsule_images` 与 content URI 落盘单独成卡） |

## Gson 语义旁证（不进 case 证据）

`fromJson` 的「缺字段/坏 JSON/空串」口径来自 GSON，而 GSON 进不了 gen-golden classpath（见上）。
为了让 B 面 g 组不是凭记忆写的，用真 `gson-2.14.0.jar`（`/usr/share/java/gradle/lib/`）做过一次**旁证**：

```bash
kotlinc out/gson-probe/Probe.kt -classpath /usr/share/java/gradle/lib/gson-2.14.0.jar -include-runtime -d out/gson-probe/probe.jar
java -cp "out/gson-probe/probe.jar:/usr/share/java/gradle/lib/gson-2.14.0.jar" ProbeKt
```

实测输出（探针源码是一次性文件，未入库；因此只作旁证，不算案卷证据）：
`partial: cornerRadius=42 bgColor=0 bgImage=` / `missing: cornerRadius=100 bgColor=0 bgImage=` /
`toJson: {"cornerRadius":100,"bgColor":0,"bgImage":""}` / `badJson: null` / `emptyJson: null`。
即：缺字段取 Kotlin 默认值（GSON 走 data class 的合成无参构造）、坏 JSON 抛异常、键序 = 声明序——与实现一致。

## 复现

```bash
cd /mnt/d/Project/legado-harmony/.dsh-ops/worktrees/m1int
node cases/cast-capsule-style/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/cast-capsule-style/closure-min --main refs/b2/cast-capsule-style/closure-min/Main.kt --manual-extractions cases/cast-capsule-style/manual-extractions.json --out out/case/cast-capsule-style/golden --json
node cases/cast-capsule-style/run.mjs --golden > out/case/cast-capsule-style/actual.json
apk2hap verify-fidelity --golden cases/cast-capsule-style/golden.json --actual out/case/cast-capsule-style/actual.json --json
node cases/cast-capsule-style/run.mjs --json               # 实测 baseline pass=true total=44 failed=0
node cases/cast-capsule-style/run.mjs --json --selftest    # 基线通过 + 4 个变异全红
node scripts/check-case-conventions.mjs --case cast-capsule-style
apk2hap case --case "$PWD/cases/cast-capsule-style" --refs "$PWD/refs" --json   # 实测 pass=true counts={pass:5,fail:0,skip:0}
```

## 变异验证（实测，只改 `out/` 副本）

| 变异 | 改动 | 结果 |
|---|---|---|
| `defaults` | 构造参数默认值 `cornerRadius: number = 100` → `50` | 红 8 项 |
| `keys` | `'capsuleStyle_' + type` → `'capsule_style_' + type` | 红 7 项 |
| `signature` | `signatureValue++` → `signatureValue += 0` | 红 3 项 |
| `nightfallback` | `backgroundColor` 夜间回退改成直接返回夜间值 | 红 1 项 |

`defaults` 变异打的是**构造参数默认值**而不是字段初始值：字段初始值会被构造参数覆盖，改它在这个类里是死改动。

## sha256（产物固定）

```text
e34fa57012b75f3875e5f04b8fe6a3be12c2b17f67a6a3e1c97b55cd06709d16  entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyle.ets
408c26fae9043c45786c2eaa740adc18a34e72534ad47f6342192fb9fc1d2d97  entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyleStore.ets
12e67ac196359e98461dc7d24aa71cfeaebd2023b8f60ebd2543b8bf3cc07e81  cases/cast-capsule-style/golden.json
b7cfdcdc0143041f1709c21532dc71dad9c856047c7601dd5e8a3fb2ed9e3a7c  cases/cast-capsule-style/harness/Main.kt
c85b371a0c203a12018805610e7fb932e4e43d7f61e75e5b8ec48ca31dca465c  cases/cast-capsule-style/manual-extractions.json
20caaa570b07fd8aae74e9b85f4bd4ebf45d1e08d2def9755a0c010c20f3da47  cases/cast-capsule-style/run.mjs
c74a90b4eec5f5868f193a906a2ad1788342970cf2644d0ef658eae40e6d762d  cases/cast-capsule-style/replay.ts
cb3c617caf6b8ce6b1fdf9fe45abc9b709b5fa150ed1b238a9bb43cd404eb36e  cases/cast-capsule-style/golden-replay.ts
```

（golden.json 是面 A 的冻结点；`gen-golden` 每次重跑都会重新产出同一份——stable=true、runs=2。）

## 与上游的差异（C 类平台替身，全部在文件头注释里）

1. `set()` 返回 Promise：上游 `putString(...).apply()` 同步提交、异步落盘；本端 `preferences.put/flush` 是异步 API。
2. 未 `install(context)` 时 `set()` 抛错（上游 `appCtx` 恒存在，走不到该状态）；读取侧不抛，按默认样式工作。
3. `resetCache()` 是本端新增（上游没有），测试/重装配用，同时清空 signature。
4. `reset(type)` 取 `new CastCapsuleStyle()` 而非共享 `Default` 实例：同值，但本端字段可变，避免快照对象被就地改坏。
5. 文件路径：上游在 `help/readaloud/cast/`，本端放 `feature/reader/core/cast/`（与同域 `CastSyntaxStore.ets` 同目录的既有先例）。

## 接线点

`entry/src/main/ets/di/AppModule.ets:60`（import）+ `:484-485`（`init()` 里 `CastCapsuleStyleStore.install(context)`，唯一一处注册）。
