# multitts-import（MultiTTS 语音包导入编排 + 端口替身语义，issue #392）

被测物：`entry/src/main/ets/help/tts/MultiTtsVoicePackImporter.ets`（读包 → 解析 → 转换 → 去重计划 → 落库编排）
与 `entry/src/main/ets/help/tts/MultiTtsHttpSourceMapper.ets`（转换 / 去重判据；逐字段 golden 见 `cases/multitts-voicepack`）。

## 判据（2026-12-15 实测）

| 项 | 读数 |
|---|---|
| replay | `{"ran":35,"out":"out/multitts-import/import-actual.json"}`（rc=0） |
| import-checks | `pass=true ran=35 fail=0 extra=[]` |
| 覆盖点 | 导入 2 源且主键互不相同（防 INSERT OR REPLACE 覆盖）／未支持引擎显式报出／被包内引用的未实现引擎 E_UNSUPPORTED_ENGINE／重复导入 0 新增 + 2 跳过（行数不变）／缺 roles.yaml 报 E_MISSING_FILE／模板 {{voiceCode}}→{{currentToneID}} 改名与未映射表达式报出 |

## 复现

```bash
node cases/_shared/runner.mjs --case multitts-import          # actual 侧（4 个 fixture 包）
node cases/multitts-import/import-checks.mjs --json           # 35 项手写期望对拍
```

判据：runner rc=0，且 import-checks 的 `pass=true / ran=35 / fail=0 / extra=[]`。

## 证据边界（重要）

- **覆盖面**：装配面 —— 读包 → 解析 → 转换 → 去重计划 → 调 `HttpTtsRepository.importWithCatalogs`（唯一写库出口）。
- **不覆盖**：`@ohos.zlib` 解包（产品侧唯一解包入口是 `utils/ZipUtils.ets` 的 `unZipToPath`，调用点见
  `help/tts/MultiTtsZlibSourceReader.ets`；设备行为未验证）／真实 RDB 落库（`HttpTtsRepositoryImpl` 由 `cases/repoimpl-wave1` 覆盖）／
  导入 UI（`ui/book/readaloud/multitts/MultiTtsImportScreen.ets`，视图面判据 = 新 UI 功能点 + 点检，不在本 case）。
- **两类重放替身**（只影响 Node 重放，不影响产品编译，且都由 `replay-plan.json` 显式声明）：
  1. `model/audio/ReadAloudTypes.ets` 含 `export enum`，`--experimental-strip-types` 加载不了（enum 需生成代码）→
     用同名最小替身 `ReadAloudTypesStub.ts`（只保留本 case 用到的 `HttpTtsCatalogDraft` / `HttpTtsSpeakerDraft`；
     **可证范围**：这两个数据类的字段名与结构（产品 importer 与 `HttpTtsRepository` 就按这些字段构造/读取，字段写错在
     `arktsErrors=0` 的编译面暴露）；**失效范围**：该文件其余类型、枚举语义与行为方法）。
  2. `HttpTtsRepository` 是 interface（strip-types 会擦除），ESM 里按值 import 会报
     `does not provide an export named` → 重放侧改写为 `import type`（`cases/_shared/runner.mjs` 的 `replaces` 是
     `String.replace`，只替第一处，故 import 拆分与相对路径改写必须在**同一条**规则里一次做完）。
- **未验证项**：真实 picker uri（zip / 目录）经 `fileIo` 打开与 `decompressFile` 解包；设备侧真机导入与出声
  （**导入 ≠ 出声**，见 issue #392 验收）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/multitts-import/case.json` | `66dc6d1f9358037749520c23c98b134520e18084287aeb08493635444730281d` |
| `cases/multitts-import/replay-plan.json` | `31d0b9e7149b7678ee39d2824fdbb8da220fe17a9e699a372ff243f3e31e3aa9` |
| `cases/multitts-import/replay-import.ts` | `f792422a30167b8e86472f00dac4881221ff9a9f73735b3ba87e7e5c657c99d0` |
| `cases/multitts-import/import-checks.mjs` | `b306261674f976e104a8762f07762263583a4c9e7d25e57fffe33ebc249cb204` |
| `cases/multitts-import/import-golden.json` | `6e835248929d2aff9183bb4cb734cf5ce660a36888b3e88758c0eb132c841f6a` |
| `cases/multitts-import/ReadAloudTypesStub.ts` | `709f32e9b600c464e2950da6fd2db9f7d5cb914fb2da1d6e10dff6c18c39fcc3` |
| `cases/multitts-import/fixtures/two-http/engines.yaml.fixture` | `a70e9ac1befe92ccb5e72ceac7ecfcf705135bbfd5c673670a329d959eb74ee7` |
| `cases/multitts-import/fixtures/two-http/config.yaml.fixture` | `38e4afb2743e20c392a288ae97fbc1d8ac2caeca63a6a83603c8e8c329d903db` |
| `cases/multitts-import/fixtures/two-http/voice_pool.yaml.fixture` | `10e83949507b998720244a90e55aa6b91839d31ad7701492d6454359ce995bfe` |
| `cases/multitts-import/fixtures/two-http/roles.yaml.fixture` | `77bf9aed7ccacc06a847ec5b295073fb85d6e39135e44286b60969706982488a` |
| `cases/multitts-import/fixtures/overlap/engines.yaml.fixture` | `6b850cd879ea11fc0b5486a0b035ae69be5c3d912211a5671d7194c0085671b0` |
| `cases/multitts-import/fixtures/fatal-ref/engines.yaml.fixture` | `2ebb4e696efb4699159989469e012a004ca783f350bf19830bd713bb232ab0a0` |
| `cases/multitts-import/fixtures/missing-roles/engines.yaml.fixture` | `4f7e20f973a77e2fd9837a819fd1eba14fbff9f30c9dc1156638f7f011822821` |
| `entry/src/main/ets/help/tts/MultiTtsVoicePackImporter.ets` | `b48c0513f96dc598aa96bd7edc81d0b98cf7bb35335ff1eec06f3f3aa66ea44a` |
| `entry/src/main/ets/help/tts/MultiTtsZlibSourceReader.ets` | `0ea6cc66116d6308ba3e6ddedc1883a817528ccb45385cdf41fb869caf31f574` |

（其余 11 个 fixture 文件的 sha256 用 `find cases/multitts-import -type f | sort | xargs sha256sum` 现算。）
