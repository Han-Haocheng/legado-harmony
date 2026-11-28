# case: epub-bom（modules/book 第二切片）

> **证据边界（先读这条）**：本案 `stubFiles = 0`——golden 由**库内上游真实** `ByteOrderMark.java` 经 `javac` 直接编译执行，
> 没有任何内存 stub 参与。但即使如此，golden 仍然只是「**Java 源在 JDK 27 上的等价物**」，
> **不等于与原 Android 实现等价**：`Serializable` 的序列化形态、ART 与 OpenJDK 的 `StringBuilder`/`Integer.toHexString`
> 行为差异都不在本证据面内；本案也没有第二个 JDK 版本交叉验证。
> 对外引用这句话必须一起带上。

## 转写面（重要）

本案闭包只有 **1 个文件 / 203 行**。逐项转写的是：

| 上游声明 | 是否转写 | golden 覆盖 |
|---|---|---|
| `UTF_8` / `UTF_16BE` / `UTF_16LE` / `UTF_32BE` / `UTF_32LE`（5 个常量） | 是 | s1/s4/s5/s9/s10 |
| `UTF_BOM`（`char` 常量 `\uFEFF`） | 是 | s2 |
| `ByteOrderMark(String, int...)` 的两条校验分支（空名 / 空 bytes） | 是 | s3 |
| `getCharsetName()` / `length()` / `get(int)` / `getBytes()` | 是 | s1/s6/s7/s8/s10 |
| `equals(Object)` | 是 | s4/s9/s10 |
| `toString()` | 是 | s5/s10 |
| `hashCode()` | **否** | **无**（见下） |
| `serialVersionUID` / `Serializable` 语义 | 否 | 无（不在本案证据面） |

**未纳入 golden 覆盖、必须登记为证据缺口的项**：

| 缺口 | 原因 | 影响面 |
|---|---|---|
| `hashCode()` | 实现是 `getClass().hashCode() + Σbytes`，其中 `getClass().hashCode()` 是 JVM identity hash，**逐次运行不同**，纳入会让 `gen-golden` 的 `runs=2` 不稳定（exit 3）。 | 没有任何 golden 断言它能与 Java 对齐；本 TS 版**未实现** `hashCode`，不要假定它存在 |
| `equals` 的 `obj == this` 快速路径 | 上游没有该快速路径（直接走 `instanceof`），故无需覆盖 | — |
| 子类形态 | 上游用 `getClass().getSimpleName()`；本仓闭包内无子类，TS 版固定写 `"ByteOrderMark"` | 若将来新增子类，`toString` 需要重新取证 |

因此本案**不适用步 11b 的「闭包子集转写」**（唯一未转的 `hashCode` 已在上表逐条登记，且不宣称它有 golden 覆盖）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `modules/book/src/main/java/me/ag2s/epublib/util/commons/io/ByteOrderMark.java`（203 行，包 `me.ag2s.epublib.util.commons.io`，文件头为 Apache-2.0） |
| 闭包 | `closureMode=minimal`：1 文件 / `includeLoc=203` / `coupledLoc=0` / `scannedFiles=2972` / `unresolved=2`（全是 `kind=external`：`java.io.Serializable`、`java.util.Locale`）/ `manualExtractions=0` / `stubs=0` |
| 边界 stub | **0**（无第三方库、无 Android 依赖、无自研耦合） |
| harness | `harness/Main.java`（276 行，纯 Java；`gen-golden --lang jvm` 走 javac 通道：`compilePasses=["javac"]`、`javaFiles=2`、`kotlinFiles=0`） |
| 场景 | 10 个 / **115 项**（常量表 30、UTF_BOM 2、构造校验 6、equals 矩阵 15、toString 9、拷贝语义 5、掩码与符号 9、get 越界 4、前缀碰撞 20、getBytes 往返 15） |
| 转写产物 | `src/byteOrderMark.ts`（148 行）+ `src/replay.ts`（191 行） |
| 期望数字 | fidelity **100%（115/115 项、10/10 场景、0 MISSING）**；adapt 残留 **0**；diff **typeOnly/importPath/needsReview 全 0**；`case.ts` **pass=true counts={pass:5,warn:0,fail:0,skip:0}**；golden `runs=2` / `stable=true` |

## 判据交互（ROI v3 与两道闸）

口径见 `harmony/docs/facts/roi-calibration.md`（`coverage = autoLines/(autoLines+agentLines)`、
`evidenceCost = harnessLines + stubLines − 0.7×sharedStubLines`）。

| 闸 | 实测 | 结论 |
|---|---|---|
| 门 A（自动转写）`coverage ≥ 0.30 ∧ autoLines ≥ 40` | `autoLines = 0`（闭包里没有 Android 等价映射行，只有 `java.*`） | **不过** → 不做自动转写承诺；本案是人工语义转写 + `javac` golden |
| 门 B（证据投资）`body ≥ 80 ∧ evidenceCost/body ≤ 2.0 ∧ stubFiles ≤ 2×includeFiles` | body 203、evidenceCost = 276 + 0 − 0 = 276 → **1.36×**、stubFiles 0 ≤ 2×1 | **通过** |
| 3c 外部库可行性 | 外部符号 2 个，全是 JDK（`java.io.Serializable`、`java.util.Locale`），非三方语义库 | **未命中** |
| 3d 自研耦合 | `manualExtractions=0`、`coupledLoc=0`、无 `object`/Room/Koin | **未命中** |

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd /mnt/d/Project/legado-with-MD3/harmony                    # 单步命令的相对路径以 harmony 为根

# 全量（prepare → golden → replay → fidelity → adapt）
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/epub-bom" \
  --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --timeout 240000 --json
# 期望：pass=true counts={pass:5,warn:0,fail:0,skip:0}

# 单步
node cases/epub-bom/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
flock /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/.kotlinc.lock -c \
  "$APK2HAP_BIN gen-golden --lang jvm \
     --src <refs>/epub-bom/closure --main <refs>/epub-bom/closure/Main.java \
     --out out/case/epub-bom/golden --json"
node --experimental-strip-types cases/epub-bom/src/replay.ts > out/case/epub-bom/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/epub-bom/golden.json \
  --actual cases/epub-bom/actual.json --json
"$APK2HAP_BIN" adapt-arkts --src cases/epub-bom/src/store-only \
  --out out/case/epub-bom/ets --ets --report out/case/epub-bom/logs/adapt-report.json --fail-on-residual
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

> `--refs` 指向**已存在**的目录；指向不存在的目录时 `case.ts` 会把 prepare/golden 判成 `SKIP`
> （原因文案：`外部证据缺失：--refs / $ARKTS_PORT_CASE_REFS`）。
> 复算一致性：`prepare.mjs` 重现同一份 1 文件闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致。

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，10 场景 / 115 项） | 1 | `662967cbe1e489154973702aaffc91ad565dd245434f3844eb920cc1ac8de025` |
| `actual.json`（单行 JSON） | 1 | `f167c3bca9b4ab30a0fd119a0c3bb1c24240682e4b7d725b022bf487c018b8a3` |
| `harness/Main.java` | 276 | `6b8b94d697d635a8f15f107b08fde3b2a6782d1e1198e65dba0483428fdf15b7` |
| `src/byteOrderMark.ts` | 148 | `2e50d3632e42a0fa6900fda9cbcb3769799c2e8a189f2b31aff874fe0bd82b5e` |
| `src/replay.ts` | 191 | `7d936498ad540e882d0bc09d807311e7f16e82aee25828dc7cad7154bb50c421` |
| `prepare.mjs` | 49 | `222f2994e11838d9942781aaecbfdfd71d51d5188181eea504e5ad7d538ec647` |
| `case.json` | 117 | `63aff6055059065386ef88b1621748c195a85e91937181ba89a3db87c4376bd5` |

## 偏差登记（对应 arkts-three-layer-spec §5）

| 项 | 上游 | 本案 | 理由 |
|---|---|---|---|
| `toString` 的类名 | `getClass().getSimpleName()` | 常量 `"ByteOrderMark"` | 闭包内无子类；若新增子类须重新取证（已在上表登记） |
| `equals` 的形参类型 | `Object` | `ByteOrderMark \| string \| number \| null` | TS 无「任意对象」的窄类型；用联合类型表达「可能是任何东西」，`instanceof` 分支与上游一致 |
| `get(pos)` 的越界异常 | 数组下标访问 → JVM 抛 `ArrayIndexOutOfBoundsException` | 显式边界判断后抛同名异常 | 类型名一致；**message 不纳入 golden**（JDK 版本间格式不同） |

## 踩过的坑（都已固化进 prepare / harness / README）

1. **派单描述与实际代码不符**：派单写「4 种 UTF BOM 常量表 + `matches()`」，而实际文件是
   **5 个常量**（UTF-8 / UTF-16BE / UTF-16LE / UTF-32BE / UTF-32LE）且**没有 `matches()`**——
   「命中 / 不命中」只能由 `equals()` 表达。本案按实际源码取证，未按派单文字编造 API。
2. **掩码归属写错一次就掉到 99.13%**：第一版把 `0xFF` 掩码写进 `hexUpper` 工具函数，导致 `UTF_BOM.hex`
   输出 `0xFF` 而不是 `0xFEFF`，fidelity 变成 114/115（**99.13%**）。把掩码收回调用方
   （`toString` 里写 `0xff & bytes[i]`，`s2` 直接传 `0xFEFF`）后回到 100%。这说明 golden 确实卡住了「差一位」的错误。
3. **`hashCode()` 不可能进 golden**：`getClass().hashCode()` 是 identity hash，两次运行不同，
   纳入会让 `stable=false`。故 `hashCode` 不转写、也不宣称有覆盖（见「转写面」）。
4. **`getBytes()` 的往返是有损的**：`getBytes` 返回 `byte[]`（有符号），把它的值回灌构造器后
   `equals` 与原常量**不再成立**（`-17 ≠ 239`），但 `toString` 仍然相同（都掩 `0xFF`）。s10 把这个坑钉死：
   BOM 常量只应经常量引用传播，不要经 `byte[]` 往返。
5. **前缀碰撞只能靠长度区分**：`UTF_16LE(FF FE)` 是 `UTF_32LE(FF FE 00 00)` 的字节前缀（s9 为 `true`），
   而 `UTF_16BE(FE FF)` 不是 `UTF_32BE(00 00 FE FF)` 的前缀。按前缀探测 LE 家族会误判，`equals` 靠长度兜住。
6. **`ops_copy` 在 /mnt/d 上不可用**：本机 `/mnt/d`（drvfs）上 `ops_copy` 报
   `METADATA_UNSUPPORTED`（元数据无法完整恢复），落证改用 `cp`。
7. **`src/store-only/` 是 `prepare.mjs` 生成的副本**：每次运行把 `src/byteOrderMark.ts` 复制进去供
   `adapt-arkts` 消费（混入 `replay.ts` 会出 `inline-object-type` 假红）。兄弟 case `epub-string-util` 已把同一形态的
   `src/store-only/` 入库，故本案也随 case 一起提交；删掉后重跑 `prepare.mjs` 可再生，内容与 `src/byteOrderMark.ts` 一致。
