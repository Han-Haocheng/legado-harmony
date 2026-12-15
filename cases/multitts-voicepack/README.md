# multitts-voicepack（MultiTTS 语音包解析与转换，issue #379 A1）

被测物：`entry/src/main/ets/help/tts/{MultiTtsYaml,MultiTtsVoicePack,MultiTtsHttpSourceMapper}.ets` +
`entry/src/main/ets/model/tts/MultiTtsModels.ets`（纯数据面，零平台依赖）。
参照实现：`cases/multitts-voicepack/harness/`（SnakeYAML + 按反编译产物逐字段声明的 POJO）。

## 判据（2026-12-15 实测）

| 项 | 读数 |
|---|---|
| golden | `scenarios=8 items=721`（两次运行逐字节一致） |
| fidelity | `verdict=PASS fidelityPct=100 sameItems=721 totalItems=721 missingScenarios=0` |
| convert | `pass=true ran=21 fail=0` |
| case | `pass=true counts={pass:5,warn:0,fail:0,skip:0}` |

## 复现

```bash
apk2hap case --case multitts-voicepack --json        # 5 个 stage：prepare / golden / golden-replay / fidelity / convert
node cases/multitts-voicepack/prepare.mjs            # fixture 齐备（17 件）
node cases/multitts-voicepack/golden-oracle.mjs --json   # 重产 golden.json（需 JDK + snakeyaml jar）
node cases/_shared/runner.mjs --case multitts-voicepack  # actual 侧 + convert-actual.json
node cases/multitts-voicepack/convert-checks.mjs --json  # 转换器/去重断言（21 项）
```

判据：`fidelity` 的 `verdict=PASS / fidelityPct=100 / missingScenarios=0 / totalItems=721`，
`convert` 的 `pass=true ran=21 fail=0`，`case` 的 `pass=true counts={pass:5,...}`。
`apk2hap` 需在 PATH；snakeyaml jar 缺失时 `golden` 显式退 2（可用 `MULTITTS_SNAKEYAML_JAR` 指定）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/multitts-voicepack/case.json` | `3b6fcd124a9671bbc96a648e57153ec41afbee7ba37b728ac35064dd9f2ae233` |
| `cases/multitts-voicepack/golden.json` | `7eb5a2e15b4b0f9ee9a7de8d89ae3dc148679e7d71e9c485975843e5ad0dcc49` |
| `cases/multitts-voicepack/scenarios.ts` | `35b1a6e860dea412d7cbccca996d7c35727244397041da10de71329856db2f3d` |
| `cases/multitts-voicepack/golden-oracle.mjs` | `d200bdc7c4c2a00ed594098c86792221c2afe86bc481b2f03ff0f88ed8f50cca` |
| `cases/multitts-voicepack/convert-golden.json` | `bbf0e13fa237810d46078d599f661d672cdced51383951769b22d7500c52925b` |
| `cases/multitts-voicepack/convert-checks.mjs` | `3e32401dc9583fbcf47d0e52aafde4b15c4d55272380218188ee99d77a74117c` |
| `cases/multitts-voicepack/replay-plan.json` | `3fcfe23b71fb958870b8899ac5ff82f3cb54060015bedc6f9986f3be41dcd94b` |
| `cases/multitts-voicepack/fixtures.mjs` | `736b97320557f0cdbc1bd66cdb22793021a8d71adbd81a5fc3ebbefcc5df3984` |
| `cases/multitts-voicepack/prepare.mjs` | `629adcf7f856374dd7eb43fad176560d274ed89656779aa18332be56eb9c32a0` |
| `cases/multitts-voicepack/harness/Oracle.java` | `b461f226300e8eedeb6a4ae413190eec0754fa242084ebcd1be944a96642ca3f` |
| `entry/src/main/ets/model/tts/MultiTtsModels.ets` | `e96097314e6e2d289607664ef4bb8a1fe46c16633d5af4c192389a8bbe15aafe` |
| `entry/src/main/ets/help/tts/MultiTtsYaml.ets` | `47198e6f502f45475bae7b7ad067b25c28f980f446a88ead3ddef08e3119e4fd` |
| `entry/src/main/ets/help/tts/MultiTtsVoicePack.ets` | `e729b3bd67883776d65a572663cd0b7849b7a5755c53a4be00b3a19b8aaa3173` |
| `entry/src/main/ets/help/tts/MultiTtsHttpSourceMapper.ets` | `76b2fa4a1bfbb5d070fe1684625c6772125526b4a136cc813d60a90568303f56` |
| `entry/src/main/ets/help/tts/MultiTtsVoicePackImporter.ets` | `c29072f7af382369732149f4e7217f0682aba99281be51e93e20e27c487a20e5` |

上表锁的是**被测物、harness 与 golden 本体**；任一改动即哈希变化，便于复核。
复验：重跑「复现」两条命令后对 `golden.json` 重算 `sha256sum`（golden 生成器自带「两次运行逐字节一致」判据）。

## 接线状态（死码登记）

四个产品文件当前**没有调用点**（导入 UI 是另一张卡，本卡写域不含 `ui/**`/`service/**`），
按 `AGENTS.md` §4.2 登记为**待接线的死码**：默认 `scripts/build.sh` 不编译它们。
编译证据是一次性正反对照（2026-12-15 实测，非入库状态）：
把 `MultiTtsVoicePackImporter` 临时 import 进 `pages/Index.ets` 后，
① 在 `MultiTtsYaml.ets` 注入语法错 → `build rc=255`、11 条 ERROR、日志点名 `MultiTtsYaml.ets:3:1`；
② 撤掉注入错 → `build rc=0`、ERROR 0。随后撤掉临时 import，`git status` 对 `Index.ets` 无条目。
接线后必须重跑一次全量构建（§4.2）。

## 为什么参照实现是 SnakeYAML

MultiTTS 1.8.3 读 `engines.yaml` / `roles.yaml` 走的是 `new P2.a(2).k(InputStream, Class)`
（`K6/d.java:129-136`），解出来就是 SnakeYAML 的 `Yaml.loadAs`；`config.yaml` / `voice_pool.yaml`
是「Map → 对象」装载。所以 golden 侧**不是本端实现的副本**，而是上游自己的解析器 + 上游自己的模型
（`harness/org/nobody/multitts/**` 只声明字段，无方法体）。

一个实测细节：SnakeYAML 2.6 默认拒全局标签（`Global tag is not allowed: tag:yaml.org,2002:org.nobody...`），
上游用的旧版允许；参照实现显式 `LoaderOptions.setTagInspector(tag -> true)` 才等价。
这也正是本端四个 yaml 全部**手写逐行解析、不引 YAML 库**的原因（上游 legado 侧
`VoicePoolTransfer.kt:453` 对同一现象有同样结论）。

## 覆盖内容（8 场景 / 721 items）

| 场景 | 输入 | 覆盖 |
|---|---|---|
| `dir-real-structure` | `fixtures/real-structure/` | 真实包结构（脱敏后）：6 引擎 / 3 组音色 / 4 池条目 / 3 角色规则；块标量、`null` 与 `''`、中文与 emoji、超长 regex |
| `dir-synthetic` | `fixtures/synthetic/` | 合成包：`type: http` 引擎 + 无 type 引擎 + 内建引擎；`header` 块标量；一字段一断言 |
| `archive-nested` | `fixtures/zip/nested.zip` + 条目清单 | **zip 形态**：条目带一层目录前缀时的四件定位 |
| `archive-missing-roles` | `fixtures/zip/missing-roles.zip` | zip 缺 `roles.yaml` → `missing=roles.yaml` |
| `err-missing-engines` | `fixtures/bad-missing-engines/` | 缺 `engines.yaml` → `E_MISSING_FILE` + 消息文本 |
| `err-unknown-tag` | `fixtures/bad-unknown-tag/` | 白名单外 `!!` 标签 → `E_UNKNOWN_TAG` + 标签名与行号 |
| `err-unknown-engine` | `fixtures/bad-unknown-engine/` | config 组名引用不存在的 code → `E_UNKNOWN_ENGINE` |
| `err-empty-engines` | `fixtures/bad-empty-engines/` | `engines:` 为空 → `E_EMPTY_ENGINES` |

转换器/去重另算（`convert-golden.json`，21 项）：`type=http` 且 url 非空才可转、`voiceCode → currentToneID`、
白名单外模板表达式逐条报出、`sampleRate/speed/volume/pitch/locale/param/extendUI` 只存不映射、
未支持引擎列出原因、同包重复导入不产生第二份源。

## fixture 与脱敏规则

- `tools/make-fixtures.mjs` 从实物包一次性生成 `fixtures/real-structure/`（生成器入库留痕，**不是** case stage：
  它读的是用户本机 `~/Downloads` 下的实物包，不在仓内也不在 CI 上可得）。
  取法：engines 保留 6 个 code 的条目；config 保留 3 个引擎组，每组前 8 块 + 含块标量/16 位 hex/`locale`/`pitch` 的块（上限 16）；
  roles 保留前 3 条规则；voice_pool 全量。注释行整段丢弃（注释里有示例 url）。
- **脱敏**：`param` 与 `extendUI` 的值里，长度 ≥12 的 hex 串替换成同长度的 `f`、长度 ≥12 的纯数字串替换成同长度的 `9`；
  其余字段原样。生成后复核：`grep -nE '[0-9a-f]{16}' fixtures/real-structure/config.yaml` 只应命中 `f…` 占位符。
- `tools/make-zips.mjs` 生成 `fixtures/zip/*.zip`（store 法、固定时间戳，可复算字节）与配套条目清单。
- **四个 yaml 在仓内带 `.fixture` 后缀**（`engines.yaml.fixture` 等），由 `prepare.mjs`（`fixtures.mjs` 的 `materializeFixtures`）物化到 `out/case/multitts-voicepack/fixtures/<dir>/<name>.yaml` 供解析链读取。
  原因：CI 的 `cheap-checks` 用 `git ls-files '*.yaml' | yaml.safe_load` 守 Issue Forms/workflow，而本格式的 `!!` 全局标签对 pyyaml 就是非法输入（这正是本端手写解析器的理由）——把 fixture 排除在那个 glob 之外，比放宽 CI 判据更合适。
- `voice_pool.yaml` 的分组名与音色名含中文/emoji 与 `•`，原样保留（它们是解析面的一部分，不含凭据）。

## 证据边界

- 解析字段的期望值来自上游解析器（SnakeYAML）+ 上游模型，**不是**本端输出的副本；721 项全等即「逐字段与上游一致」。
- 错误码与错误文本属**本端规格**（上游没有对应报错），由参照实现与产品实现各自独立实现后对齐；
  它能证明「本端显式报错且两侧口径一致」，不能证明「上游也这么报」。
- `config.yaml` 在 MultiTTS 1.8.3 里**没有读取点**（反编译树全库检索未命中；`Config.java` 标 `@Deprecated` 且无引用）。
  本 case 对它的口径是「SnakeYAML 绑定到 `Speaker` 字段」；上游 `Speaker(Map)` 构造器（`Speaker.java:78-139`）
  少读一个 `note`，本实现保留 `note`，差异已登记 `docs/known-deviations.md`。
- `Engine.count` 是 transient 字段，恒 0；`RoleRule.pattern` 是运行期派生，yaml 不写，只在 golden 里比对 `regexLength`。

## 无 golden 覆盖（明确声明）

| 段 | 为何无 golden |
|---|---|
| `MultiTtsVoicePackImporter.importFrom` | 依赖 `HttpTtsRepository` 与平台 IO，Node 重放拿不到；去重**决策**（`MultiTtsHttpSourceMapper.plan`）已覆盖，落库与事务不覆盖 |
| zip 解包本体 | 产品走 `@ohos.zlib`（`MultiTtsSourceReader` 端口），解包是平台能力；本 case 只覆盖「条目名 → 四个 yaml」的定位 |
| `@ohos.zlib` 解包失败路径 | 平台错误码，未构造；导入端遇到时按原样上抛 |

## 变异对照

把 `fixtures/synthetic/engines.yaml` 的 url 里 `{{voiceCode}}` 改成 `{{voiceCodeX}}` → `convert` 与 `fidelity` 双向变红
（前者 `unmappedVars` 多一条、后者 `engines[0].url` 不等）；把 `config.yaml` 任一处 `speed` 从 `1.0` 改 `1.4`
→ `fidelity` 在该项上 DIFF。断言链不是恒真。
