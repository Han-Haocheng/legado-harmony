# case: read-settings-repository-defaults-a（ReadSettingsRepository 子 case 2a/5）

> 证据边界：`ReadSettings.kt` 是**语义本体，真文件在场**（未 stub）；datastore / Flow / AppConfigStore / ReadSettingsGateway 是边界桩（见下）。
> golden 钉住「117 字段默认值表」+「空 Preferences 下 `toReadSettings` 的整字段回落」；`toGatewayPrefMap` 与 4 个遗留回退分支由 `read-settings-repository-defaults-b` 覆盖。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `ReadSettingsRepository.kt`（759 行）+ `ReadSettings.kt`（132 行 / 117 字段默认值） |
| 闭包 | 上游源码 **4 文件 / 1,445 行**（entry 760 + ReadSettings 133 + PreferKey 544 + 边界声明 11），≤1500 行 / ≤10 文件 ✓；harness `Main.kt`(309 行) 不计入 |
| 边界桩 | `kotlinx.coroutines.flow`（Flow/StateFlow/map）、`androidx.datastore.preferences.core`（Preferences 按 name 取值）、`io.legado.app.help.config`（AppConfigStore.atomicUpdate 走真实 toPrefMap + compatDs* 回退）、`io.legado.app.domain.gateway`（ReadSettingsGateway）、`SettingsRepository` 边界声明（closure 内手写） |
| 场景 | **2 场景 / 234 项**：① `ReadSettings()` 117 字段默认值；② 空 Preferences → `toReadSettings` 117 字段 |
| 数字 | `pass=true counts={pass:7,warn:0,fail:0,skip:0}`；fidelity **100%（234/234，missing 0）**；adapt 残留 0；diff 漂移 0 |

## 覆盖 / 未覆盖（规则 1）

**覆盖**：117 个字段的默认值（逐字段 `name=value`）；空库时 117 个 `Keys.*` 查表全部回落到正确默认值（Kotlin 侧真实执行 `buildReadSettings()`）；4 个特殊字段的终态默认（`showBrightnessView="0"`、`brightnessVwPos` 的 `?: "1"`、`readStyleSelect`→`comicStyleSelect` 默认、`readMenuTopBarBlurStyle=ReadMenuBlurStyle.Solid`）。

**未覆盖（逐条）**：

1. `toGatewayPrefMap` 反向映射（117 项键→值）与往返一致 → **defaults-b**
2. `showBrightnessView` 的遗留键回退（`rawPrefValue` 路径）→ **defaults-b**
3. `brightnessVwPos` 的 `when(legacy)` 分支（String / Boolean / null）→ **defaults-b**
4. 有存储值时字段命中（非空 Preferences）→ **defaults-b**
5. `update(transform)` 与 `settings` 流的发射 → 未覆盖（本 case 只到 `currentSettings` 起点）
6. 真实 datastore 持久化与类型转换层（`compatDs*` 的方言转换规则）→ 边界桩，见上表

**本类缺口进度**：writes 已绿；本 case 清掉「117 字段默认值表」这半；剩余「反向映射 + 遗留回退 + 非空命中」由 defaults-b 清。
## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
cd /mnt/d/Project/legado-with-MD3/harmony
node cases/read-settings-repository-defaults-a/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/read-settings-repository-defaults-a" --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json
node harmony/scripts/gate-harmony-slice.mjs --case read-settings-repository-defaults-a --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json   # 一键门禁（conventions + case.ts + adapt）
```

## 固定产物（sha256）

`golden.json` 是提交物，哈希由文件真实内容重算（`sha256sum cases/<id>/golden.json`）：

```text
24a7fc1484901a68c4dd8560770e70493377b4b40f5de6cd247e4c2721a11cfe  golden.json
```


