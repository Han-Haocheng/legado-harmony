# string-utils（第一层，Kotlin 源）

上游主体：`app/src/main/java/io/legado/app/utils/StringUtils.kt`（388 行，`object StringUtils`）。
转写产物：`harmony/entry` 之外的本 case 内 `src/stringUtils.ts`（909 行，1:1）→ `out/.../ets/stringUtils.ets`。

## 范围

- 判层：第一层（功能侧，Q2「定义状态/动作/数据」）→ 严格 1:1：类名/函数名/参数名、分支顺序、正则字面量、Int 32 位溢出语义全部对齐。
- 侦察实测（`analyze-coupling --scoped`）：includeLoc 420、include 2 文件、coupled 4 文件、manualExtractions 5、unresolved 15 项全部是 JDK/Android 平台类。
- 闸门：3c 外部库族未命中（android.* 2 个、java.* 13 个均为平台 API，无 Gson/OkHttp 类语义库）；3d 自研耦合未命中（manualExtractions 5 < 8，清单内无 object/Room/Koin）。
- ROI v3：门 A 不过（autoLines = 0，全部人工语义转写）；门 B 过（body 388 ≥ 80、桩 3 文件 ≤ 2×2、evidence 成本低于 2.0×）。

## 期望数字

| 项 | 数字 |
|---|---|
| golden 场景 / 项 | 15 场景 / 77 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；重跑到临时 out 复验，sha256 与入库 golden 相同 |
| 判栈（`port --stages analyze`） | exit 0、`route=source-translate`、`confidence=high`、`requiresHuman=false` |
| verify-fidelity | fidelity 100%（77/77 项、15/15 场景），missingScenarios 0，totalItems 77（非 NO_ITEMS） |
| adapt-arkts | 残留 0 处（`--fail-on-residual` exit 0），扫描 1 文件 |
| case.ts | 5 stage 全 PASS，fail 0 / skip 0 |

## 判栈与环境

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd <repo>/harmony

"$APK2HAP_BIN" port --src <repo> --stages analyze --report ${refs}/b2/string-utils/out/port-report.json --json
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

- 实测 `stackGate`：`pass=true`、`exitCode=0`、`route=source-translate`、`confidence=high`、`inputSource=--src`；
  `blockers=[modules:rhino, baselineprofile]` —— 两条都与本切片无关（`StringUtils` 不依赖 Rhino JS 引擎，也不依赖基线 profile 模块），登记备查，不影响本切片。
- `analyze` 阶段全仓 `autoConvertiblePct=12.7`（2090 文件 / 403,626 行）：远低于自动转写的 30% 门线，与本切片门 A `autoLines=0` 的判断一致 —— 故本切片走人工语义转写 + golden 取证，不承诺自动转写。
- 环境预检：`doctor --project harmony` 在本机报 2 个 FAIL（未设 `OHOS_BASE_SDK_HOME` / `HVIGOR_HOME`），属 L5c 构建面；本切片不产 HAP、不跑 lint/reach，`case.ts` 的 `sdk` 为空即可通过，故未处置，登记为缺口。

## 复现

工作目录：`cd <repo>/harmony`（`cases` 与 `harmony/cases` 是同一真身的符号链接）。`${refs}` 换成任意可写 refs 根（本机实际用 `harmony/.tmp-work/refs`，因为 `/mnt/d` 对子代理只读）。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd <repo>/harmony

# 1 自举：闭包缺失时就地跑 extract-closure（参数与 case.json 的 note 同源），随后按
#   manual-extractions 的内联 content 派生写回 stubs/、把 Main.kt 拷进闭包、同步 src/store-only。
#   全新空 refs 目录实测：rc=0、closureSource=extracted、includeLoc=420、stubsWritten=3。
node cases/string-utils/prepare.mjs --refs ${refs}

# 1' 只想单独看闭包报告时（可选；prepare 内置的就是同一段调用，缩根到 app/，include 2 文件）
"$APK2HAP_BIN" extract-closure --root ../../../app --entry src/main/java/io/legado/app/utils/StringUtils.kt \
  --out ${refs}/b2/string-utils/closure-min --report ${refs}/b2/string-utils/closure.json --json

# 3 golden（必须串行：flock 与其它切片共用一把 kotlinc 锁）
"$APK2HAP_BIN" gen-golden --lang jvm --src ${refs}/b2/string-utils/closure-min \
  --main ${refs}/b2/string-utils/closure-min/Main.kt \
  --manual-extractions cases/string-utils/manual-extractions.json \
  --out out/case/string-utils/golden --json

# 4 重放 + 保真
node --experimental-strip-types cases/string-utils/src/replay.ts > out/case/string-utils/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/string-utils/golden.json \
  --actual out/case/string-utils/actual.json --json

# 5 适配（只吃 src/store-only，禁把 replay/harness 喂进去）
"$APK2HAP_BIN" adapt-arkts --src cases/string-utils/src/store-only --out out/case/string-utils/ets \
  --ets --report out/case/string-utils/adapt-report.json --fail-on-residual

# 6 切片门禁
node ../../harmony/scripts/gate-harmony-slice.mjs --case string-utils --refs ${refs} --json
```

## 转写面（重要）

本切片按 s-tier-slice-loop 步 11b 只转「被测主体」：`StringUtils.kt` 的 17 个公开函数。闭包其余部分**未转写**，也不宣称有 golden 覆盖：

| 闭包文件 | 角色 | 未转理由 |
|---|---|---|
| `utils/MapExtensions.kt`（32 行） | include | 抽取器同包符号误命中：`StringUtils` 用的是 `kotlin.collections.HashMap` 构造器，被解析成同包 `HashMap()` 扩展函数。实际不消费，未转。 |
| `utils/LogUtils.kt`（148 行） | coupled | 只消费 `Throwable.printOnDebug()` 一个符号，经 `manual-extractions` 内联替身提供；整个文件会拖进 android.util.Log 面，未转。 |
| `utils/FileExtensions.kt`（88 行） | coupled | 同包兄弟文件，闭包边界内无符号被消费，未转。 |
| `utils/RegexExtensions.kt`（116 行） | coupled | 同上（本切片的正则全部走 `java.util.regex`/Kotlin `Regex`，未用扩展），未转。 |
| `utils/UriExtensions.kt`（360 行） | coupled | 同上；含 `android.net.Uri`，转写会引入新的平台面，未转。 |

函数级缺口（有 golden 但与上游分支覆盖不等同）：

- `compress` / `unCompress`：**上游 bug 照抄**——`compress` 在 gzip `finish/close` 之前就取 `ByteArrayOutputStream`，因此 base64 只含 10 字节 gzip 头（实测 `b64len=16`、`b64=H4sIAAAAAAAA/w==`），`unCompress` 必抛 `EOFException`。golden 只覆盖「开关 + base64 长度/内容」，不覆盖真实压缩往返（原先就不成立）。
- `dateConvert` / `formatFriendlyDate`：只覆盖与当前时刻无关的分支（解析出的 12 小时制为 0 点 → 走 `yyyy-MM-dd`；远日期走 else）。「今天/昨天/N 天前」分支依赖 `now()`，不入 golden。
- `SimpleDateFormat`：只实现本切片调用点用到的 token（`yyyy/MM/dd/HH/mm/ss`）；其它 pattern 面未覆盖。
- `toFirstCapital` 的 `uppercase(Locale.getDefault())` 在 TS 侧为区域无关 `toUpperCase()`（测试字符集内无差异；tr_TR 的 i/İ 差异未覆盖）。
- `DecimalFormat("#.#")` 在 TS 侧按 HALF_EVEN 精确实现在扩位边界（.25/.75）与其它值两路处理；小数点分隔符取默认（zh_CN/C 下为 `.`）。

## 证据边界

- golden 由 **JVM + 最小 stub** 产出：`android.text.TextUtils`（重写）、`android.util.Base64`（底层转 JDK `java.util.Base64`）、`io.legado.app.utils.printOnDebug`（空实现，上游 LogUtils.kt 日志替身）。
- 因此 `fidelity 100%` 证明的是「TS 与本案 stub 语义一致」，**不等于**与原 Android 实现等价：Android 的 `Base64.decode` 对空白更宽松、`TextUtils.isEmpty` 的 `CharSequence` 面更宽，这两点未取证。
- 注解 `@SuppressLint` 用 `manual-extractions.replacements` 机械剥离（3 条 replacement、1 处 import），**未 stub 注解类**，故 `stubFiles=3` 不虚高。
- 改桩必须重建 `manual-extractions.json`（内联 `content` 才是 gen-golden 的真实输入），否则会出现「改了但错误不变」。
- `stubs/` 是**派生镜像，不是第二份真值**：单一来源为 `manual-extractions.json` 的 `stubs[].content`，`prepare.mjs` 每次都按内联 content 重写 `stubs/`；两者不一致时**以 manual-extractions 为准**。校验命令：

```bash
node -e 'const m=require("./cases/string-utils/manual-extractions.json"),fs=require("fs");for(const s of m.stubs){const a=fs.readFileSync("./cases/string-utils/"+s.path,"utf8");console.log(s.path, a===s.content?"SAME":"DIFF")}'
```

## sha256

```text
946b2945cbf6acdd6bc917dcb28d1782223c4062a5934823ff0468d8d79bdeee  golden.json
946b2945cbf6acdd6bc917dcb28d1782223c4062a5934823ff0468d8d79bdeee  actual.json
```

（两者字节相同：replay 直接产出的 JSON 与 JVM harness 输出同形；口径差异见 `harmony/docs/facts/gate-matrix.md`。）

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | 5 个 stage：prepare / golden / replay / fidelity / adapt |
| `prepare.mjs` | 把 `harness/Main.kt` 拷进闭包、清 `stubs/`、同步 `src/store-only/` |
| `harness/Main.kt` | JVM 侧 15 场景 77 项，输出 `[{scenario,pages:[{text}]}]` |
| `manual-extractions.json` | 3 个内联 stub（android 2 + printOnDebug）+ 3 条 SuppressLint replacement |
| `stubs/` | 上述 stub 的磁盘副本（与内联 `content` 同源，仅为可读） |
| `src/stringUtils.ts` | 1:1 转写主体（909 行） |
| `src/replay.ts` | 重放；含 GZIP 平台能力替身（JDK 10 字节头 + 无 trailer 即 `EOFException`） |
| `src/store-only/stringUtils.ts` | prepare 同步的 adapt 输入（禁喂 replay/harness） |
| `golden.json` / `actual.json` | 行为基线 / 重放产物 |

## 缺口

- 无真机重放：只有 Node 侧重放（PIPELINE 硬性规则 8：证明 ETS 语义等价，不是 ArkTS 运行时等价）。
- `compress`/`unCompress` 在 ArkTS 侧需要真实 GZIP 能力（`@ohos.zlib`），本 case 只交付能力接口，未接产品实现。
- 时间相关分支（今天/昨天/N 天前）无 golden，靠代码结构与上游对齐。
