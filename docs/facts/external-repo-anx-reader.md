# 外部参考仓盘点：Anxcye/anx-reader（Flutter 电子书阅读器）

| 项 | 值 |
|---|---|
| 仓库 | https://github.com/Anxcye/anx-reader（Flutter 全平台电子书阅读器，主打 AI + 多格式；android/ios/linux/macos/windows/web/ohos 七端目录齐备） |
| 参考定位 | 与 legado 同域（书架/阅读器/设置）的成熟 Flutter 实现，供本仓 `flutter_module/`（bus 消费、M3 自主组织、B2 阅读器屏待迁）做架构与交互范式对照 |
| 克隆方式 | `git clone --depth 1` → `.tmp-work/repos/anx-reader`（`.gitignore` 忽略，未入库，全程只读） |
| 克隆 HEAD | `0c7fc1ad4551f7dbbeba6a6468f69d830957fa2a`（提交 2026-10-17T20:54:44+08:00） |
| 本仓基线 | origin/main @ `0be8d49f5ddff741914b0d8906eafe65c47e2662` |
| 读数日期 | 2026-12-16 |
| 状态 | 目录/行数/依赖/许可 = **实测**（ops_glob / ops_grep / ops_stat / gh 逐项清点）；其构建与真机表现 = **未验证**（本次禁构建、禁拉依赖） |
| 纪律 | MIT → 允许更深对照；仍不移植代码，只登记范式与架构指针 |

## 1 元数据（gh repo view 实测 2026-12-16）

| 项 | 值 |
|---|---|
| star | 9,416 |
| fork | 否（isFork=false） |
| 主语言 | Dart（Flutter） |
| 创建 | 2024-03-28 |
| 最近 push | 2026-10-17 |
| 最新 release | v1.14.0（2026-03-19）；main 分支 pubspec `version: 1.15.0+6358`（`pubspec.yaml:5`）已领先 release |
| 仓库体积 | 145,344 KB（≈142 MB） |
| 自述 | "Featuring powerful AI capabilities and supporting various e-book formats, it makes reading smarter and more focused." |

## 2 许可与兼容性

- 仓库许可 = **MIT**（`LICENSE:1-3`：`MIT License` / `Copyright (c) 2025 Anxcye`；gh `licenseInfo` = MIT License）。
- 本仓许可 = **GPL-3.0**（根 `LICENSE`，35,139 B，GNU GENERAL PUBLIC LICENSE）。
- **兼容判定**：MIT → GPL-3.0 **单向兼容**——保留原版权与许可声明的前提下，anx-reader 代码可并入 GPL-3.0 工程；GPL-3.0 侧代码不可回流 MIT。按任务口径「Apache/MIT 允许更深对照」执行，本页登记结构、依赖与桥协议细节。
- **纪律不变**：本仓外部参考纪律 = 不移植代码；本页只给范式 + `文件:行` 指针。若未来真要复用其内嵌 foliate-js（MIT），须单独立项过 3c 外部库可行性闸并保留双署名。
- **内嵌许可标注矛盾（如实登记）**：`assets/foliate-js/package.json` 写 `"license": "ISC"`，而 `assets/foliate-js/README.md:1-2` 自述 fork 自 johnfactotum/foliate-js（MIT）+ readest/foliate-js（MIT）。引用以其上游 MIT 为准，本仓不复制其代码。

## 3 规模（实测）

- `lib/` **404 个 .dart**。

| 目录 | 文件数 | 内容 |
|---|---|---|
| `page/` | 36 | 首页 5 tab（ai/bookshelf/notes/settings/statistics）+ 阅读页 + `settings_page/` 19 文件 + `book_player/` 3 文件 |
| `widgets/` | 104 | 组件（reading_page 面板 notes/progress/tts/style/toc、ai/、bookshelf/） |
| `service/` | 103 | 13 个领域子目录：ai / book_player / bookshelf / config / convert_to_epub / iap / network / notes / receive_file / search / sync / translate / tts |
| `utils/` | 51 | 含 `utils/webView/`（epub_webview + 控制器 + linux CEF 变体） |
| `providers/` | 37 | Riverpod 状态 |
| `models/` | 34 | freezed/json 模型 |
| `enums/` | 28 | 含 `page_turn_mode.dart`（simple/custom） |
| `dao/` | 8 | sqflite 数据访问 |
| `config/` | 1 | `shared_preference_provider.dart`（≥1,096 行，SharedPreferences 集中存取） |
| `constants/` + `main.dart` | 1+1 | 入口 |

三大屏 + 阅读播放器（ops_stat 实测行数 / 字节）：

| 文件 | 行 | B |
|---|---|---|
| `lib/page/reading_page.dart` | 1,067 | 38,056 |
| `lib/page/home_page/bookshelf_page.dart` | 684 | 25,892 |
| `lib/page/home_page/settings_page.dart` | 88 | 3,245 |
| `lib/page/book_player/epub_player.dart` | 1,311 | 41,256 |
| `lib/page/home_page.dart` | 322 | 11,252 |

- 阅读核心 foliate-js fork（内置 `assets/foliate-js/`）：`src/paginator.js` 1,403 行、`src/book.js` 2,583 行、`src/epubcfi.js` 345 行，`src/` 共 20 个 JS 模块；`dist/` 含 bundle.js 与 pdf-legacy.js(+worker)。
- 格式转换链 441 行（create_epub 171 + generate_toc 94 + txt/convert_from_txt 176）；本地服务 `book_player_server.dart` 193 行。
- `ohos/` 31 文件；对照本仓 `flutter_module/`（origin/main）53 文件、`lib/` 9 dart（bus/ 6 + main.dart + pages/settings_page.dart + pages/shelf_page.dart）。

## 4 结构

### 4.1 状态管理与路由
- **Riverpod 全 codegen 路线**：`pubspec.yaml:68-69` flutter_riverpod ^2.5.1 + riverpod_annotation ^2.3.5；dev 侧 riverpod_generator ^2.4.3 / riverpod_lint ^2.3.13 / freezed ^3.0.2 / build_runner。同时残留 `provider ^6.1.2`（`:23`）双栈并存。
- **无集中路由库**：pubspec 全量依赖无 go_router，main.dart 无 GoRouter 命中；页面直接实例化跳转（reading_page 直接构造 EpubPlayer / BookDetail）。

### 4.2 阅读器核心：foliate-js in WebView（非 Dart 自绘）
- 引擎 = **foliate-js fork**（`assets/foliate-js/`）：分页 `paginator.js`、定位 `epubcfi.js`、进度 `progress.js`、检索 `search.js`、TTS `tts.js`、批注层 `overlayer.js`、竖排 `fixed-layout.js`；mobi/fb2/epub/pdf/comic/dict/opds 解析全在 JS 侧。
- 承载 = flutter_inappwebview（**作者自维护 fork** @4a275c3，`pubspec.yaml:30-34`）；桌面端另走 CEF（webview_cef），按平台分流的单一入口 `lib/utils/webView/epub_webview.dart:13-16`。
- Dart 侧只做桥：`lib/page/book_player/epub_player.dart`（1,311 行）`setHandler` 注册 **15+ 个 JavaScriptHandler**（`:658` 起：onLoadEnd / onRelocated / onClick / onExternalLink…）。`onRelocated` 一次回传 `cfi / percentage / chapterTitle / chapterHref / chapterCurrentPage / chapterTotalPages / bookmark{exists,cfi} / writingMode`（`:664-710`），写入 Riverpod `currentReadingProvider` 并落库 + 存 SharedPreferences。
- 资源供给 = `lib/service/book_player/book_player_server.dart:12-45` 单例 `Server`（shelf Pipeline 起本地 HttpServer），WebView 加载 `http://127.0.0.1:${Server().port}/book/$uri`（`epub_player.dart:1285`）。

### 4.3 格式解析链
- **txt 导入即转 epub**（`service/convert_to_epub/`：txt 分章转 epub + 生成 toc，archive 打 zip），阅读端只维护一种渲染器。
- epub 走 foliate-js `epub.js`；**pdf 走 foliate-js pdf.js**（`dist/pdf-legacy.js` + worker）；mobi / fb2 / comic-book / dict / opds 亦由 foliate-js 承载（`assets/foliate-js/src/` 实测 20 模块）。
- txt 读入编码：`fast_gbk`（`pubspec.yaml:84`）+ `charset`（`:100`）；竖排蒙文 `mongol`（`:104`）。

### 4.4 OHOS 面
- `ohos/` 31 文件 = **flutter_ohos embedder 纯壳**：`EntryAbility.ets` + `pages/Index.ets`（`Index.ets:3` `import { FlutterPage } from '@ohos/flutter_ohos'`，`:17` 挂载）+ ohosTest；`ohos/entry/oh-package.json5` `dependencies: {}`——壳内无原生插件适配证据。
- 原生能力靠 **6 个 git fork 依赖**（flutter_inappwebview / flutter_tts / share_handler / staggered_reorderable / contentsize_tabbarview / flutter_heatmap_calendar）+ **4 个 vendored path 包**（`third_party/`：googleai_dart / langchain_google / webdav_client（含 301/307/308 redirect fix，`pubspec.yaml:42`）/ webview_cef）——上游不支持的端作者自 fork 适配，是 flutter_ohos 生态现状的实证。
- **带 platform channel / 原生面的依赖（OHOS 适配风险面，按包形态归列、未逐包验证）**：sqflite、sqlite3_flutter_libs、file_picker、path_provider、permission_handler、battery_plus、vibration、haptic_feedback、wakelock_plus、audio_service、audio_session、audioplayers、connectivity_plus、share_plus、device_info_plus、flutter_file_dialog、saver_gallery、window_manager、screen_retriever、url_launcher、fluttertoast、in_app_purchase(+android/storekit)、webview_cef、flutter_inappwebview、flutter_tts、share_handler。

### 4.5 其他面
- AI 是一等公民：langchain 4 包 + flutter_gemini + gpt_markdown（`pubspec.yaml:89-115`）；`service/ai/tools/` function-calling（bookshelf_lookup / bookshelf_organize——AI 直接整理书架）+ `widgets/ai/` + 首页 ai_page + 设置 ai 三页。
- 商业化：in_app_purchase 双 store + asn1lib 收据（`pubspec.yaml:97-99`）。
- l10n 成熟：intl 0.20.3 + l10n.yaml + arb（README_RU / README_tr 多语言 readme）。

## 5 值得借鉴清单（≤5）

| # | 借鉴点 | 对方证据 | 我方落点 |
|---|---|---|---|
| 1 | **foliate-js 分页引擎 + WebView 承载形态**：分页/定位/进度全在 JS 侧，Dart 只做 handler 桥，移动/桌面复用同一渲染器 | `assets/foliate-js/src/paginator.js`（1,403 行）+ `assets/foliate-js/README.md:1-2`（MIT fork）+ `lib/utils/webView/epub_webview.dart:13-16`（按平台分流单一入口） | `flutter_module` B2 阅读器屏技术选型输入：MIT 可合入（保留署名）；鸿蒙侧须先过 3c 闸（ArkWeb 承载 + flutter_ohos 下 dart:io 本地服务可用性） |
| 2 | **onRelocated 进度回传 payload 字段集**：单 handler 一次回传 cfi/percentage/chapterTitle/chapterHref/chapterCurrentPage/chapterTotalPages/bookmark{exists,cfi}/writingMode | `lib/page/book_player/epub_player.dart:658-710` | `flutter_module/lib/bus/bus_spec.dart` 设计 `reader.progress` 类事件时按此字段集对齐（bus typed registry 可直接扩展） |
| 3 | **shelf 单例本地 HttpServer 喂 WebView**：书资源统一 `127.0.0.1:<port>/book/<uri>`，渲染器与文件系统解耦 | `lib/service/book_player/book_player_server.dart:12-45` + `lib/page/book_player/epub_player.dart:1285` | B2 屏 Web 组件本地资源加载同形态（本地 http 服务或 resource scheme，二选一待 3c 判） |
| 4 | **txt 导入即转 epub 的格式收敛管线**：多格式在导入侧收敛，阅读端只维护一种渲染器 | `lib/service/convert_to_epub/txt/convert_from_txt.dart`（176 行）+ `create_epub.dart`（171 行）+ `generate_toc.dart`（94 行） | flutter 轨道导入试验屏可借；**明确不进 legado 1:1 数据面**（上游 txt 走自研分章/排版，若进产品须 deviation 登记） |
| 5 | **设置页「极薄入口 + 子页目录」组织**：首页入口 88 行只聚合，子页按域拆 19 文件 | `lib/page/home_page/settings_page.dart`（88 行）+ `lib/page/settings_page/`（19 dart：appearance/reading/ai×4/sync/translate/narrate/advanced/storege/search_engines/developer×2/subpage×4） | `flutter_module/lib/pages/settings_page.dart` 拆分时按此形态（M3 自主组织风格延续） |

## 6 明确不采纳清单

| # | 不采纳项 | 对方证据 | 理由 |
|---|---|---|---|
| 1 | Riverpod + 代码生成全套状态栈 | `pubspec.yaml:68-69` + dev riverpod_generator/riverpod_lint/freezed/build_runner | 我方 flutter 轨道走 bus 消费模型；引入即第二套状态体系，撞 §5.1「禁并行两套」；对方自己也残留 provider 双栈（`:23`），是反例 |
| 2 | langchain 全家桶 AI 直连 | `pubspec.yaml:107-115` + dependency_overrides 4 条 git fork（310fb6b3）+ `third_party/` vendored 2 包 | fork 链过深（3 path + 4 git override）；OHOS dart 网络栈适配成本高；AI 是独立领域，不进 flutter 轨道 |
| 3 | in_app_purchase 商业化面 | `pubspec.yaml:97-99,133` + `service/iap/` + `page/iap_page.dart` | Google Play Billing / StoreKit 在 OHOS 不可用；鸿蒙走 IAP Kit，整面无平移价值 |
| 4 | webview_cef + window_manager 桌面面 | `pubspec.yaml:85,120,134-137` | OHOS 无 CEF；桌面窗管形态与鸿蒙单窗形态不匹配 |
| 5 | sqflite 直连 DAO | `pubspec.yaml:20,56,72` + `lib/dao/` 8 文件 | 数据面必须 legado 1:1（Room/KMP / 鸿蒙 RDB）；`flutter_module` 只消费 bus，禁自建第二套 DAO（§5.1） |

## 复算命令（读数 2026-12-16，克隆 HEAD `0c7fc1ad`）

```bash
W=.tmp-work/repos/anx-reader
git -C $W rev-parse HEAD                                 # 0c7fc1ad4551f7dbbeba6a6468f69d830957fa2a
find $W/lib -name '*.dart' | wc -l                       # 404
wc -l $W/lib/page/reading_page.dart                      # 1067
wc -l $W/lib/page/home_page/bookshelf_page.dart          # 684
wc -l $W/lib/page/book_player/epub_player.dart           # 1311
wc -l $W/lib/page/home_page/settings_page.dart           # 88
wc -l $W/assets/foliate-js/src/paginator.js              # 1403
ls $W/assets/foliate-js/src/*.js | wc -l                 # 20
find $W/ohos -type f | wc -l                             # 31
find $W/lib/page/settings_page -name '*.dart' | wc -l    # 19
```
