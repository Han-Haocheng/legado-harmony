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

## 0.05 设置搜索的索引结构

- 已移植页：清单在各自屏文件末尾（`READ_SETTING_SPECS` / `THEME_SETTING_SPECS` / `OTHER_SETTING_SPECS` /
  `DOWNLOAD_CACHE_SETTING_SPECS` / `BACKUP_SETTING_SPECS` / `TRANSLATION_SETTING_SPECS` / `LAB_SETTING_SPECS`），
  搜索页通过 `search/SettingsSearchCatalog.ets` 聚合。**新增设置项只改该屏的 spec 数组**，不要再手写第二份索引。
- 未移植页：`search/PendingSpecs.ets` 的 `PENDING_BUCKETS`（10 页 / 82 项，从上游 catalog + zh 文案生成），
  该页移植时把它的 bucket 删掉、清单搬进新屏文件。
- 当前索引量：已移植页 154 项（阅读 42 / 漫画 29 / 高级 25 / 封面 18 / 下载缓存 12 / 外观 10 / 备份 9 /
  翻译 4 / 实验室 3 / 段评气泡 2）+ 未移植页 34 项（6 页：朗读、AI、章节梗概、提示词、自定义颜色、主题管理）= 188 条。
- 2026-12-03 增补「隐私」页（privateConfig/PrivateConfigScreen.ets，功能点 8 项落地 / 3 项不可用）：
  总开关、切分组验证、开书验证、启动主动验证、验证保持时长、后台宽限秒数、立即锁定、真实读写
  （AppModule.privateAccessRepository）；不可用 = 设置本地密码（无密码采集/校验接口）、
  生物识别（未接 userIAM）、上游 SearchableSetting 包装（本端按标题检索等价）。
- 跳转：已移植页 → 直接查该路由；未移植页 → `ConfigNav.openPending(title, upstreamFile)` → 占位页显示上游路径。

## 0.03 HDS 行原语重生长（#183 设置二级页重写车道，2026-12-13）

- 重写面 = ui/common/settings 四个共享行原语（API 逐参不变，33 个消费屏零改动继承）：
  `NavRow` / `DropdownRow` / `SwitchRow` 内部替换为 HdsListItemCard（@kit.UIDesignKit）+
  SuffixArrow / SuffixTextAndArrow / SuffixSwitch；旧 SettingRow 骨架路径删除
  （SettingRowBase 仅剩 InputRow 展开型行与 ColorRow 自绘尾件在用，HDS 无对应 suffix 形态，保留并登记）。
  `SliderRow` 保留 ArkUI Slider（HDS 无滑杆行卡原语，属标准组件非手拼版式）。
- 死项补齐（#183 W4-v2 任务 1 登记）：ROUTE_SETTINGS_READ / ROUTE_SETTINGS_THEME 此前无
  NavDestination 分支（点击落 UnimplementedRouteScreen）——新增 `ConfigSectionScreen`
  （ui/config/ConfigSectionScreen.ets）作主路由→设置体系桥：复位设置内部栈后直达 READ/THEME
  子页；MainNavGraph 挂两分支（接线段，设置逻辑仍在 ui/config 域）。
- 新增开关「沉浸光感导航栏顶栏」（#183 UI 设计指令 3，按 #212 壳车道约定落法）：双写
  AppShellSettings.useFloatingBottomBar（1:1 面既有字段，随设置导出/导入）+ AppStorage
  'shellImmersiveMaterial'（Index.ets persistProp 注册持久化；MainShell @StorageProp 只读，
  写入即全壳响应）。壳层消费 #212 已接，本 PR 补写侧控件 + THEME_SETTING_SPECS 增索引。
- @Preview：重生长的行原语各附一个静态预览（NavRowHDS/DropdownRowHDS/SwitchRowHDS）；
  页面级预览不落——设置页读 SettingsGateways 运行时，预览器无 AppConfigStore 装配，塞假状态
  违反「不摆假数据」口径，按 MyScreen 页级预览同判据不建。

## 0.04 二级页骨架统一（#183 车道 2，feat/secondary-page-unify，2026-12-13）

- 全仓唯一二级页模板落地：`ui/common/SecondaryPage.ets`——官方构成 = 返回钮（24vp 图标 + 48vp 热区）+ 左对齐页名（20fp Medium）+ 内容滚动插槽（8/24vp）；数值全部取官方推荐值 / HosTokens 系统令牌映射，逐项出处见该文件头。ux-design 真源：`viking://resources/huawei/ux-design/titlebar-0000001929628982.md/标题栏/组件构成/二级页标题`（二级页标题用 NavDestination 组合，返回钮 + 左对齐页名 = NavDestination 通用标题系统默认形态）+「标题栏_2more」56vp 单行高。
- 本目录 21 个文件直切（20 个子页屏 + ConfigNavScreen 内 ConfigPendingScreen 占位子页）：`SettingsPage(...)` → `SecondaryPage(...)`（import + 调用各 1 处），页内不再有外壳实现引用。替换即删除账：SettingsPage 原 PageScaffold+Scroll 壳实现（58 行版）整体删除，SettingsPage 降级为签名兼容壳（build 委托 SecondaryPage，自身零布局实现），族登记 reuse-index `secondaryPage`。
- 未迁移（登记 docs/facts/no-dup-migration.md，第二波收口后清单只许变短）：① ConfigNavScreen 设置主页 AppBar 直用（带搜索动作，属「标题栏 + 右侧动作区」形态，不在纯二级页构成内，待动作形态统一后收口）；② SettingsPage 的 9 个 ui/config 外消费屏（book/about/replace 域）；③ rss/explore/bookshelf 二级页（用户令指定第二波）。
- 可见差异（本目录 21 屏 + 域外 9 屏统一）：页名居中 → 左对齐（官方 NavDestination 通用标题默认形态）；UiTest id：未传 pageKey 的屏 `settingsPage.*` → `secondaryPage.*`（settingsSearch 等显式传参屏不变；grep 全仓 `settingsPage.` 0 引用，无断言依赖）。

## 0.05.1 移植检查清单（每张设置页开工前过一遍，踩过的坑都在这）

1. **文案位置**：先 `ls app/src/main/res/values-zh-rCN/`，别只 grep `strings.xml`——有些页的文案在**同名 xml** 里
   （漫画在 `manga_config.xml`，搜索页关键词在 `settings_search.xml`，多栏布局在 `multi_pane.xml`）。
   取不到中文时按「英文兜底 → 都不入索引」处理，**不许编**。
2. **取值表 / 常量**：下拉的 value 一律去上游查常量文件（例：`MangaScrollMode`、`MangaDoublePageMode`、
   `NavigationAnimationStyle`），不要按 label 顺序猜；上游用 `labels.indices` 的才是 0-based。
3. **可空字段**：W6 的设置模型里有 `string | null`（`defaultBookTreeUri`、`backupPath`、`ttsEngine` 等），
   直接喂给 @Prop 会编译失败，进 UI 前统一 `?? ''`。
4. **组件属性名**：`@Prop` 不能与 ArkUI `CustomComponent` 基类同名（`enabled` 已踩过 → 改名 `switchEnabled`），
   新组件上屏前对着 `.ohos-sdk/*/ets/component/common.d.ts` 自查。
5. **门禁两个都跑**：`reachability-probe` 抓不到基类属性冲突与部分类型错误，`lint-arkts`（普通构建路径）才抓得到。
6. **跨实体字段**：一页可能同时改多个设置实体（漫画页的预下载属于 ReadSettings，不是 MangaSettings），
   按上游 intent 去的 gateway 写，别顺手塞进当前页实体。
7. **有条件显示的段**：逐个抄上游 `if (...)`，条件字段本身也要取对（`isWebtoon`/`isHorizontal` 由 scrollMode 推）。

## 0.06 待补 zh 文案（不编，缺就先用英文或先不入索引）

- 漫画翻译组：`manga_translation_title`、`manga_translation_automatic_global` 在 `values-zh-rCN` 与 `values` 里都取不到可用文案，
  该组又依赖未就绪的 AI 数据层，所以**本页不渲染、也不入搜索索引**；等 AI 数据层 + 文案一起补（对应 §5 的 AI 卡）。
- 上游 catalog 另有少数条目只有资源名（`settings_search_container_background` 等）没中文：其中 3 条已在
  `values-zh-rCN/settings_search.xml` 里补齐（容器背景图 / 大容器背景图片 / 项目背景图片），其余仍未入索引，
  随所属页移植时一并补。

## 0.1 需要真机验证的交互清单（冒烟照这个测）

本端控件层为了绕开 ArkUI 特性做过 6 处适配（见 `ui/common（原 config 设置组件已删）` 文件头），下面每条都是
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
7. **深色切换**：改「深色模式」会立刻写进系统 colorMode（`MainNavigator.applyThemeMode`），而取色已全部是
   `$r('sys.color.*')` 系统令牌（dark 分区覆盖同一资源 id），所以解析结果随 colorMode 走；
   `SettingsTheme.setSystemDark` 仍保留，只服务 `AppBackground` 的背景图明暗判定。
   **「不重进页面就变色」这条需设备点检确认**（旧实现是手写色板，确实要重进）。
8. **设置搜索**：空输入显示提示语、无命中显示空态、有命中显示「N 项结果」；输入法回车/清空按钮；
   中文分词按空白切（上游同款），所以「字体」能命中、连写长串不保证命中。
9. **搜索跳转**：搜「护眼」→ 点结果进阅读界面；搜「气泡」→ 点结果进「尚未移植」占位页并显示上游文件路径；
   从占位页返回应回到搜索结果页（栈：设置根 → 搜索 → 占位）。
10. **漫画页条件段**：默认阅读方式切成「条漫」→ 出现「默认条漫留白」且缩放/宽页/双页那几行消失；
    切成「从左到右/从右到左」→ 出现「缩放起始位置」「双页模式」，双页模式选「始终」→ 出现三个双页开关；
    打开「音量键翻页」→ 出现「反转音量键」；打开「墨水屏模式」→ 出现「墨水屏阈值」且「灰度模式」自动关掉（反之亦然）；
    打开「自动离线缓存」→ 出现共用提示与两个预下载滑杆，滑杆写的是**阅读设置**的 preDownloadNum（可与阅读页互相印证）；
    「下载与缓存」→ 跳到下载缓存页并可返回。
11. **封面页**：颜色四行（白天/夜间 · 正文/阴影）显示 `#AARRGGBB` 当前值、点击只提示不崩；
    「封面规则」「默认封面」两行点击提示未移植；角标下拉四选一写入后重进页面仍是所选值。
12. **气泡页**：空状态文案可见（不显示假的气泡包行）；「强制使用软件气泡」切换后重进仍是新值；
    「模板占位符」点开/收起能看到含 `${num}`/`${color}` 字面量的说明；「手动创建」点击提示依赖未移植。

## 1. 上游 → 本端 对照表（按目录）

| 上游文件（行数） | 本端产物 | 状态 |
| --- | --- | --- |
| `ui/config/ConfigNavScreen.kt` (130) | `ConfigNavScreen.ets` + `ConfigNav.ets` | 已对齐：13 入口、顺序与标题不变；搜索入口在顶栏 |
| `ui/config/ConfigTag.kt` (11) | **已删除**（2026-12-03） | C 类替身：本端导航走 `NavDestination` 名（`ConfigRoutes`/`ConfigNav`），无字符串 tag 层。见 `docs/known-deviations.md` |
| `ui/config/readConfig/ReadConfigScreen.kt` (602) | `readConfig/ReadConfigScreen.ets` | 42/43 项，三段分组与顺序一致；gateway: `read` + `lab` |
| `ui/config/readConfig/ReadConfigViewModel.kt` (225) | `SettingsGateways.read.update` 调用点 | 逐字段 setter 对齐；transform 一律 `clone()` 后改 |
| `ui/config/otherConfig/OtherConfigScreen.kt` (295) | `otherConfig/OtherConfigScreen.ets` | 27 项，四段一致；gateway: `other` + `readAloud` + `AppConfigStore.putString(language)` |
| `ui/config/downloadCacheConfig/DownloadCacheConfigScreen.kt` (308) | `downloadCacheConfig/DownloadCacheConfigScreen.ets` | 五段 10 项 + 3 动作；gateway: `downloadCache` |
| `ui/config/translation/TranslationConfigScreen.kt` (120) | `translation/TranslationConfigScreen.ets` | 三段全对齐；gateway: `translation` |
| `ui/config/labConfig/LabConfigScreen.kt` (143) | `labConfig/LabConfigScreen.ets` | 全对齐；gateway: `lab` |
| `ui/config/themeConfig/ThemeConfigScreen.kt` (1541) | `themeConfig/ThemeConfigScreen.ets` | **卡①（界面组）已落**：深色模式/composeEngine/navigationAnimation/predictiveBack/readerSharedElement/fontScale/showStatusBar/swipeAnimation/tabletInterface/multiPane 共 10 项；主题色板与其余组待后续卡，见 §5 |
| `ui/config/themeConfig/*Sheet.kt` (6 文件 1109) | — | 未移植（背景图/标签色/图标/导航栏/上下栏） |
| `ui/config/themeManage/ThemeManageScreen.kt` (331) + `EditThemeSheet` (403) | — | 未移植 |
| `ui/config/customTheme/CustomThemeScreen.kt` (282) | — | **已移植 → 已整块删除（2026-12-01）**：入口先隐藏，随后按可达图删除（`customTheme/CustomThemeScreen.ets` 文件、`ConfigHost` 的 `CUSTOM_THEME` 分支、`ConfigRoutes.CUSTOM_THEME`、`CUSTOM_SETTING_SPECS` 全清，grep 0 命中）；`ThemeSettings` 的 12 个槽位字段保留（数据面）。理由见 §5 ⑥ |
| `ui/config/backupConfig/BackupConfigScreen.kt` (578) + `BackupRestoreOptionSheets` (70) | `backupConfig/BackupConfigScreen.ets` | **卡②（WebDav 设置段）已落**：5 个输入 + 测试连接(TODO) + 4 个开关/下拉 共 10 项；「备份与恢复」组等 W4 的 service/backup 与 SAF，见 §5 |
| `ui/config/coverConfig/CoverConfigScreen.kt` (573) | `coverConfig/CoverConfigScreen.ets` | **卡⑤ 已落**：18 项全对齐（无标题组 8 项 / 封面信息方向 / 网络书籍角标 4 选 / 白天 4 项 / 夜间 4 项）；颜色 4 项只读展示当前值（取色器未移植），封面规则与默认封面（相册）两行留占位 |
| `CoverAlbumManageScreen` (449) + `CoverAlbumSelectSheet` (164) + `CoverRuleConfigSheet` (83) | — | 未移植（相册数据层与规则引擎未接，本页对应行点击如实提示） |
| `ui/config/bubble/BubbleConfigScreen.kt` (577) + `RouteScreen` (64) + `BubblePreviewCache` (111) | `bubbleConfig/BubbleConfigScreen.ets` | **卡⑥ 部分落地（按能渲染的部分）**：说明文案 / 强制使用软件气泡开关（ReadSettings.forceSoftwareParagraphBubble，与上游 BubbleSettings 同源）/ 空状态 / 手动创建（占位）/ 模板占位符帮助；包列表、应用·编辑·导出·删除·导入、缩略图全部依赖 `BubblePackageManager`(513) 未移植 → 不渲染、不编造 |
| `ui/config/privateConfig/PrivateConfigScreen.kt` (287) + `RouteScreen` (138) | — | 未移植（`SettingsGateways.privateAccess` 已可用，密码/生物识别能力缺） |
| `ui/config/ai/AiConfigScreen.kt` (214) + `AiProviderEditScreen` (552) + `AiModelEditScreen` (259) + `prompt/AiPromptConfigScreen` (181) + `summary/AiSummaryConfigScreen` (197) | — | 未移植（5 页） |
| `ui/config/importBookConfig/ImportBookConfig.kt` (14) | — | 配置门面，非界面 |
| `feature/settings/manga/MangaConfigScreen.kt` (305) + `MangaConfigViewModel.kt` (56) | `mangaConfig/MangaConfigScreen.ets` | **卡④ 已落**：五个分组 29 项全对齐（含条件段：条漫留白 / 横屏缩放起始·双页·三个双页开关 / 反转音量键 / 墨水屏阈值 / 自动离线缓存后的预下载），灰度与墨水屏互斥、预下载走 reading gateway 都照抄；翻译组未渲染（等 AI 数据层，见 §5） |
| `feature/settings/search/SettingsSearchScreen.kt` (173) + `SettingsSearchViewModel` (62) | `search/SettingsSearchScreen.ets` + `search/SettingSpec.ets` | **卡③ 已落**：搜索框、状态行（prompt/empty/「N 项结果」）、结果行（标题/说明/path）、点进跳转；匹配与打分逐字照抄上游 `searchSettings()` |
| `feature/settings/search/SettingsSearchCatalog.kt` (245) | `search/SettingsSearchCatalog.ets` + 各屏 `XXX_SETTING_SPECS` + `search/PendingSpecs.ets` | **改结构**：上游手写 item 表，本端改成「已移植页的清单写在各自屏文件里」（新增设置项只改一处）；只有未移植页保留从上游 catalog 抄来的 PENDING_BUCKETS |
| `ui/widget/components/SplicedColumnGroup.kt` (202) | `ui/common（原 config 设置组件已删）` | 已对齐 |
| `ui/widget/components/settingItem/`：SettingItem(211) / Clickable(58) / Switch(65) / Input(135) / Slider(270) / List(123) | `ui/common（原 config 设置组件已删）` | 已对齐（差异见文件头 1-6 条） |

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
   `ThemeModeSelector` 已用「深色模式」下拉落地；**`ThemeColorSelector` 自 2026-12-01 起不再计划移植**——
   UI 已统一到系统色板，14 套预设色与纯黑在本端不可表达，设置入口已隐藏（C 类口径见
   `docs/known-deviations.md`）。
3. **主题运行时**：`ui/theme/`（MaterialExpressiveTheme / Miuix / 14 套色板 / ThemePackageManager）未移植，
   作为数据面保留（`ThemeEngine` / `ColorScheme*` 未删），**当前无 UI 消费者**；
   纯设置项中 fontScale / predictiveBack / readerSharedElement 已落，isPureBlack 已从 UI 隐藏。

拆卡进度：
① 主题组（appTheme 14 值选择器 + 主题色板 + pureBlack + 字体设置/自定义颜色/切换图标/主题管理/背景图片）→ **未做**，依赖主题色板；
② 界面组（composeEngine / navigationAnimation / fontScale / predictiveBack / readerSharedElement / showStatusBar /
swipeAnimation / tabletInterface / multiPane，另纳入同组的深色模式）→ **✅ 本次已完成**；
③ 容器与卡片外观（containerOpacity / cornerRadius / border / 背景图 / 标签色）→ 未做，依赖主题包；
④ 顶栏底栏（TopBottomBarSettingsSheet 203 行）→ 未做；
⑤ 主题管理 + 编辑主题（ThemeManageScreen 331 + EditThemeSheet 403）→ 未做；
⑥ 自定义颜色（CustomThemeScreen 282）→ **已移植、入口隐藏、随后整块删除**（2026-12-01，Lead 裁决）：
   两刀——① 先隐藏入口：「外观 › 主题」里 `appTheme == "12"` 的门、设置搜索索引同名页与条目、
   未移植占位表同名页全部移除；② 再按可达图删除：`customTheme/CustomThemeScreen.ets` 整个文件、
   `ConfigHost` 的 import 与 `route === ConfigRoutes.CUSTOM_THEME` 分支、`ConfigRoutes.CUSTOM_THEME` 常量、
   `CUSTOM_SETTING_SPECS` 导出（无消费者）一并清除；`main_pages.json` 未注册过它、无别处拼字符串引用。
   `ThemeSettings` 的 12 个槽位字段保留（数据面）。原因：槽位颜色**不参与渲染**（UI 颜色全部取系统色板
   `$r('sys.color.*')`），属 `docs/known-deviations.md`「UI 配色走系统色板」C 类替身的一部分；
另：文字动画（TextAnimationSettings，`textAnimationLevel`）与「首页与导航」（MainNavigationSettingsSheet 193）也还没搬。

### Backup（578 行 + VM 414 行 + Sheets 70 行）—— WebDav 设置段已完成，余下等 W4
✅ 已落「WebDav 设置」段：服务器地址 / 账号 / 密码（掩码）/ 子文件夹 / 设备名称（4 个输入 + 密码）、
测试 WebDav 配置（入口留着，连通性测试 TODO）、同步阅读进度、同步增强（依赖上一项，同上游 if）、
自动检查新备份、自动备份同步（both|local|webdav）。
仍未做的「备份与恢复」组（备份路径/备份/恢复/恢复忽略/备份忽略/导入旧版本/仅保留最新备份）卡在
`service/backup` 的备份恢复调度与文件枚举（W4 在改 7 个 backup 文件）+ Android SAF 目录选择。

## 0.06 设置条目接线状态总账（2026-12-14 审计，issue #278）

> 口径：**真接线** = 落 `SettingsGateways.update` / 仓储落库（AppConfigStore→DataStore）**且读侧消费点存在**（读回可断言 / 生效链闭合）；
> **假接线** = 只落库、无读侧消费点（改了没效果）；**未实现** = 无实现或显式「未移植」提示（不摆假 UI）。
> 基线：树 sha 8815d3d63d78a771df7fa5a605c2d073c06489af（origin/main @ 2026-12-14）；审计只读取证，未改代码。

### 首页目录 14 入口（ConfigNav.ets entries）

| 入口 | 状态 | 证据 |
|---|---|---|
| 阅读界面 READ | 真接线 | ReadConfigScreen 42 项全走 SettingsGateways.read.update；读侧 ReaderView.ets:327/403、ReaderPaginator.ets:218/929、ContentProcessor.ets、TxtFileAdapter.ets |
| 高级 OTHER | 真接线 | OtherConfigScreen 25 项（other 16 + readAloud 3 + language 1）；读侧 BookshelfSettings.ets:183、MangaTextTypesetter.ets:85、SearchContentRepository.ets:417 等 |
| 下载与缓存 DOWNLOAD_CACHE | 真接线 | 12 项：6 项数据面真接线（http/HttpClientFactory.ets、BookSourceCheckRepository.ets:125）+ 6 个动作显式「未移植」提示 |
| 翻译设置 TRANSLATION | 真接线 | 4 项走 translation.update；读侧 domain/usecase/TranslateChapterUseCase.ets |
| 实验室 LAB | 真接线 | LabConfigScreen 3 项走 lab.update；eInkDisplay 上游同无 UI 消费点（FeatureSettingsRepositories.kt:224/230），存读断言一致 |
| 搜索设置 SEARCH | 真接线 | SettingsSearchScreen 聚合 13 屏 spec + PendingSpecs，页面级跳转已通（行级高亮留 TODO） |
| 外观 THEME | 真接线 | 12 项走 appShell.update；fontScale/themeMode 双写即时生效（MainNavigator.ets:142/200 + HosTokens.ets:145 + EntryAbility.ets:39/42 启动回放） |
| 漫画设置 MANGA | 真接线 | MangaConfigScreen 29 项；读侧 MangaReaderModel.ets:294 from(SettingsGateways.manga.currentSettings) |
| 朗读设置 ALOUD | 真接线（hub） | MultiRoleRuleScreen hub 子页已通；朗读引擎与音色 hub 内如实标注未建 |
| 封面设置 COVER | 真接线（数据面） | CoverConfigScreen 19 项落库读回；消费点 ThemePackageSettingsRepository.ets:126 快照链 |
| 段评气泡 BUBBLE | 真接线（开关） | 开关走 read.update→forceSoftwareParagraphBubble；BubblePackageManager 已接（计数真读）；包列表行待补 |
| 备份与恢复 BACKUP | 真接线（配置面） | 9 项落库读回；读侧 help/AppWebDav.ets:292/309/350、MangaReaderDataRepository.ets:347/372 |
| AI 设置 AI | 真接线 | AiConfigScreen 族 5 屏真接 AiProfileRepository（AppModule.aiProfileRepository:1651） |
| 隐私 PRIVATE | 真接线（8/11） | PrivateConfigScreen 8 项走 privateAccessRepository；3 项显式不可用（本地密码/生物识别/SearchableSetting 包装） |

§0.06.1 高级页 25 项：真接线 18（含 readAloud 三项 ignoreAudioFocus/mediaButtonOnExit/readAloudByMediaButton）；未实现（显式提示）7：语言（AppLocaleGateway 落值+多语言未移植）、书籍保存位置（SAF）、后台保活与电池优化、直链上传规则、清除 WebView 数据、规则订阅入口（本地等价入口，上游 OtherConfigScreen 无本项）。

§0.06.2 实验室 3 项：启用实验室=真接线（同页 if 即时读回）；墨水屏显示=存读断言（上游全树无第三方消费点，状态一致非本端缺口）；导出全文页码诊断=未实现（LocalPageEstimateMetrics 未移植，计数恒 0 + 显式提示，不伪造数据）。

§0.06.3 封面 19 项：真接线 15；未实现 4（封面规则引擎、封面相册选择入口、颜色四项取色器交互[ColorPickerSheet 已接后改为真选色]、相册选择写入暂不进封面=CoverAlbumSelectSheet 未接）。

### 已知残留（本 PR 不扩 scope）

1. 朗读引擎与音色：hub 内如实标注（未移植）。
2. 测试 WebDav 连通性：AppWebDav 客户端已有（help/AppWebDav.ets），按钮仍提示未移植——接探测动作属后续卡。
3. 护眼模式弹层 / 点击区域 / 自定义翻页按键三个子表：入口保留 + 显式提示。
4. 设置搜索「滚到该行并闪一下」高亮：页面级跳转已通，行级高亮留 TODO（上游同款交互）。

### 首页目录 13 入口（ConfigNav.ets entries；#278 已重排为上游 ConfigNavScreen.kt 顺序，搜索入口只在顶栏动作）

| 入口 | 状态 | 证据 |
|---|---|---|
| 阅读界面 READ | 真接线 | ReadConfigScreen 42 项全走 SettingsGateways.read.update；读侧 ReaderView.ets:327/403、feature/reader/core/layout/ReaderPaginator.ets:218/929、help/book/ContentProcessor.ets、service/TxtFileAdapter.ets 等 |
| 高级 OTHER | 真接线 | OtherConfigScreen 25 项（other 16 + readAloud 3 + language 1）；读侧见 §0.06.1 |
| 下载与缓存 DOWNLOAD_CACHE | 真接线 | DownloadCacheConfigScreen 12 项（6 项数据面真接线 + 6 个动作显式「未移植」提示）；读侧 http/HttpClientFactory.ets（cronetEnabled/userAgent）、repository/BookSourceCheckRepository.ets:125（threadCount） |
| 翻译设置 TRANSLATION | 真接线 | TranslationConfigScreen 4 项走 translation.update；读侧 domain/usecase/TranslateChapterUseCase.ets 消费 TranslationSettings |
| 实验室 LAB | 真接线 | LabConfigScreen 3 项走 lab.update；读侧见 §0.06.2（eInkDisplay=存读断言，上游同为「无 UI 消费点」） |
| 搜索设置 SEARCH | 真接线 | SettingsSearchScreen 全仓聚合（13 屏 spec + 朗读/隐私 pending bucket），页面级跳转已通；行级高亮留 TODO |
| 外观 THEME | 真接线 | ThemeConfigScreen 12 项走 appShell.update（fontScale/themeMode 双写即时生效链）；读侧 MainNavigator.ets:142/200 + ui/theme/HosTokens.ets:145 + EntryAbility.ets:39/42 启动回放 |
| 漫画设置 MANGA | 真接线 | MangaConfigScreen 29 项（manga 20 + read 5 + 跳缓存页）；读侧 ui/book/manga/MangaReaderModel.ets:294（from(SettingsGateways.manga.currentSettings)） |
| 朗读设置 ALOUD | 真接线（hub） | MultiRoleRuleScreen hub 已通（子页：声音池/BGM/变声器/胶囊/正则规则/多角色识别）；**朗读引擎与音色 hub 内如实标注未建**（PendingSpecs 标注） |
| 封面设置 COVER | 真接线（数据面） | CoverConfigScreen 19 项落库读回断言；读侧=themeManage 域渲染消费（§0.06.3），getCover 调用侧读 |
| 段评气泡 BUBBLE | 真接线（开关） | BubbleConfigScreen 开关走 read.update→forceSoftwareParagraphBubble；包管理 BubblePackageManager 已接（计数真读）；包列表行属待补 |
| 备份与恢复 BACKUP | 真接线（配置面） | BackupConfigScreen 9 项落库读回；读侧 help/AppWebDav.ets:292/309/350、manga/MangaReaderDataRepository.ets:347/372；备份执行调度属待补（测试 WebDav 显式提示未移植） |
| AI 设置 AI | 真接线 | AiConfigScreen 族 5 屏真接 data/repository/AiProfileRepository（AppModule.aiProfileRepository:1651）；#278 起章节梗概/提示词两页搜索直达（原 PENDING 占位） |
| 隐私 PRIVATE | 真接线（8/11） | PrivateConfigScreen 8 项走 AppModule.privateAccessRepository；3 项显式不可用（本地密码无校验接口/生物识别未接 userIAM/SearchableSetting 包装按标题检索等价） |

### §0.06.1 高级页 25 项逐项

- 真接线 18：updateToVariant、updateEndpoint、autoCheckUpdateOnStart、webServiceAutoStart、autoRefresh（BookshelfSettings.ets:183 读）、defaultToRead、antiAlias（translation/MangaTextTypesetter.ets:85、reader/MangaTextCanvas.ets:436 读）、replaceEnableDefault（repository/SearchContentRepository.ets:417 读）、mediaButtonOnExit / readAloudByMediaButton（ReadAloudConfigContent.ets:153 读）/ ignoreAudioFocus（readAloud 三项）、autoClearExpired、showAddToShelfAlert、webServiceWakeLock、sourceEditMaxLine、webPort、blockSourceBrowser、processText、recordLog、recordHeapDump。
- 假接线 0。**未实现（显式提示）7**：语言（AppLocaleGateway 落值 + 界面多语言未移植提示）、书籍保存位置（SAF）、后台保活与电池优化、直链上传规则、清除 WebView 数据、测试 WebDav（在备份页）、规则订阅入口外的 Android 专属项。
- 上游对照：OtherConfigScreen.kt 四段（无标题 / main_activity / read / other_setting）+ 规则订阅入口（MainNavKey.kt:420 ROUTE_RULE_SUB）；本端分组「规则订阅」系等价入口。

### §0.06.2 实验室 3 项逐项

- 启用实验室 labEnabled：真接线（LabConfigScreen:43 写 lab.update；本页 if(this.settings.enabled) 即时读回渲染）。
- 墨水屏显示 labEInkDisplay：**存读断言**（写 lab.update:62；读回 this.settings.eInkDisplay 同页 if 渲染 hint）。上游全树 grep `labEInkDisplay` 仅 FeatureSettingsRepositories.kt:224/230 读写对 + PreferKey.kt:508，**上游同样无第三方 UI 消费点**——本端状态与上游一致，非本端缺口。
- 导出全文页码诊断：未实现（LocalPageEstimateMetrics 未移植，计数恒 0 + 显式提示，不伪造数据）。

### §0.06.3 封面 19 项逐项

- 真接线 15：loadOnlyOnWifi、useDefaultCover、showShadow、showStroke、useDefaultColor、restrictCoverRatio、infoOrientation、exploreFilterState、showName、showAuthor、showNameDark、showAuthorDark、textColor/textColorDark/shadowColor/shadowColorDark（落库读回）。
- 未实现 4（显式提示）：封面规则（CoverRuleConfigSheet 规则引擎未接）、封面相册选择入口（CoverAlbumSelectSheet 未接）、颜色四项里的「打开取色器」子交互（ColorPickerSheet 已在本仓 ui/theme 落地后改为真选色——2026-12-13 起 colorPickerOverlay 已接，见 MangaConfigScreen 同款）。
- 读侧说明：封面显示字段（showName/showAuthor 等）消费点在 themeManage 域渲染与 getCover 调用链（repository/ThemePackageSettingsRepository.ets:126 快照链），属「存了→读回→渲染消费」闭环。

### §0.06.4 接线收口（本 PR 已改，commit 4205595）

1. 章节梗概配置 / 提示词设置两页：PendingSpecs 的 PENDING bucket 移除，spec 清单移入各自屏文件（AI_SUMMARY_SETTING_SPECS / AI_PROMPT_SETTING_SPECS），SettingsSearchCatalog 注册直达路由（原跳「尚未移植」占位页 → 现直达真页，真接 AiProfileRepository 读改 DB）。
2. 首页目录重排：ConfigCatalog.entries() 由「阅读/高级/下载缓存/翻译/实验室/搜索/主题/漫画/朗读/封面/气泡/备份/AI/隐私」重排为上游 ConfigNavScreen.kt 顺序（外观/高级/阅读/漫画/朗读/封面/段评气泡/下载缓存/备份/AI/翻译/隐私/实验室），搜索入口保留顶栏动作、移出目录行；SettingsSearchCatalog.portedBuckets() 同步同序。
3. build RC=0（scripts/build.sh，BUILD SUCCESSFUL，entry-default-unsigned.hap；HVIGOR_HOME=主树 .tmp-work/.ohos-studio，工作树软链经 scripts/link-worktree.sh 重建）。

### 已知残留（本 PR 不扩 scope，登记待后续卡）

1. 朗读引擎与音色：hub 内如实标注（上游 AiTts Config 未移植）。
2. 测试 WebDav 连通性：AppWebDav 客户端已有（help/AppWebDav.ets），按钮仍提示未移植——接探测动作属后续卡。
3. 护眼模式弹层 / 点击区域 / 自定义翻页按键三个子表：入口保留 + 显式提示。
4. 设置搜索「滚到该行并闪一下」高亮：页面级跳转已通，行级高亮留 TODO（上游同款交互）。
