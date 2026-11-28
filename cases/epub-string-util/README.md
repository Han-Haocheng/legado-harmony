# case: epub-string-util（新赛道 modules/book 首切片）

> **证据边界（先读这条）**：本案 `stubFiles = 0`——golden 由**库内上游真实** `StringUtil.java` 经 `javac` 直接编译执行，
> 没有任何内存 stub 参与。但即使如此，golden 仍然只是「**Java 源在 JDK 27 上的等价物**」，
> **不等于与原 Android 实现等价**：ART 的 `Character.isWhitespace`、默认 locale 下的 `toLowerCase`、
> 平台默认字符集都不在本证据面内；本案也没有第二个 JVM 版本交叉验证。
> 对外引用这句话必须一起带上。

## 转写面（重要）

本案闭包只有 **1 个文件 / 305 行**，且**全部 16 个公开声明都转了**（`collapsePathDots`、`isNotBlank`、`isBlank`、
`isEmpty`、`endsWithIgnoreCase`、`startsWithIgnoreCase`、`defaultIfNull`×2、`equals`、`toString`、
`hashCode`、`substringBefore`、`substringBeforeLast`、`substringAfterLast`、`substringAfter`、`formatHtml`），
因此本案**不适用步 11b 的闭包子集转写**——没有「闭包里存在但没转」的文件。

未纳入 golden 覆盖、必须登记为**证据缺口**的部分：

| 缺口 | 原因 | 影响面 |
|---|---|---|
| 调用方（`EpubReader`/`EpubToc`/epublib 其余 util） | 不在闭包内，本案入口只有 StringUtil | 不声明它们有 golden |
| `Character.isWhitespace` 的全码点语义 | TS 侧用 `[\p{Zs}\p{Zl}\p{Zp}]` 减去 `U+00A0/2007/202F` 近似；补充平面字符按 UTF-16 码元处理（与 Java `charAt` 一致），但未穷举码点 | 非 ASCII 空白只在 6 个字面量上取过证 |
| `toLowerCase()` 的 locale 依赖 | Java 用默认 locale，TS 用 Unicode 默认映射；土耳其语等 locale 下 `I/ı` 会分叉 | 本案 golden 在默认 locale 下产出 |
| `String.split` 的正则语义 | 只用到 `"/"` 与 `"\\r?\\n"` 两处，已按 Java limit=0 语义复刻（去尾部空串） | 其它正则未验证 |
| `collapsePathDots` 的非法路径 | 上游注释写明「Does not handle invalid paths like "../"」；`"../.."` 在 Java 抛 `IndexOutOfBoundsException`，TS 显式抛 `Error`，**未纳入 golden** | 非法输入不在证据面 |
| 零参 varargs 调用 | `StringUtil.toString()` / `StringUtil.hashCode()` 在 Java 里**编译不过**（重载决议命中 `Object` 的同名实例方法），harness 只能传空数组取证 | 属于上游 API 的真实形态，已在 s8/s9 用 `emptyArray` 行取证 |

## 范围

| 项 | 值 |
|---|---|
| 上游 | `modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java`（305 行，`me.ag2s.epublib.util`，纯 `java.*`） |
| 闭包 | `closureMode=minimal`：1 文件 / `includeLoc=305` / `coupledLoc=0` / `scannedFiles=2965` / `unresolved=3`（全是 `kind=external` 的 `java.util.ArrayList/Arrays/List`） |
| 边界 stub | **0**（无第三方库、无 Android 依赖、无自研耦合） |
| harness | `harness/Main.java`（220 行，纯 Java；`gen-golden --lang jvm` 走 javac 通道） |
| 场景 | 12 个 / 132 项（路径归一 21、空白判定 20、空判定 5、大小写后缀 13、前缀 12、默认值 5、equals 5、toString 5、hashCode 6、substringBefore(Last) 13、substringAfter(Last) 14、formatHtml 13） |
| 转写产物 | `src/epubStringUtil.ts`（266 行）+ `src/replay.ts`（155 行） |
| 期望数字 | fidelity **100%（132/132 项、12/12 场景、0 MISSING）**；adapt 残留 **0**；diff **typeOnly/importPath/needsReview 全 0**；`case.ts` **pass=true counts={pass:5,warn:0,fail:0,skip:0}** |

## 判据交互（ROI v3 与两道闸）

| 闸 | 实测 | 结论 |
|---|---|---|
| 门 A（自动转写）`coverage ≥ 0.30 ∧ autoLines ≥ 40` | `autoLines = 0`（无自动通道） | **不过** → 不做自动转写承诺；本案是人工语义转写 + `javac` golden |
| 门 B（证据投资）`body ≥ 80 ∧ evidenceCost/body ≤ 2.0 ∧ stubFiles ≤ 2×includeFiles` | body 305、evidenceCost/body ≈ 0.74×、stubFiles 0 ≤ 2×1 | **通过** |
| 3c 外部库可行性 | 外部符号 3 个，全部是 JDK `java.util`，非三方语义库 | **未命中** |
| 3d 自研耦合 | `manualExtractions=0`、`coupledLoc=0`、无 `object`/Room/Koin | **未命中** |

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd /mnt/d/Project/legado-with-MD3/harmony                    # 单步命令的相对路径以 harmony 为根

# 全量（prepare → golden → replay → fidelity → adapt）
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/epub-string-util" \
  --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --timeout 180000 --json
# 期望：pass=true counts={pass:5,warn:0,fail:0,skip:0}

# 单步
node cases/epub-string-util/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm \
  --src <refs>/epub-string-util/closure --main <refs>/epub-string-util/closure/Main.java \
  --out out/case/epub-string-util/golden --json
node --experimental-strip-types cases/epub-string-util/src/replay.ts > out/case/epub-string-util/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/epub-string-util/golden.json \
  --actual out/case/epub-string-util/actual.json --json
"$APK2HAP_BIN" adapt-arkts --src cases/epub-string-util/src/store-only \
  --out out/case/epub-string-util/ets --ets --report out/case/epub-string-util/logs/adapt-report.json --fail-on-residual
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

> `--refs` 指向**已存在**的目录；指向不存在的目录时 `case.ts` 会把 prepare/golden 判成 `SKIP`
> （原因文案：`外部证据缺失：--refs / $ARKTS_PORT_CASE_REFS`），并因缺少 `cases/epub-string-util/golden.json` 让 fidelity 失败。
> 复算一致性：`prepare.mjs` 重现同一份 1 文件闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致。

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，12 场景 / 132 项） | 1 | `77a853cae149074369ab17dd7f6828a2ddcb3eac8f8842ba013258568ec14809` |
| `actual.json`（单行 JSON） | 1 | `f8d9184778b0955265e086f6e3303a40761f8c2664d339c4fa1fc75aada16278` |
| `harness/Main.java` | 220 | `ea919cbb3030715067e188770a185fcb084da14da03c1a20afe44a36bb0861c8` |
| `src/epubStringUtil.ts` | 266 | `e2e7b8c3bff1b946dda47930fa2983e5f7b2e6f3fa92dce2c0be3f2a7275542b` |
| `src/replay.ts` | 155 | `d84c871ca1567866089760812a94bcc4ac5ac166745a013733fa05072b6b3c73` |
| `prepare.mjs` | 48 | `5e413a89d005c7986ee377ce1e7fe14cd7121c5df3377068f5bda639f7f125c9` |
| `case.json` | 117 | `6ac85e6c07185f8f99f7d33a0b44ca8477232aa93634f22c889bf5c96833aab1` |

## 踩过的坑（都已固化进 prepare / harness）

1. **`gen-golden` 支持纯 Java 闭包**：`--lang jvm` 会先数 `.java`，纯 Java 走 `javac`（`compilePasses=["javac"]`、`javaFiles=2`、`kotlinFiles=0`），
   `--main` 可以是 `Main.java`。本案即此通道，无需 Kotlin 包装。
2. **零参 varargs 在 Java 里编译不过**：`StringUtil.toString()` 命中 `Object.toString()`（实例方法）而报
   「无法从静态上下文中引用非静态 方法」，必须写 `StringUtil.toString(new Object[0])`。这不是转写可以「修好」的，是本切片的上游事实。
3. **JS 的 `\s` ≠ Java 的 `\s`**：`formatHtml` 的两处正则按 PIPELINE 硬性规则 6 显式展开成 `[ \t\n\u000B\f\r]`
   （Java `\s` 只含 ASCII 空白，JS 含 Unicode 空白），展开后 132 项全等。
4. **`adapt-arkts` 只喂 `src/store-only/`**：把 `replay.ts` 一起喂给 `adapt-arkts --fail-on-residual` 会出假红，
   `prepare.mjs` 负责把转写主体复制到 `src/store-only/`。
5. **`src/store-only/` 由 prepare 生成但按仓库惯例入库**：`adapt-arkts` 只接受「只含转写主体」的目录，
   混入 `replay.ts` 会出假红，故 `prepare.mjs` 把 `src/epubStringUtil.ts` 复制到 `src/store-only/`。
   既有 28 条 case 全部把 `src/store-only/*.ts` 入库（`git ls-files` 实测 count=28），本案同样入库，
   两份文件 sha256 相同（`e2e7b8c3…`）。
6. **入库路径与任务书不一致**：派单写的入口是 `io/legado/app/lib/epublib/util/StringUtil.java`，
   库内实际是 `:modules:book` 的 `me/ag2s/epublib/util/StringUtil.java`（包名 `me.ag2s.epublib.util`）；
   `io/legado/...` 路径在仓库里不存在。闭包与 case 均按实际路径取证。
