# case: theme-package-data（主题包数据面，issue #56）

> **证据边界**：本 case 覆盖「纯数据变换」——旧版主题 JSON 的混淆字段还原、主题包清单 JSON、
> SavedTheme 目录/命名规则、包内路径安全、配置剥离。**不覆盖** zip 二进制布局、File 复制/rename、
> ContentResolver/图集（平台 API，见文末「无 golden 覆盖」）。
> 机制：把产品 .ets 复制成 .ts 由 Node 执行（AGENTS §7：只证明 ETS 语义等价，不是 ArkTS 运行时等价）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `help/config/ThemeImportExport.kt`（393 行）+ `help/config/ThemePackageManager.kt`（1254 行）+ `domain/model/settings/ThemeExportData.kt`（123 行），pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd` |
| 产品实现 | `help/config/ThemeExportDataJson.ets`、`ThemePackageManifest.ets`、`ThemeImportExport.ets`、`ThemePackageManager.ets` |
| 场景 | 5 组 / **147 项**（S1 旧版 76 映射 + 11 默认值 + 2 资源；S2 新格式 10；S3 非法 3；S4 清单 10；S5 命名/路径/扩展名/剥离 35） |
| 期望值来源 | `table.mjs` 的 `LEGACY_MAP`：逐项转写自 `ThemeImportExport.kt:296-366`（键=混淆名、值=字段名），**不抄实现输出** |
| 判据 | `node cases/theme-package-data/run.mjs --json` → `pass=true, counts={ran:147,pass:147,fail:0,drift:0}`；totalItems>0，无 NO_ITEMS 风险 |
| 变异对照 | 把任一项期望值改错（本轮实测 `themeColorNight: 0→1`）→ `pass=false, fail=1, drift=1`，证明断言可红 |

## SavedTheme 落盘形态（选型与理由）

上游（`ThemePackageManager.kt:659-671`、`:312-350`）的形态是**目录即主题**：

```
files/saved_themes/
  theme_<URLEncoder(name)>/          # :667 savedThemeDir = "theme_" + encode(name)
    manifest.json                    # :64 MANIFEST_PATH，ThemePackageManifest（formatVersion=1）
    assets/background/light.jpg      # :1010-1068 assetSources 的 entryBase + 扩展名
    assets/navigation/home.png
  <旧版>.json                        # 旧版单文件主题，migrateLegacySavedThemes 迁走并删除（:241-263）
```

**选择沿用「目录 + manifest.json」而不是 SQLite 表**，理由：

1. 主题包含二进制资源（背景/导航图标/字体），放表里要么 base64 塞行、要么资源仍落盘，两种都比上游多一层；
2. 目录形态与主题包 zip 结构**同构**（导出 = 把目录 walk 成 zip，`:390-409`），迁移/备份/分享一条路径；
3. 上游 `SavedTheme.packageRootPath / packageManifest` 就是「已读盘的目录 + 清单」，改表结构等于重写数据模型；
4. 旧版兼容只需根目录下的 `.json` 文件（`:237 hasLegacySavedThemes`），表方案还得额外建「遗留格式」列。

代价（已登记）：主题名中文/空格要 URL 编码成目录名（`urlEncode`，space→+）；改名 = 换目录。

## 与 ThemePackageSettingsRepository 的衔接（不许两套快照）

- 主题包内嵌的 `config` **就是** `ThemePackageSettingsGateway.exportCurrent()` 返回的 `ThemeExportData`（114 键，本地 `ThemePackageSettingsRepository.ets:23`）；ThemePackageManager 不定义第二套字段表。
- 保存主题 = `exportCurrent() → toSavedConfig()`（剥离资源、保留图集选择，`:1006`）；应用主题 = `manifest.config → applyAndAwait()`。
- 若 gateway 缺键，主题包与设置页会出现「同名字段不同值」；S4 用完整 config 往返把这种漂移挡在数据层。

## 无 golden 覆盖（明确声明）

| 段 | 上游行 | 为何无 golden |
|---|---|---|
| extractPackage / zip 写入 | :904-938、:1088-1121 | ZipInputStream/ZipOutputStream 是平台二进制布局；本端映射到鸿蒙 zlib，脱 UI 无法独立计算 |
| File 复制 / rename / 删除 | :390-409、:509-656、:673-681 | 文件系统副作用；需真实目录（未纳入本 case） |
| ContentResolver / OpenableColumns | :879-903 | 只保留其纯字符串段（sanitizeImportedName），SAF 查询无覆盖 |
| 图集（CoverAlbumUseCase） | :482-508、:613-656、:778-847 | 依赖图集用例与图片渲染，属 UI/产品接线面 |
| prepareForApply 的落盘 | :129-190 | 已抽成注入的 ThemeAssetSink/decodeBase64；编排顺序可读但不是本 case 断言项 |

## 复现

```
node cases/theme-package-data/run.mjs --json     # PASS 147 items
node cases/theme-package-data/run.mjs --update   # 冻结 golden.json（期望值快照，勿用 actual 冻结）
```

run.mjs 会把产品文件复制到 cases/theme-package-data/.tmp/ 并改写 import 后缀；.tmp/ 与 out/ 均不入库。

## 转写面

| 上游 | 本端 | 说明 |
|---|---|---|
| ThemeImportExport.kt parseThemeData / parseObfuscatedThemeV1 | ThemeImportExport.ets | 全量映射（76 键）；新格式走 ThemeExportDataJson |
| ThemeImportExport.kt prepareForApply / prepareLegacyJson | 同上 | 平台 IO 抽成 decodeBase64 + ThemeAssetSink（C 类替身） |
| ThemePackageManager.kt 常量 / 命名 / 路径 / 扩展名 / assetSources / toPortable·toSavedConfig / readSavedThemeFolder 的 config 段 | ThemePackageManager.ets | 纯函数；exists 以回调注入，便于脱文件系统断言 |
| ThemePackageManager.kt zip / File / SAF / 图集 | 未转写 | 见「无 golden 覆盖」，留给装配层 |
| ThemePackageManifest 等四个 @Keep data class | ThemePackageManifest.ets | 因 SavedTheme↔manifest 互引，单列文件避免循环 import；类名/字段名/JSON 键不变 |
| ThemeExportData.kt 的 GSON 面 | ThemeExportDataJson.ets | 字段逐个写（无反射）；null 省略、缺省落类默认值 |
