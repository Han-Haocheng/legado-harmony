# case: read-settings-repository-writes（S 档切片，M1 数据层第一批，ReadSettingsRepository 子 case 1/2）

> **证据边界**：入口是上游文件的**行区间子集**（97 个 setter 逐行照抄），依赖的 SettingsRepository 是手写边界接口，
> 读路径（`currentSettings` / `settings` / `preferences` / `update`）不在闭包内。golden 钉住「setter -> 偏好键 -> 写入值」，
> **不覆盖** datastore 持久化、原子更新与 90 字段默认值映射（后者见下一条 case）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `app/src/main/java/io/legado/app/data/repository/ReadSettingsRepository.kt`（759 行 / 8 文件原始闭包 2,098 行） |
| 本 case 入口 | 同文件的行区间子集：97 个 `suspend fun set*` 逐行照抄 + 类声明 + 内联边界接口，落地 `closure-min` |
| 闭包（落地） | **2 个上游 .kt / 1,302 行**（子集 ≤ 400 行 + `PreferKey.kt` 543 行）+ `harness/Main.kt`；满足 s-tier 尺寸上限（10 文件 / 1,500 行） |
| 边界 stub | 5 个 package 级内联桩（`kotlinx.coroutines.flow` / `androidx.datastore.preferences.core` / `io.legado.app.help.config` / `io.legado.app.domain.model.settings` / `io.legado.app.domain.gateway`）+ 1 个内联接口 `SettingsRepository` |
| 场景 | **5 场景 / 98 项**（String 13 / Int 37 / Boolean 43 / Float 1 / 复合写入口 4） |
| 数字 | `case --json` → **pass=true counts={pass:7,warn:0,fail:0,skip:0}**；fidelity **100%（98/98 项、5/5 场景、MISSING 0）**；adapt 残留 0；diff 漂移全 0 |

## 为什么是子集入口（实测结论，不是偏好）

整文件闭包 8 文件 / 2,098 行超尺寸上限；而按方法族 stub 读路径**编译不过**——读路径（`compatDs*` + `ReadSettings` 90 字段映射）与 97 个 setter 在同一个编译单元，实测 stub 后 **115 处类型错误**（`Preferences.Key<T>` vs `String`、`too many arguments`、`T` 无法推断）。
因此入口取上游**行区间副本**：`prepare.mjs` 从上游按 `suspend fun set` 边界切片，97 个 setter 一字不改；读路径代码不在闭包里（`subset.includes("override ")` 断言兜底）。

## 覆盖 / 未覆盖（规则 1）

**覆盖（97 个方法，逐条）**：

- String 型 13：`setScreenOrientation` `setKeepLight` `setTitleBarMode` `setShowBrightnessView` `setBrightnessVwPos` `setReadSliderMode` `setDoubleHorizontalPage` `setProgressBarBehavior` `setClickImgWay` `setFontFolder` `setTocUiUseReplace`（实际为 Boolean，见下）… 以 `01 String 型 setter 键值绑定` 场景的 13 条为准
- Int 型 37（含 16 个 `value.coerceIn(min,max)` 夹取）：`setMenuAlpha` `setReadBrightness` `setPageTouchSlop` `setMaxLengthWithNoToc` `setAutoReadSpeed` `setSystemTypefaces` `setPreDownloadNum` `setReadStyleSelect` `setComicStyleSelect` `setReadBarStyle` `setReadMenu*Color*` 等，夹取项在 harness/TS 两侧都按 `coerceIn` 实现且用 `max+1` 触发上界
- Boolean 型 43：`setHideStatusBar` `setTextFullJustify` … `setReadMenuFloatingBottomBar` 等
- Float 型 1：`setReadMenuLensRadius`（`coerceIn(0f, 48f)`）
- 复合写入口 4：`setPageKeys`（`putStrings(prevKeys,nextKeys)` 一次批量写）、`setClickAction`（动态键 `putInt(key,…)`）、`setStyleSelect` 两个分支（-> `setComicStyleSelect` / `setReadStyleSelect`）

**未覆盖（逐条）**：

1. `currentSettings`（读路径，`preferencesFlow.value.toReadSettings()`）
2. `settings`（`Flow<ReadSettings>` 读流）
3. `preferences`（`Flow<ReadPreferences>` 别名）
4. `update(transform)`（`AppConfigStore.atomicUpdate` 原子更新）
5. `Preferences -> ReadSettings` 的 90 字段映射与全部默认值 → 由 **`read-settings-repository-defaults`** 覆盖
6. 真实 `SettingsRepository`（datastore 写入、迁移、`putLong`/`putStringSet`/`remove` 等未用到的写入口）
7. `BookExportSettingsRepository`（coupled，未转写）

**跨类 vs 本类缺口（规则 3 口径）**：上表 1–5 是 `ReadSettingsRepository` 的**本类**缺口，由 `read-settings-repository-defaults`
补齐；6–7 属**跨类**（`SettingsRepository` 的其它写入口、`BookExportSettingsRepository`），不计入本类完成度。
即：本类完成 = writes 绿 + defaults 绿 + 本类缺口（1–5）清空。

## 产品接入

| 产品文件 | 对齐关系 |
|---|---|
| `harmony/entry/src/main/ets/data/ReadSettingsRepository.ets` | 97 个 `setXxx` 逐条对齐（含 16 个 `coerceIn` 夹取、`setPageKeys` 批量写、`setClickAction` 动态键、`setStyleSelect` 分流）；键为上游 `PreferKey` 常量值字面量 |
| `harmony/entry/src/main/ets/data/SettingsRepository.ets` | 写端口（5 个 put）+ `ConfigPrefSettingsRepository`（落到既有 `ConfigPrefStore`） |
| `harmony/entry/src/main/ets/di/AppModule.ets` | 新增 `readSettingsRepository` 懒装配 getter |

产品侧偏差（实现形态，不是语义改动）：上游 `suspend` → `Promise`；上游 `Map<String,String>` → ArkTS `Map`；键由 `PreferKey` 常量改为字面量（值逐字一致，golden 已钉住）。

## 复现

> 唯一命令块：cwd 必须是 `<repo>/harmony`；`--refs` 指热路径 `harmony/.tmp-work/refs`（相对写法 `$PWD/.tmp-work/refs`）。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI；也可 PATH="$HOME/.local/bin:$PATH" 后直接调 apk2hap
cd /mnt/d/Project/legado-with-MD3/harmony
node cases/read-settings-repository-writes/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/read-settings-repository-writes" --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json
node harmony/scripts/gate-harmony-slice.mjs --case read-settings-repository-writes --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json   # 一键门禁（conventions + case.ts + adapt）
```

`prepare.mjs` 干净检出即可自举（读 `<repo>/app` 的上游文件切片），fail-closed：上游缺失 / set 方法数 ≠ 97 / 子集出现 `override` → exit 2。
`freeze.mjs` 把 `gen-golden` 产物冻结成 case 目录的 `golden.json`（提交物）。

## 固定产物（sha256）

`golden.json` 是提交物，哈希由文件真实内容重算（`sha256sum cases/<id>/golden.json`）：

```text
1e774820d48bdd5ef3e5f2fb5ac1ec3527e7edfdadb139a19973d1d55e2a4d61  golden.json
```


