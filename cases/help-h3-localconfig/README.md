# help-h3-localconfig（逻辑层 1:1 · help 其它域批 H3：LocalConfig）

来源（help-h3-localconfig）：任务卡 #728（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H3）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-728-help-h3`（help-h3-localconfig）。上游路径前缀 `app/src/main/java/io/legado/app/help/config/`，产品路径前缀 `entry/src/main/ets/help/config/`。

## 被测面（1 目标文件 + 1 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `LocalConfig.kt` | 179 | `help/config/LocalConfig.ets` | SharedPreferences 委托面（get/put/contains/remove + 类型兼容读）；password/lastBackup/privacyPolicyOk（localPreferencesRepository）；navExtended/appLocaleMigrated/版本帮助标记/isFirstOpenApp/bookInfoDeleteAlert/deleteBookOriginal；默认数据版本门控 needUp* + mark*UpToDate |
| `constant/PreferKey.kt` | 543 | —（闭包依赖真身） | navExtended 键 |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 2 个上游 pin 文件（LocalConfig / PreferKey），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；8 场景 / 71 项 |
| golden sha256 | `65446a48a24fb89d38099723bdde455047290a340f26d48f0e8e0be6a1a848ea` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（71/71 项、8/8 场景）、`missingScenarios=0`、`totalItems=71` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 3 条（LocalConfig / PreferKey / LocalPreferenceKeys） |

## 场景表（8 场景 / 71 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_defaults | 12 | 12 项属性默认值（null/0/false/true） |
| s2_first_open | 3 | isFirstOpenApp 首次 true → 写 false；再读 false；底层 firstOpen=false |
| s3_is_last_version | 12 | readHelpVersion 首次 false→版本 1→true；firstRead=false 且版本缺省→true 且不写版本；rule 无 firstOpenKey；backup firstBackup=false 分支 |
| s4_default_gates | 12 | 四个 needUp* 初始 true；mark*UpToDate 写 6/4/6/3 且幂等；更高版本不覆盖；旧版本重新置 true 再 mark |
| s5_password_backup | 9 | password 空串回 null、null 写空串；lastBackup 写 1234567890123；privacyPolicyOk 切换；仓库内存值一致 |
| s6_flags | 8 | navExtended/appLocaleMigrated/bookInfoDeleteAlert/deleteBookOriginal 默认与写后 |
| s7_version_code | 3 | versionCode 0 → 202601020755 读写与底层 long |
| s8_shared_surface | 12 | getBoolean/getInt/getLong/getString（缺省与默认）/put*/contains/remove |

## 平台替身与证据边界（help-h3-localconfig · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H3 四档登记」）

- `LocalConfig.ets`：`appCtx.getSharedPreferences("local")` + `localPreferencesRepository` → 全仓统一 AppConfigStore（键名照抄上游、不加前缀）；`runBlocking { ...first() }` → 同步读 preferences；`edit {}` → putXxx/remove；`KoinJavaComponent.get(SettingsRepository)` → 直接读写 AppConfigStore。**可证范围**：s1–s8；**失效范围**：上游 "local" SP 与 settings DataStore 的文件级隔离不存在（同名键会互相影响，例如 password/last_backup 与 LocalConfig 委托面同库；场景未跨 space 断言同名键）。**替换即删除**：`DefaultData.ets` 的 DICT/TXT 版本门控（常量、键、needUp*/mark*）已删除并改引 LocalConfig；`Backup.ets` 的 readLastBackup/writeLastBackup 已改走 `LocalConfig.lastBackup` + awaitPendingWrites。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 2 个上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（android.content.Context+SharedPreferences 内存实现 / androidx edit / PreferencesExtensions 一参扩展 / appCtx / LocalPreferencesKeys 3 键 / SettingsRepository + StubSettingsRepository / KoinJavaComponent / kotlinx.coroutines.runBlocking + Flow.first）。**golden 基于 stub，不等于真实 Android DataStore/SharedPreferences 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（AppConfigStore / ConfigPrefs 为内存同形边界替身，PreferKey/LocalPreferenceKeys 为产品真身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

1/1 目标文件全部转写，无未转文件；`localPreferencesRepository` 的 Flow/runBlocking 属平台替身（见上）。

## 复现

```bash
node cases/help-h3-localconfig/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h3-localconfig/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h3-localconfig/golden.json --actual out/case/help-h3-localconfig/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/LocalConfig.ets` | `89bd773f9ee14f99e85ad32f50215ac5dd3725be971a3be328cd8999ec41744e` |
| `entry/src/main/ets/constant/PreferKey.ets` | `3c4c8921c6cb2ea9b06956cfb942eeb306bbffe3b4a220d93f02c3f6fc24640c` |
| `entry/src/main/ets/constant/LocalPreferenceKeys.ets` | `0e4d68f1e58a94362c43dfe39ad70861aa76e7ecb5260685828694a59db066fb` |
| `cases/help-h3-localconfig/golden.json` | `65446a48a24fb89d38099723bdde455047290a340f26d48f0e8e0be6a1a848ea` |
| `cases/help-h3-localconfig/actual.json` | `32634d3d7a271fb19773ed1aa3775084fc88c38db0a1f555e67e3b80fbb4d6f9` |
| `cases/help-h3-localconfig/harness/Main.kt` | `24c73686c98a55f3ef480e1e6af4a580c8867cccaaa5dc53c2cb1f6fc135fb2a` |
| `cases/help-h3-localconfig/src/scenarios.ts` | `793d9b4c475eafaae3b393503f96862dfec9cedece16abd6d1555dc556d39dab` |
| `cases/help-h3-localconfig/src/prepare.mjs` | `d0e72a60f5a0304336857082b98aa18722c1ff502a45295fe266e6acbca6dbd7` |