# 翻译流水线（强制）

本文件定义鸿蒙端所有"从上游 Kotlin 翻译"任务的**强制流程**（视图侧与渲染核心都不是翻译任务，见「视图侧与渲染核心不走本流水线」）。
任何任务书都必须引用本文件；验收时逐条核对，缺一项不通过。

工具位置：**全局 CLI** `apk2hap`（apk2hap-cli@0.2.1 / build `a6161aa012bb`；入口 `~/.local/bin/apk2hap` 或在 `PATH` 上）。
仓内不再有工具副本，也没有 `tools/arkts-port` 兼容链接。

```bash
apk2hap --version   # 全局 CLI；以下命令里的 `analyze-coupling.ts` 等一律写成 `apk2hap <子命令>`
```

## 九阶段

| # | 阶段 | 命令 | 通过标准 |
|---|---|---|---|
| 1 | 耦合分析 | `apk2hap analyze-coupling --root <dir> --json` | 得到可转写比例与 verdict |
| 2 | 闭包抽取 | `apk2hap extract-closure --root . --entry <kt> --out <dir> --force` | 产出闭包与 boundary 清单 |
| 3 | 边界分诊 | `apk2hap triage-boundary --root <dir> --top 8` | 确认该文件值得转（非 UI、依赖窄） |
| 4 | 转换评估 | `apk2hap assess-conversion --root <dir> --lang jvm --out /tmp/x --json` | 明确 automated/semi/manual 占比 |
| 5 | 生成 golden | `apk2hap gen-golden --lang jvm --src <dir> --main Main.kt --out <dir>` | **双跑逐字节一致**，退出码 0 |
| 6 | 语义翻译 | （agent 逐行翻译，同分支顺序、同正则字面量） | TS 与 Kotlin 结构一一对应 |
| 7 | 保真度 | `apk2hap verify-fidelity --golden a.json --actual b.json` | **100%**，且 `totalItems > 0`（`NO_ITEMS` 默认 exit 1，见硬性规则 5） |
| 8 | ArkTS 适配 | `apk2hap adapt-arkts --src <dir> --out <dir> [--ets]` + `lint-arkts.ts --ets <dir>` | residuals 0 |
| 9 | 可达性 | `apk2hap reachability-probe --project <副本> --sdk ... --hvigor ...` | 0 ArkTS 错误，门禁 PASS |

## 控制与视图不走本流水线

九阶段逐行翻译与整文件 golden **只适用于 1:1 面**（2026-12-03 用户裁定）：数据层（`data/**`、`api/**`）+ 逻辑层（`domain`/`help`/`utils`/`lib`/`service`/`web`/`base`/`core`/`constant`/`di`/`receiver`/`exception` + app 根 + `modules/book`、`modules/rhino`）+ 模型（`model/**`）。分层判定见 `arkts-three-layer-spec.md` §1/§2（先按路径，路径判不出再按 Q1–Q3 兜底）。

- **控制（2.2：`ui/**`、`feature/**` 里的 `*ViewModel`/`*Controller`/`*Contract`）**：【2026-12-13 用户令】只要求**模型对齐**（`model/**` 实体 1:1）+ **按新 UI 自由组织** + 操作结果可断言；
  **不再要求**功能点清单/动作对上游对账、上游决策树镜像、dispatch 面对账、逐字对齐，**不产** golden、**不跑** `verify-fidelity`。与设备强耦合的部分（生命周期、返回栈、权限、窗口、输入法）按鸿蒙语义实现，
  允许与上游不同（沿革：2026-12-02 用户裁定「逻辑一致」，2026-12-13 用户令进一步解除对齐）。
- **视图（2.3：`ui/**`、`feature/**` 的其余文件，含渲染核心）**：**不是翻译对象**，走另一条通道「新 UI 自有功能点清单 + 真机可点」（【2026-12-13 用户令】删除「位置一致」，UI 全部重新设计、组件源=HDS），
  判据见 `arkts-three-layer-spec.md` §2.3，验收见同文件 §3。
- 视图任务**不得**按九阶段派单：不产 golden、不跑 `verify-fidelity`、不按上游行数/文件数排期。
- **UI 设计规范真源（2026-12-13 用户登记）**：设计裁决一律引华为官方 ux-design 三件（设计理念 / 设计原则 / 底部页签，URL 与登记见 `arkts-three-layer-spec.md` 文首 + issue #183 评论【UI 设计规范真源登记】；OpenViking `viking://resources/huawei/ux-design/` 已入库同名文档），不自造规格。
- 视图仍要过 `arktsErrors === 0` 与真机可点（`AGENTS.md` §4.2）；「不走本流水线」不等于放宽证据。
- **渲染核心**（画像素/算位置/手势/动画时序）**整体归 2.3 视图**（2026-12-02 裁定；2026-12-03 重切后不再单列层）：全部用 ArkUI/ArkGraphics 重写，
  不要求逐行 1:1、不要求整文件 golden、**也不再要求纯计算部分的不变量 oracle 与上游对齐**。
  判据是「功能点齐全 + 模拟器点检」（功能点按新 UI 自有清单，【2026-12-13 用户令】）；分页/断行属格式控制与计算，用鸿蒙实现，行为正确即可，显示不必一致。
  无自动证据时须在该模块 `PORTING.md` 显式标注。
- 已有的 1:1 + 整页 golden 样本（`ReaderPaginator`、`ChineseLineBreaker`、`CastMarkers`）保留现状、不回退；
  新代码不强制照抄其结构，也不再为分页/断行新建「与上游一致」的 oracle（2026-12-02 裁定）。
- **「待复刻」只统计 1:1 面（数据 + 逻辑 + 模型）的剩余**。控制与视图各单列（控制按功能点/操作结果、视图按功能点/目的地），**三类不许相加**
  （当前数字与五段缺口见 `facts/conversion-progress.md` 的「分层缺口」段，连其树 sha 与日期一起引）。

## 数据格式兼容豁免（kit / 第三方替代，2026-12-12 新增）

上游功能可被华为 Kit 或成熟第三方包**等价承载**时，不强制 1:1 逐字转写；此时数据层 / 逻辑层 / 模型的九阶段与 golden 判据不适用，改按本节判据验收。

**替代判据**（两条同时满足才可豁免）：

1. **数据格式兼容**：保证上游的数据格式能被兼容管理和处理——输入 / 输出 / 持久化格式可互操作（上游写出的文件我们读得开，我们写出的文件上游或同类工具读得开）；
2. **功能点齐全**：上游该功能的功能点全部有承载，缺一项就不构成豁免。

**显式登记**：每个豁免案例必须登记进 `docs/known-deviations.md`，内容含 **kit 名 + 版本 + 替代范围 + 回退路径**，登记在该文件 C 类（平台替身）分节下，未登记不得落地。豁免是**逐案例审批的显式例外**：逻辑层 1:1 仍是默认，本节不构成面上放宽。首个适用案例：`epublib` → `@kit.ReaderKit` bookParser（API 5.0.4(16)+）为主路径 + 手写最小 OPF/NCX 解析为回退。第二例（2026-12-15，#379 A1）：MultiTTS 语音包 zip 形态 → `@ohos.zlib`（SDK 26）解包 + 本端手写 yaml 逐行解析（该格式的上游是 MultiTTS 1.8.3，不是本仓 pin 的上游仓）。两例都登记在 `docs/known-deviations.md` 的「数据格式兼容豁免」节。

## 装配（DI 组合根与调用点切换）

装配指 DI 组合根（`di/AppModule.ets` 这类单例装配）、注册表，以及「把实现接进既有调用点」的路径切换。
它不属于任何一段（不承载上游算法、**不产 golden**，也没有页面可进、没有功能点清单），
九阶段与上节两条通道都不适用——**这是一类独立工作**，判据见 `arkts-three-layer-spec.md` §1.5。

被装配的**对象本身**仍按各自所属段验收（1:1 面看 golden/fidelity、控制看操作结果可断言、视图看点检）；本节只管「接线对不对」：

1. `arktsErrors = 0`（做法同 `AGENTS.md` §4.2：`reachability-probe`，禁用 `lint-arkts`）；
2. 该路径的 **DB 读数前后可比**：`hdc` 拉 `legado.db` + `-wal` + `-shm` 到本地 `sqlite3`，给改动前后同一条 `select` 的数字
   （路径、命令与「三个文件必须一起拉」的原因见 `docs/facts/device-db-assertions.md`）；
3. **调用点唯一**：旧路径已删、无双套并存——`grep -rn '<旧符号>' entry/src/main/ets --include=*.ets | wc -l` = **0**，
   且 `<新符号>` 命中 **> 0**；旧符号 0 命中须人工抽看 1 处（防「注释掉 / 改名 / 字符串键注册」后残留双套）。

**两个对照（不是可选项，缺一不算完成）**：

- **阳性对照**（判据 1 的前置）：塞一个必错 `.ets` 确认 `arktsErrors > 0`，再撤掉——防 `reachability-probe` fail-open 假绿；
- **阴性对照**（判据 2/3 的补充）：把装配改回旧对象图，上述断言必须**变红**——防「两次都走旧对象」的同义反复；
  不变红说明判据 2 只证「没崩」，不证「接线对了」。

本节**不新增层号**：`AGENTS.md` §2 的三层表不变；适配层（含 DI 装配）的统计见 `docs/TRANSLATION-AUDIT.md`，那是审计口径，不是本节分母。

## 硬性规则

1. **不许跳过 golden**。没有 golden 的翻译产物一律不验收，无论"看起来多等价"（本规则只约束 **1:1 面**（数据层 / 逻辑层 / 模型）产物；
   控制（2.2）与视图（2.3）不是翻译对象，见上节；视图里的分页/断行/测量按 2026-12-02 裁定不要求与上游对齐，凭功能点 + 点检验收）。
2. **不许手工剥离 boundary**。用 `--manual-extractions <json>`。
3. **`--main` 必须在 `--src` 里**，否则表现为"编译成功但运行找不到主类"。
4. **`--logs` / `--out` 指到可写目录**（缺省 refs 根 = 本仓 `refs/`，日志落 `refs/logs`、产物落 `refs/<case>/out`；要写到不入库的本地副本就显式 `--refs .tmp-work/refs`），工具目录只读会崩。
5. **`verify-fidelity` 默认只比一个字段**；多字段产物要按字段分别跑，且必须确认 `totalItems > 0`。
   **0 项可比 ≠ 全部一致**：`apk2hap` 0.2.1 起 `totalItems=0` 默认 fail-closed（`门禁: FAIL`、exit 1）；
   `--allow-empty` 只是显式放行（exit 0，输出仍写「等价性未证明」、`verdict` 仍是 `NO_ITEMS`），**不得当作通过证据**。
   实测命令与原始输出见 `docs/facts/apk2hap-021-upgrade.md`。
6. **正则字面量照抄**。Java 与 JS 的 `\s`、`\u` 位数、`$` 语义都不同；照抄后若 golden 不过，说明确实需要显式展开（如 `\s` → `[ \t\n\u000B\f\r]`），而不是"改好"。
7. **上游的 bug 就是规格**。例：`[\u20000-\u2A6DF]` 在 Java 里实际是 `0-\u2A6D`，必须照抄。
8. **真机不可用时的替代验证**：把 `.ets` 复制成 `.ts`（只改 import 后缀）在 Node 里重放同一份代码——这证明的是 ETS 语义等价，**不是** ArkTS 运行时等价。
9. **汇报必须带实际命令与数字**：golden 场景数、保真度 x/y、可达性模块数/错误数。没有数字的"已完成"不验收。

10. **替换即删除**（2026-12-03 用户令）：新实现必须在同一 PR 删掉旧实现，禁止并行两套（含测试与门禁脚本）。
    门禁 `node scripts/check-no-dup.mjs`（基线棘轮，只许降；已接 CI 的 `cheap-checks`，判据见 `AGENTS.md` §5.1）。规则、白名单与例外**只写在 `AGENTS.md` §5.1**，本文件不复制。

## 已知工具限制（遇到别卡住）

- `gen-golden` 无 `--classpath`：需要第三方 jar 时用 PATH shim 注入 `kotlinc`。
- `reachability-probe` **0.2.1 起有 `--files <a,b>`**：只把列出的 `.ets`（及其 import 闭包）拉进可达图，
  路径找不到 exit 2 并给相近名，不必再临时挪副本。但它仍无「编译阶段真的跑了」的自证标记与内置阳性对照
  （`grep -rlE 'arktsStageRan|positiveControl|failOpen' dist` → 0 文件），**阳性对照要调用方自己加**，见 `facts/apk2hap-021-upgrade.md`。
- `verify-fidelity` 对扁平数据会把 `totalItems` 算成 0：0.2.0 及更早返回 `NO_ITEMS/PASS`（假通过），
  **0.2.1 起返回 `NO_ITEMS/FAIL` + exit 1**（除非 `--allow-empty`）。必须用 `[{scenario,pages:[{text}]}]` 形状或先包装。
- `assess-conversion` 默认 `package-complete` 会虚高可转写率：评估单入口时用严格闭包对照。
- `adapt-arkts` 会覆盖目标目录：产物目录要独立，别指向手写平台文件。

## 证据入库

每个模块完成后，把 `golden.json` + `replay.ts` + `README.md` + 必要小语料放进
`testdata/<module>/`，README 里给出复跑命令（用 `$ARKTS_PORT`）。
