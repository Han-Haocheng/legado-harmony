# case: epub-relator（modules/book 第三切片）

> **证据边界（先读这条）**：本案 `stubFiles = 0`、`unresolved = 0`——golden 由**库内上游真实** `Relator.java`
> 经 `javac` 直接编译执行，闭包完全自闭合，没有任何 stub 参与。
> 但 golden 仍然只是「**Java 源在 JDK 27 上的等价物**」，**不等于与原 Android 实现等价**：
> enum 的序列化形态（`writeObject`/`readResolve`）、`Cloneable` 语义、ART 与 OpenJDK 的 `String.equalsIgnoreCase`
> 在非 ASCII 字符上的差异都不在本证据面内；本案也没有第二个 JDK 版本交叉验证。
> 对外引用这句话必须一起带上。

## 转写面（重要）

上游是 **`public enum Relator`**（不是常量类）：220 个常量 + 两个 `String` 字段 + 4 个显式方法。
本案把「常量表逐项一致」当成主证据，逐项转写的是：

| 上游声明 | 是否转写 | golden 覆盖 |
|---|---|---|
| 220 个 enum 常量（`ACTOR("act", "Actor")` … `WRITER_OF_ACCOMPANYING_MATERIAL("wam", …)`） | 是（`RELATORS` 数组，顺序 = 声明顺序） | s1 + s2（每条 4 项：`name()`/`getCode()`/`getName()`/`ordinal()`，共 880 项） |
| `getCode()` / `getName()` | 是 | s1/s2/s6 |
| `ordinal()`（隐式） | 是（构造时按声明下标固化） | s1/s2/s6 |
| `name()`（隐式） | 是 | s1/s2/s6 |
| `toString()`（隐式 = `name()`） | 是 | s6 |
| `static byCode(String)` | 是 | s5（15 项：大小写/空白/未知/空串/null） |
| `values()`（隐式） | 是（= `RELATORS`） | s3/s7 |
| `valueOf(String)`（隐式） | **否** | **无** |
| `equals` / `hashCode` / `clone` / `readResolve` / `serialVersionUID` | 否 | 无（`Enum`/`Object` 隐式语义，identity-based，不可确定性） |

未纳入 golden 覆盖、必须登记为**证据缺口**的部分：

| 缺口 | 原因 | 影响面 |
|---|---|---|
| `valueOf(String)` | 隐式 enum API；失败时抛 `IllegalArgumentException("No enum constant me.ag2s.epublib.domain.Relator.X")`，message 内含 FQN。本 TS 版**未实现**，不要假定它存在 | 任何按名字反查的调用方都需改用 `byCode` 或显式 switch |
| `equals`/`hashCode` | `Enum` 的 identity 语义（`==` 才相等，`hashCode` 是 identity hash，逐次运行不同） | 纳入会让 `gen-golden` 的 `runs=2` 不稳定；TS 侧只保证「同一实例引用相等」（s6 用 `===` 取证） |
| 序列化 | `Serializable` 的 enum 特化形态（按 name 写盘、按 name 复原） | 不在本案证据面 |
| 调用方 | `EpubReader`/`EpubToc`/其余 `me.ag2s` 使用点都不在闭包内 | 不声明它们有 golden |
| 非 ASCII 的 `equalsIgnoreCase` | 上游用 `String.equalsIgnoreCase`（逐码元比较 + 大小写回退）；TS 用同构实现，但 Unicode 大小写映射表在 JS 与 Java 间可能有差异 | 220 个 code 全是 3 位小写 ASCII，s5 只覆盖 ASCII + null/空串 |

因此本案**不适用步 11b 的「闭包子集转写」**（唯一未转的 `valueOf` 已在上表逐条登记，且不宣称它有 golden 覆盖）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `modules/book/src/main/java/me/ag2s/epublib/domain/Relator.java`（`includeLoc=1143`，包 `me.ag2s.epublib.domain`，GPL-3.0；MARC Code List for Relators 全表） |
| 闭包 | `closureMode=minimal`：1 文件 / `includeLoc=1143` / `coupledLoc=0` / `scannedFiles=2974` / `unresolved=0`（**完全自闭合**）/ `manualExtractions=0` / `stubs=0` |
| 边界 stub | **0** |
| harness | `harness/Main.java`（216 行，纯 Java；`gen-golden --lang jvm` 走 javac 通道） |
| 场景 | 7 个 / **921 项**（常量表 440 + 440、形状 5、唯一性 5、byCode 15、Enum 隐式 API 12、顺序摘要 4） |
| 转写产物 | `src/relator.ts`（530 行，220 条表项 + 220 个具名常量 + 6 个方法/函数）+ `src/replay.ts`（151 行） |
| 期望数字 | fidelity **100%（921/921 项、7/7 场景、0 MISSING）**；adapt 残留 **0**；diff **typeOnly/importPath/needsReview 全 0**；`case.ts` **pass=true counts={pass:5,warn:0,fail:0,skip:0}**；golden `runs=2` / `stable=true` |

常量表实测事实（都来自 golden，可复算）：

| 事实 | 值 |
|---|---|
| 常量数 | `values.length = 220` |
| code 形态 | 全部 3 位小写 ASCII（`codes_all_length3=true`、`codes_all_lower_ascii=true`） |
| 唯一性 | code（区分大小写）220 / code（忽略大小写）220 / name 220 / enum name 220，**无重复** |
| code 串长度 | `codes_joined_length = 660`（= 220×3），首尾片段见 s7 |
| 含连字符的展示名 | 18 个（如 `Wood-engraver`、`Type designer` 之外带 `-` 的项） |
| 首/末项 | `ACTOR("act","Actor",ordinal 0)` / `WRITER_OF_ACCOMPANYING_MATERIAL("wam","Writer of accompanying material",ordinal 219)` |

## 判据交互（ROI v3 与两道闸）

| 闸 | 实测 | 结论 |
|---|---|---|
| 门 A（自动转写）`coverage ≥ 0.30 ∧ autoLines ≥ 40` | `autoLines = 0`（闭包内无 Android 等价映射行，也无任何外部符号） | **不过** → 不做自动转写承诺；本案是机械语义转写 + `javac` golden |
| 门 B（证据投资）`body ≥ 80 ∧ evidenceCost/body ≤ 2.0 ∧ stubFiles ≤ 2×includeFiles` | body 1143、evidenceCost = 216 + 0 − 0 = 216 → **0.19×**、stubFiles 0 ≤ 2×1 | **通过** |
| 3c 外部库可行性 | `unresolved=0`，没有任何外部符号 | **未命中** |
| 3d 自研耦合 | `manualExtractions=0`、`coupledLoc=0`、无 `object`/Room/Koin | **未命中** |

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd /mnt/d/Project/legado-with-MD3/harmony                    # 单步命令的相对路径以 harmony 为根

# 全量（prepare → golden → replay → fidelity → adapt）
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/epub-relator" \
  --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --timeout 240000 --json
# 期望：pass=true counts={pass:5,warn:0,fail:0,skip:0}

# 单步
node cases/epub-relator/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
flock /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/.kotlinc.lock -c \
  "$APK2HAP_BIN gen-golden --lang jvm \
     --src <refs>/epub-relator/closure --main <refs>/epub-relator/closure/Main.java \
     --out out/case/epub-relator/golden --json"
node --experimental-strip-types cases/epub-relator/src/replay.ts > out/case/epub-relator/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/epub-relator/golden.json \
  --actual out/case/epub-relator/actual.json --json
"$APK2HAP_BIN" adapt-arkts --src cases/epub-relator/src/store-only \
  --out out/case/epub-relator/ets --ets --report out/case/epub-relator/logs/adapt-report.json --fail-on-residual
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

> `--refs` 指向**已存在**的目录；指向不存在的目录时 `case.ts` 会把 prepare/golden 判成 `SKIP`。
> 复算一致性：`prepare.mjs` 重现同一份 1 文件闭包，重跑 `gen-golden` 产出的 `golden.json` sha256 与入库值逐字节一致。

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，7 场景 / 921 项） | 1 | `219e4d6408f5cd6ff80eed6ccf66d0c18e0c066c2fb618f902066a72d383bedc` |
| `actual.json`（单行 JSON） | 1 | `17d5a6a4dd6076c7b852ffba249b15bb50bd86726a93e35cbc9d1c11c5e6a7be` |
| `harness/Main.java` | 216 | `2d57f71feda6bb45924444b9d0aa8a0d31ad9a8419790ad9a370ca0aeab9b952` |
| `src/relator.ts` | 530 | `3cf49c7bc6f9237bb39b718a502e809546eeb7cebe7901674816f47e612aeb5a` |
| `src/replay.ts` | 151 | `59434f355d2d5a912d419c45fb1abf0db279d336fcbd0bb6aa51aae76140e913` |
| `prepare.mjs` | 48 | `c4a6a7314199d64a47c0fe54b159cba385c4a1daf1926f7b97c2602ed27a111b` |
| `case.json` | 117 | `770ebd7521aaa8711ef997b0e4eccffaadfcc1a51831425ff4623977c06fab7a` |

## 偏差登记（对应 arkts-three-layer-spec §5）

| 项 | 上游 | 本案 | 理由 |
|---|---|---|---|
| 类型形态 | `enum`（Java 语言级保证 name/ordinal/values） | `class` + `RELATORS` 数组 + 显式 `name()`/`ordinal()` | ArkTS 的 `enum` 不支持「带字段的常量」；用 class + 声明顺序数组等价表达 |
| `ordinal` 来源 | 语言隐式 | 生成时按声明下标固化 | 逐项被 s1/s2/s6 的 `ordinal()` 断言钉住，下标错一位即 red |
| `valueOf` | 隐式存在 | 不实现 | 已在「转写面」登记为缺口 |
| `byCode(null)` | 遍历后返回 `null`（`"act".equalsIgnoreCase(null)` 为 false，不抛 NPE） | 同语义 | s5 有 `byCode(null)=<null>` 专项行 |
| `equalsIgnoreCase` | `String.equalsIgnoreCase` | `javaEqualsIgnoreCase`（等长 + 逐码元相等/大写相等/小写相等） | 220 个 code 全为 ASCII，语义等价；非 ASCII 已登记为缺口 |

## 踩过的坑（都已固化进 prepare / harness / README）

1. **派单说「纯常量/查表，无逻辑」，实际是 `public enum`**：220 个常量 + `(code,name)` 两字段 +
   `getCode/getName` + `static byCode`（`equalsIgnoreCase` 遍历）。判层仍是第三层（纯数据/查表），
   但 TS 侧必须用 class + 声明顺序数组表达，不能写成裸 `enum`。
2. **两条声明跨行 → 第一版表抽漏 2 条，ordinal 静默错位**：
   `AUTHOR_IN_QUOTATIONS_OR_TEXT_EXTRACTS("aqt",` 与 `AUTHOR_OF_AFTERWORD_COLOPHON_ETC("aft",`
   在源码里换行写成两行，首版单行正则只抽到 **218/220** 条，于是从该处起 `ordinal` 全部偏移。
   改成跨行正则（`\(\s*"…"\s*,\s*"…"\s*\)`）后 220 条，golden 一次 100%。
   **这正是 golden 的价值**：抽漏不会报错，只会让 ordinal 与顺序摘要错位。
3. **`name()` ≠ `getName()`**：`ACTOR.name()` 是 `"ACTOR"`、`ACTOR.getName()` 是 `"Actor"`，
   `toString()` 返回 `name()`。s6 把三者同时钉住，避免把展示名当常量名用。
4. **`byCode` 不是 NPE 面**：`byCode(null)` 在 Java 里**不抛**异常——`"act".equalsIgnoreCase(null)`
   返回 false，遍历完返回 `null`。s5 用 `byCode(null)=<null>` 把这条钉死（与「null 入参报错」的直觉相反）。
5. **`byCode` 是「首个命中」**：若将来出现忽略大小写重复的 code，结果取决于声明顺序。
   s4 目前实测 `distinct_codes_lowercase=220`（无重复），这条是**当前无歧义**的证据，不是语言级保证。
6. **`ops_copy` 在 /mnt/d 上不可用**：本机 `/mnt/d`（drvfs）上 `ops_copy` 报 `METADATA_UNSUPPORTED`，落证改用 `cp`。
7. **`src/store-only/` 是 `prepare.mjs` 生成的副本**：每次运行把 `src/relator.ts` 复制进去供
   `adapt-arkts` 消费（混入 `replay.ts` 会出 `inline-object-type` 假红）。兄弟 case `epub-string-util` 已把同一形态的
   `src/store-only/` 入库，故本案也随 case 一起提交；删掉后重跑 `prepare.mjs` 可再生，内容与 `src/relator.ts` 一致。
8. **行数口径差 1 行**：`extract-closure` 的 `includeLoc` 是 1143，而 `prepare.mjs` 用
   `readFileSync(...).split("\n").length` 得 1144（文件末尾换行算一段）。本案 README 采用工具的 1143，
   差值来源已写明，不是闭包不一致。
