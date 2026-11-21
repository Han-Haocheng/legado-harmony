# 设置体系移植清单（W2）

上游根：`app/src/main/java/io/legado/app/ui/config/` + `feature/settings/`
本端根：`harmony/entry/src/main/ets/ui/config/`

## 0. 状态

- 移植前鸿蒙端只有 `view/SettingsSheet.ets`（半模态面板，塞的是阅读渲染参数，对应上游 Config 而非本目录）。
- 本目录是**整屏设置页**：主页 + 子页跳转，与上游「一屏 13 个入口 + 每入口一个子页」同构。
- 读写已**全部切到 W6 的 `help/config` 冻结接口**（2026-11-21）：
  读 `SettingsGateways.<x>.currentSettings`，写 `SettingsGateways.<x>.update(cur => { const next = cur.clone(); ... })`。
  之前的临时门面 `ui/config/settings/ConfigBridge.ets` + `SettingsModels.ets` **已删除**，
  `ui/config/` 内不再有任何设置持久化实现。
- 装配已打通（2026-11-21，别人接的，本域只消费）：
  `data/dao/AppConfigStoreDao.ets` 的 `AppConfigStoreDao` 现继承 `ConfigPrefStore`（W4 实现端口），
  `entryability/AppConfigBootstrap.ets` 启动时 `await AppConfigStore.init(new AppConfigStoreDaoImpl(context))`（W1 接），
  `pages/Index.ets` + `ui/main/routes/SettingsRouteScreen.ets` 已把设置整屏接进导航（W1）。
  `ConfigHost` 仍保留未初始化守卫（`AppConfigStore.initialized === false` → 提示页），只是兜底，正常路径走不到。

## 0.1 需要真机验证的交互清单（冒烟照这个测）

本端控件层为了绕开 ArkUI 特性做过 6 处适配（见 `components/SettingItems.ets` 文件头），下面每条都是
「编译能过但运行时行为未经真机确认」的项，按优先级排：

1. **开关行不双触发**：`SwitchSettingItem` 把「点标题区切换」挂在左侧文本列、`Toggle` 自己处理点开关。
   测：点标题、点空白、点开关本体，各点一次只能切换一次（不能弹回）。
2. **下拉菜单（bindMenu）**：`DropdownSettingItem`。测：每行都能弹出菜单、选中后右值立刻变、再点别处能收起；
   重点看阅读界面（6 个下拉）、外观（4 个）、备份（1 个）里条目多的一行（多栏布局 4 项、深色模式 3 项）。
3. **滑杆提交时机**：`SliderSettingItem` 在 `SliderChangeMode.End` 提交。测：拖动过程中不写盘、松手写一次；
   拖动时右值实时变；重进页面读回的是松手后的值。
4. **输入行（行内展开替上游弹窗）**：`InputSettingItem`。测：展开→改→确定写入并收起；取消不写；
   WebDAV 密码行是否掩码、掩码下能否正常输入。
5. **条件显示**：实验室「墨水屏」只在启用实验室后出现；外观「同步增强」只在同步阅读进度开启后出现；
   阅读界面「亮度条位置」只在"显示亮度调节控件=竖排"时出现；翻译「AI 设置」段只在 provider=应用 AI 接口时出现。
6. **返回栈**：设置根页返回=关整屏；子页返回=回根页；系统返回手势与顶栏返回键行为一致（`ConfigNav.back()`）。
7. **深色切换**：改「深色模式」后 `ConfigHost` 的 `SettingsTheme.setDark` 只在进入设置时取一次（不做实时换肤），
   预期是重进设置页才变色；若要求实时变色，需要主题体系接进来，见 §5。

## 1. 上游 → 本端 对照表（按目录）

| 上游文件（行数） | 本端产物 | 状态 |
| --- | --- | --- |
| `ui/config/ConfigNavScreen.kt` (130) | `ConfigNavScreen.ets` + `ConfigNav.ets` | 已对齐：13 入口、顺序与标题不变；搜索入口在顶栏 |
| `ui/config/ConfigTag.kt` (11) | `ConfigTag.ets` | 常量逐字一致 |
| `ui/config/readConfig/ReadConfigScreen.kt` (602) | `readConfig/ReadConfigScreen.ets` | 42/43 项，三段分组与顺序一致；gateway: `read` + `lab` |
| `ui/config/readConfig/ReadConfigViewModel.kt` (225) | `SettingsGateways.read.update` 调用点 | 逐字段 setter 对齐；transform 一律 `clone()` 后改 |
| `ui/config/otherConfig/OtherConfigScreen.kt` (295) | `otherConfig/OtherConfigScreen.ets` | 27 项，四段一致；gateway: `other` + `readAloud` + `AppConfigStore.putString(language)` |
| `ui/config/downloadCacheConfig/DownloadCacheConfigScreen.kt` (308) | `downloadCacheConfig/DownloadCacheConfigScreen.ets` | 五段 10 项 + 3 动作；gateway: `downloadCache` |
| `ui/config/translation/TranslationConfigScreen.kt` (120) | `translation/TranslationConfigScreen.ets` | 三段全对齐；gateway: `translation` |
| `ui/config/labConfig/LabConfigScreen.kt` (143) | `labConfig/LabConfigScreen.ets` | 全对齐；gateway: `lab` |
| `ui/config/themeConfig/ThemeConfigScreen.kt` (1541) | `themeConfig/ThemeConfigScreen.ets` | **卡①（界面组）已落**：深色模式/composeEngine/navigationAnimation/predictiveBack/readerSharedElement/fontScale/showStatusBar/swipeAnimation/tabletInterface/multiPane 共 10 项；主题色板与其余组待后续卡，见 §5 |
| `ui/config/themeConfig/*Sheet.kt` (6 文件 1109) | — | 未移植（背景图/标签色/图标/导航栏/上下栏） |
| `ui/config/themeManage/ThemeManageScreen.kt` (331) + `EditThemeSheet` (403) | — | 未移植 |
| `ui/config/customTheme/CustomThemeScreen.kt` (282) | — | 未移植 |
| `ui/config/backupConfig/BackupConfigScreen.kt` (578) + `BackupRestoreOptionSheets` (70) | `backupConfig/BackupConfigScreen.ets` | **卡②（WebDav 设置段）已落**：5 个输入 + 测试连接(TODO) + 4 个开关/下拉 共 10 项；「备份与恢复」组等 W4 的 service/backup 与 SAF，见 §5 |
| `ui/config/coverConfig/CoverConfigScreen.kt` (410) + `CoverAlbumManageScreen` (449) + `CoverAlbumSelectSheet` (164) + `CoverRuleConfigSheet` (83) | — | 未移植（`SettingsGateways.cover` 已可用） |
| `ui/config/bubble/BubbleConfigScreen.kt` (577) + `RouteScreen` (64) + `BubblePreviewCache` (111) | — | 未移植（依赖 help/config/BubblePackageManager） |
| `ui/config/privateConfig/PrivateConfigScreen.kt` (287) + `RouteScreen` (138) | — | 未移植（`SettingsGateways.privateAccess` 已可用，密码/生物识别能力缺） |
| `ui/config/ai/AiConfigScreen.kt` (214) + `AiProviderEditScreen` (552) + `AiModelEditScreen` (259) + `prompt/AiPromptConfigScreen` (181) + `summary/AiSummaryConfigScreen` (197) | — | 未移植（5 页） |
| `ui/config/importBookConfig/ImportBookConfig.kt` (14) | — | 配置门面，非界面 |
| `ui/config/readMangaConfig/ReadMangaConfig.kt` (39) / `feature/settings/manga/MangaConfigScreen.kt` (305) | — | 未移植（`SettingsGateways.manga` 已可用） |
| `feature/settings/search/SettingsSearchScreen.kt` (173) + `SettingsSearchCatalog` (245) + `SearchableSettingsList` (130) | — | 未移植（搜设置页） |
| `ui/widget/components/SplicedColumnGroup.kt` (202) | `components/SettingItems.ets` | 已对齐 |
| `ui/widget/components/settingItem/`：SettingItem(211) / Clickable(58) / Switch(65) / Input(135) / Slider(270) / List(123) | `components/SettingItems.ets` | 已对齐（差异见文件头 1-6 条） |

## 2. 设置读写约定（W6 接口）

```ts
// 读
const settings: ReadSettings = SettingsGateways.read.currentSettings;
// 写：上游 data class 不可变 —— 必须 clone 后改，不能原地改传入对象
SettingsGateways.read.update((current: ReadSettings): ReadSettings => {
  const next: ReadSettings = current.clone();
  next.screenOrientation = value;
  return next;
});
```

- 字段名/类型/默认值以 `help/config/settings/*.ets` 为准（W6 由 `verify/gen-settings.mjs` 从上游生成，勿手改）。
- 键名常量在 `constant/PreferKey.ets`；本目录只在语言一项直接用 `PreferKey.language` + `AppConfigStore.putString`
  （上游走 `AppLocaleGateway`，鸿蒙端还没有该 gateway）。
- 上游页面里读 `LabSettings.eyeProtection` 的地方（阅读界面「护眼模式」右值）走 `SettingsGateways.lab`。

## 3. 未移植依赖（界面保留入口，动作处 TODO 并如实提示，不伪造结果）

| 入口 | 上游依赖 | 现状 |
| --- | --- | --- |
| 实验室 / 导出全文页码诊断 | `ui/book/read/pageestimate/LocalPageEstimateMetrics` + ACTION_SEND | 计数恒 0，点击提示未移植 |
| 下载与缓存 / 封面·漫画缓存大小与清理 | 封面/漫画缓存目录与 MB 统计 | 显示 0.0 MB，点击提示未移植 |
| 下载与缓存 / 清理缓存、压缩数据库、缓存维护 | `BookCacheCleanupGateway`、`DatabaseMaintenanceGateway`、维护页 | 二次确认后提示未移植 |
| 高级 / 语言 | `AppLocaleGateway`（改语言要重建界面） | 只写 `language` 键，界面语言不变 |
| 高级 / 书籍保存位置 | SAF 目录选择（`defaultBookTreeUri`） | 显示当前值，点击提示未移植 |
| 高级 / 后台保活与电池优化 | Android 电池优化白名单 | 状态恒"未开启" |
| 高级 / 直链上传规则、清除 WebView 数据 | `DirectLinkUploadBottomSheet`、内置浏览器 | 点击提示未移植 |
| 阅读界面 / 护眼模式 | 护眼计划弹层（eyeProtection* 4 键） | 显示已启用/已禁用，点击提示未移植 |
| 阅读界面 / 点击区域设置、自定义翻页按键 | `ClickActionSheet`、`PageKeySheet` | 点击提示未移植 |
| 阅读界面 / 亮度条位置描述 | `R.string.settings_search_brightness_condition` | 简体文案未取到，暂缺（不编造） |

## 4. 验证

```bash
node tools/arkts-port/cli/reachability-probe.ts --project harmony \
  --sdk .ohos-sdk/linux --hvigor .ohos-tools/node_modules
```

最近一次（gateway 迁移后）：全量可达 368+ 模块，**`ui/config/**` 0 条 ArkTS 错误**；
全项目其余错误均在别的域（help/audio、service/audio、data/entities 等在写中的文件），未跑 assembleHap。

## 5. 剩余大页拆卡建议

### ThemeConfig（1541 行 + 6 个 Sheet 1109 行）—— ② 界面组已完成，余下按 ①③④⑤⑥ 继续
已落的 ② 界面组只依赖选项表，取值表已提取（`theme_mode_v` = 0|1|2、`composeEngine_value` =
material|miuix|mochi、`NavigationAnimationStyle` = default|miuix|scale、`tabletInterface_value` =
auto|always|landscape|off、`multi_pane_layout_values` = auto|landscape|always|off）。
剩下的组仍卡在三样尚未存在的东西上，硬做会写出**错的存储值**：

1. **主题枚举与选项表**：`appTheme` 是 `AppThemeMode` 的 14 个值（Dynamic/GR/Lemon/WH/Elink/Sora/August/
   Carlotta/Koharu/Yuuka/Phoebe/Mujika/Custom/Transparent，存 "0".."13"），页面按 `theme.useMiuixMonet` 与
   `state.showEInkTheme` 过滤「"4" 墨水屏」；`R.array.theme_mode_v / composeEngine_value /
   navigation_animation_value` 的取值表还没提取。
2. **两个自定义选择器**：`ThemeModeSelector`（3 段）与 `ThemeColorSelector`（14 色块网格，取色依赖主题色板）。
3. **主题运行时**：`ui/theme/`（MaterialExpressiveTheme / Miuix / 14 套色板 / ThemePackageManager）未移植，
   色块与实时预览无数据源；纯设置项（isPureBlack/fontScale/predictiveBack/readerSharedElement）可以先落。

拆卡进度：
① 主题组（appTheme 14 值选择器 + 主题色板 + pureBlack + 字体设置/自定义颜色/切换图标/主题管理/背景图片）→ **未做**，依赖主题色板；
② 界面组（composeEngine / navigationAnimation / fontScale / predictiveBack / readerSharedElement / showStatusBar /
swipeAnimation / tabletInterface / multiPane，另纳入同组的深色模式）→ **✅ 本次已完成**；
③ 容器与卡片外观（containerOpacity / cornerRadius / border / 背景图 / 标签色）→ 未做，依赖主题包；
④ 顶栏底栏（TopBottomBarSettingsSheet 203 行）→ 未做；
⑤ 主题管理 + 编辑主题（ThemeManageScreen 331 + EditThemeSheet 403）→ 未做；
⑥ 自定义颜色（CustomThemeScreen 282）→ 未做；
另：文字动画（TextAnimationSettings，`textAnimationLevel`）与「首页与导航」（MainNavigationSettingsSheet 193）也还没搬。

### Backup（578 行 + VM 414 行 + Sheets 70 行）—— WebDav 设置段已完成，余下等 W4
✅ 已落「WebDav 设置」段：服务器地址 / 账号 / 密码（掩码）/ 子文件夹 / 设备名称（4 个输入 + 密码）、
测试 WebDav 配置（入口留着，连通性测试 TODO）、同步阅读进度、同步增强（依赖上一项，同上游 if）、
自动检查新备份、自动备份同步（both|local|webdav）。
仍未做的「备份与恢复」组（备份路径/备份/恢复/恢复忽略/备份忽略/导入旧版本/仅保留最新备份）卡在
`service/backup` 的备份恢复调度与文件枚举（W4 在改 7 个 backup 文件）+ Android SAF 目录选择。
