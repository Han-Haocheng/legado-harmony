# case: read-settings-repository-defaults-b（ReadSettingsRepository 子 case 2b/5）

> 证据边界：`ReadSettings.kt`（117 字段）、`PreferKey.kt`（Keys 别名源）、`ReadSettingsRepository.kt`（`toGatewayPrefMap` + `buildReadSettings`）都是**真文件在场**；
> datastore / Flow / `compatDs*` 是边界桩（见下）。golden 钉住「117 项键映射 + 回灌往返 + 4 个遗留/依赖分支」。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `ReadSettingsRepository.kt`（759 行）+ `ReadSettings.kt`（132 行）+ `PreferKey.kt`（544 行） |
| 闭包 | 与 `defaults-a` 同构：上游源码 **4 文件 / 1,445 行**（≤1500 / ≤10 文件 ✓），harness 不计入 |
| 边界桩 | 同 `defaults-a`（flow / Preferences / AppConfigStore+compatDs* / ReadSettingsGateway / 边界 `SettingsRepository`） |
| 场景 | **5 场景 / 244 项**：①`toGatewayPrefMap` 117 项键映射；②映射回灌 `Preferences` 后往返 117 字段；③`showBrightnessView` 遗留回退 3 项；④`brightnessVwPos` 的 `when(legacy)` 5 项；⑤依赖默认 2 项（`ReadStyleSelect`→`comicStyleSelect`、`ReadMenuBlurStyle.Solid`） |
| 数字 | `pass=true counts={pass:7,warn:0,fail:0,skip:0}`；fidelity **100%（244/244，missing 0）**；adapt 残留 0；diff 漂移 0 |

## 覆盖 / 未覆盖（规则 1）

**覆盖**：117 个字段 → `PreferKey` 字符串的键映射（顺序同上游 `mapOf`）；该映射回灌 `Preferences` 再 `toReadSettings` 的往返一致（117 字段）；`showBrightnessView` 的「新键优先 → 遗留键 → `"0"`」三级；`brightnessVwPos` 的「新键优先 → 遗留 String/Boolean(→"1"/"0") → 默认 `"1"`」；`comicStyleSelect` 以 `readStyleSelect` 为默认；`readMenuTopBarBlurStyle` 的 `ReadMenuBlurStyle.Solid` 常量默认。

**未覆盖（逐条）**：
1. `update(transform)` 的原子写入与 `settings` 流的发射（流语义在 stub 之外）
2. 真实 datastore 持久化、`compatDs*` 的类型转换方言（边界桩，见上表）
3. `BookExportSettingsRepository`（跨类，不在本类口径）

**本类缺口进度**：writes 绿 + defaults-a 绿 + 本 case 绿 ⇒ 缺口 1–5 中的「默认值表、反向映射、遗留回退」全部清空，仅剩 `update`/`settings` 流（缺口 5 的写回侧）待 M2 接线时补。
## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
cd /mnt/d/Project/legado-with-MD3/harmony
node cases/read-settings-repository-defaults-b/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/read-settings-repository-defaults-b" --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json
node harmony/scripts/gate-harmony-slice.mjs --case read-settings-repository-defaults-b --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json   # 一键门禁（conventions + case.ts + adapt）
```

## 固定产物（sha256）

`golden.json` 是提交物，哈希由文件真实内容重算（`sha256sum cases/<id>/golden.json`）：

```text
d22ae07c0ed91e8233ad3da3245005f5f866ccfa58bd2b4f9a275bbb5562e137  golden.json
```


