# 第三方平行移植仓审计：Wyf841015/legado-harmony

| 项 | 值 |
|---|---|
| 仓库 | `https://github.com/Wyf841015/legado-harmony`（用户提供的「额外信息」） |
| 克隆方式 | `git clone --depth 1 --single-branch` → `.tmp-work/external/wyf`（该目录被 `.gitignore` 忽略，**未入库**） |
| HEAD | `535f2c1a7b653ee89fee8ccd23f7a30f01b5d4fb`，提交时间 2026-12-05 19:52:51 +0800 |
| 体量 | 659 文件 / 43 MB（含 .git）；`.ets` 385 文件 / 209,620 行 |
| **许可** | **`LICENSE` 存在 = GPL-3.0**（`README.md:7` 徽章 + `entry/oh-package.json5:6` `"license": "GPL-3.0"`，另 `NOTICE.md` 列第三方署名）→ 与本仓同许可，**法律上可参照**；但本次纪律为只读参考，**不复制任何代码进本仓** |
| 上游 | `README.md:1-6` 自述：legado（gedoor）的 HarmonyOS NEXT / ArkTS 重写版，API 26；`CONVENTIONS.md:120` 指向上游 `HapeLee/legado-with-MD3` |
| 读数日期 | 2026-12-05 |
| 状态 | 目录/行数/引用 = **实测**；其构建、真机表现 = **未验证**（未跑 hvigor、未上机，本次禁做） |

**复算命令**：

```bash
W=.tmp-work/external/wyf
git -C $W rev-parse HEAD                                    # 535f2c1…
find $W -path $W/.git -prune -o -type f -print | wc -l      # 659
find $W/entry/src/main/ets -name '*.ets' | wc -l            # 385
cat $(find $W/entry/src/main/ets -name '*.ets') | wc -l     # 209620
find $W/test -type f | wc -l                                # 154
grep -rln 'golden\|fidelity' $W --include=*.md --include=*.js --include=*.py | wc -l   # 0
```

## 1 它是什么 / 进度

**同上游的平行实现**（不是资料）：同为 legado-with-MD3 的 ArkTS 移植，体量 209,620 行 `.ets`（本仓 `ui/` 一个目录就 63,818 行，全仓 `.ets` 量级相当）。

顶层结构（`ls -1`）：`AppScope/ entry/ test/ scripts/ tools/ docs/ thirdparty/ hvigor/ build-profile.json5 hvigorfile.ts oh-package.json5 LICENSE NOTICE.md README.md CONVENTIONS.md TASKS.md FEATURE-GAP-ANALYSIS.md HANDOFF*.md ×9`，另有**入库的** `bookSource_cleaned.json`（22 MB）与 `a.out`（416 B）。

`entry/src/main/ets` 一级目录（文件数 / 行数）：

| 目录 | 文件 | 行 | 对应上游 |
|---|---|---|---|
| `core/` | 88 | 22,429 | **model/**（实体）+ 部分 base/core**（`Book.ets`、`BaseBook`、`BookChapter`、`Ai*`、`SourceMatcher`） |
| `pages/` | 79 | 59,498 | ui/**（视图页，占全仓 28%） |
| `rule/` | 37 + `js/` | 27,265 + 9,812 | help/**（规则引擎、xpath/html/jsonpath/regex）+ **自研 JS 解释器** |
| `viewmodel/` | 34 | 23,498 | 控制层 VM |
| `data/` | 32 | 16,379 | data/**（dao/db/repository/cache） |
| `book/` | 7 | 11,331 | help/**（书籍处理） |
| `ui/` | 19 | 6,323 | ui/**（自建组件库） |
| `utils/` | 15 | 5,970 | utils/** |
| `service/` | 14 | 5,105 | service/** |
| `playback/` | 6 | 4,389 | 朗读/播放（无同名上游目录，属功能扩展） |
| `ai/` | 7 | 4,083 | help/**（AI 相关） |
| `backup/` | 6 | 4,023 | help/**（备份恢复） |
| `theme/` | 8 | 3,908 | ui/theme/**（自建令牌层） |
| `readaloud/` | 8 | 3,782 | 朗读（上游 `help/tts` 一类） |
| `rss/` | 4 | 2,865 | help/rss/** |
| `translate/` | 6 | 2,524 | help/translate/** |
| `net/` | 5 | 2,532 | help/http/**（含 `Semaphore.ets`） |
| `comic/` | 4 | 2,491 | 漫画（上游 `ui/book` 一类） |
| `components/` | 2 | 177 | 非组件库，只有 `HiddenWebViewHost` / `PerfOverlay` |
| `entryability/` `util/` `settings/` | 1/1/2 | 454/193/401 | app 根 + 设置 |

**关键结构差异**：它**没有** `domain/`、`help/`、`lib/` 三个上游目录名，把它们合并进 `core/`、`rule/`、`utils/` → **无法按同名文件与上游配对**，所以本仓的「结构覆盖率」口径对它不适用。

证据面：`docs/` **16 文件**（`HARMONYOS7_UI_SPEC.md` 458 行、`P4.1-reader-pagination-real-architecture.md` 126、`UI-layer-verification-limits.md`、`tech-debt.md`、`REAL_DEVICE_CHECKLIST.md`…）；`test/` **154 个 `.js`**（`run-all.js` + `*_test.js`）；`scripts/` **3 个审计脚本**（`audit_layers.py`、`audit_module.py`、`ui_spec_audit.js`）；**无 `cases/`、无 golden、无 `verify-fidelity`**（`grep -rln 'golden|fidelity' → 0`）。

## 2 与我们同类项的差异（重点）

### 2.1 UI 怎么处理：**全自建，无外部 kit**

| 面 | 它的做法（路径:行数） |
|---|---|
| 令牌层 | `theme/` 8 文件 / 3,908 行：`ColorScheme.ets:1420`、`ImmersiveMaterialConfig.ets:536`、`ThemeTokens.ets:531`、`ReaderTheme.ets:466`、`CustomThemeRegistry.ets:424`、`HmosTokens.ets:286`、`BreakpointObserver.ets:155`、`MaterialPrefs.ets:90` |
| 组件库 | `ui/` 19 文件 / 6,323 行：`DropDownMenu:570`、`AppSlider:550`、`SearchBar:517`、`NumberStepper:512`、`BottomSheet:483`、`AloudFloatBar:470`、`ListItem:371`、`SettingsListShell:358`、`SegmentedControl:342`、`ColorPicker:318`、`AppDialog:312` … |
| 是否引外部 kit | **没有**：`grep -rn 'arkui-kit|@arkui-kit' → 0` |
| 系统能力 | 全部标准 `@kit.*`：`ArkData 89`、`ArkUI 85`、`AbilityKit 47`、`CoreFileKit 38`、`BasicServicesKit 36`、`ArkTS 16`、`NetworkKit 13`、`ArkWeb 8` … |
| HMS | 仅 `@hms.ai.textToSpeech`（3 文件：`playback/TtsEngineStore.ets:225`、`readaloud/SystemTtsEngine.ets:2`、`readaloud/WavEncoder.ets:5`）—— 因为 `build-profile.json5:11` 是 `"runtimeOS": "HarmonyOS"`，**本仓是 `OpenHarmony`，这一项直接用不了** |

结论：它和我们**同病**——也造了一套 3,908 行自建令牌层（`ThemeTokens`+`HmosTokens` 双令牌，`HmosTokens.ets:28-53` 全是 `0xFF...` 字面量）。这正好印证用户「本仓 UI 自建实现是虚假实现」的判断：**平行实现各自造一套，谁也不比谁更接近上游**。

### 2.2 1:1 面怎么处理：**没有 golden，只有自写 Node 测试**

- 无 `cases/`、无 `*.golden`、无 `verify-fidelity`、无 fidelity 报告（`grep` 0 命中）。
- 等价性证据 = `test/` 154 个 `.js`：把 `.ets` 用 `ohos-typescript` 转成 CommonJS 在 Node 里跑（`test/source_matcher_test.js:14-20`：正则剥装饰器 + `ts.transpileModule`），断言是**自己写的期望值**。
- 另有 3 个 Python/JS 审计脚本做结构与 UI 规范检查。
- 所以：**它的 1:1 面是「自证」**（自写测试证明自写实现），没有与上游可 diff 的证据链。

### 2.3 native / 三方依赖：**自写 C++ 同步 HTTP + 自研 JS 解释器，不用 quickjs**

| 项 | 它 | 我们 |
|---|---|---|
| `entry/src/main/cpp` | **有**，1,504 行：`napi_init.cpp`（导出 `syncRequest`/`syncRequestBase64`）、`sync_http.cpp`、`tls_http.cpp`、`zip_reader.cpp`、`probe.cpp` | 有，**268 行**（`napi_init.cpp` + include） |
| 三方库 | `thirdparty/`：`mbedtls-3.6.2`、`material-icons` | `lib/quickjs`（`@legado/jsengine`，file: 依赖）+ `libkn.so` |
| JS 引擎 | **自研解释器** `rule/js/interp/` **9,812 行**（`JsParser.ets`、`JsInterp.ets:237`、token/节点） | QuickJS（NAPI 桥） |
| ohpm 依赖 | `entry/oh-package.json5:13` 只有 `@ohos/hypium`；`CONVENTIONS.md:133` 明写「不引入 npm/ohpm 第三方依赖（本机无 ohpm）」 | 14 条（`@cpf-kmp-cmp/compose`、`@legado/jsengine`、htmlparser2 等） |

## 3 它有、我们没有的（同上游前提下可直接对照的）

| # | 它的东西（路径:行数） | 上游对应 | 判定 |
|---|---|---|---|
| 1 | `docs/HARMONYOS7_UI_SPEC.md`（458 行，含色彩/字体/圆角/间隔/图标/沉浸光感/断点/安全区/组件规范） | 无上游对应（鸿蒙侧规范） | **可直接参考**：比我们 `docs/ui-baseline.md`（155 行）细，尤其「圆角层级正相关」「4/8 基数间隔」 |
| 2 | `docs/UI-layer-verification-limits.md`（实测 build() 体不可静态检查） | — | **可直接参考**：与我们的探针 fail-open 是同类实证 |
| 3 | `theme/ImmersiveMaterialConfig.ets`（536 行，HarmonyOS 7 沉浸光感材质） | ui/theme/** | **需改造**：我们无对应件；kit 的 `AppMaterial.ets` 117 行是同类更小实现，可三方对照 |
| 4 | `ui/NumberStepper.ets`（512）、`ui/AloudFloatBar.ets`（470） | ui/** | **可直接参考**：本仓同名件 `grep` = 0（`NumberStepper/AloudFloatBar` 均未找到） |
| 5 | `readaloud/` 8 文件 3,782 + `playback/` 6 文件 4,389（`SystemTtsEngine`、`WavEncoder`、`TtsEngineStore`） | help/tts/** | **需改造**：它依赖 `@hms.ai.textToSpeech`，我们 `runtimeOS=OpenHarmony` 用不了；但「WAV 编码 + 分句喂引擎」流程可对照 |
| 6 | `CONVENTIONS.md`（134 行，ArkTS 硬规则表 8 条） | — | **可直接参考**：与我们 `facts/arkts-rewrite-playbook.md`（27 条）互为补充 |
| 7 | `test/` 154 个 Node 测试（转译式） | — | **可直接参考**：规模大于我们 `cases/`（67 条 `case.json`） |
| 8 | `net/Semaphore.ets`（显式并发限流类） | help/http/** | **可直接参考** |
| 9 | `.compiler/`（类型检查基础设施） | — | **不可用**：未入库（`.gitignore`），克隆里没有实体 |
| 10 | `rule/js/interp/` 9,812 行自研解释器 | modules/rhino（上游用 Rhino） | **不可用（平台选择不同）**：我们已选 QuickJS，性能与兼容性不可比 |

## 4 值得抄的 3–8 条（技巧层）

1. **同步 HTTP 下沉到 NAPI**（`entry/src/main/cpp/sync_http.h:6-23` 定义 `SyncRequestOptions`；`utils/SyncHttp.ets:174` 调 `entry.syncRequest(payload)`；`rule/js/interp/HttpProvider.ets:28` 说明「用 syncRequestBase64 拿 base64 再解回字节」）。**为什么值得对照**：JS 规则引擎天然是同步语义（`java.url` 在 Rhino 里同步返回），我们在 QuickJS 侧要靠异步桥 + 等待，胶水更多；它把阻塞下沉 C++（mbedtls），ArkTS 侧一行调用。**代价**：阻塞主线程，需评估是否只在 worker 里用。
2. **测试转译入口内联、剥装饰器**（`test/source_matcher_test.js:14-20`）：`src.replace(/^\s*@\w+(\([^)]*\))?\s*$/gm, '')` + `ts.transpileModule`。**为什么好**：不必为测试单独维护一套 `.ts` 副本，改 `.ets` 即生效；我们 `cases/` 的 `.ets→.ts` 重放可借鉴这个剥装饰器正则。
3. **他们自曝并修掉测试统计 fail-open**（`test/run-all.js:6-20`）：原文记「此前 `for` 循环的判据是 `[ "$F" = "0" ] || [ -z "$R" ]`，即**输出解析不出来也算通过**，而汇总行有三种格式」。**为什么对我们有用**：这是与我们「探针无阳性对照 → 假绿」**同一类缺陷**的独立复现，可直接拿去检查 `gate-harmony-slice.mjs` 的统计解析是否也有「解析失败=通过」。
4. **ArkTS 硬规则 8 条表**（`CONVENTIONS.md:26-40`）：禁 `any/unknown` 字段、禁 `@ts-ignore`、禁裸对象字面量赋非 interface、禁 `Object.assign` 拼类型、禁 `for...in` 遍历数组、禁动态属性、禁函数重载声明、禁交叉类型。**为什么好**：全部是「编译期就会失败」的确定性清单，比我们 playbook 的 27 条变换更短更硬，适合当评审 checklist。
5. **实体：无参构造 + 字段全默认值**（`CONVENTIONS.md:60-63`；示例 `core/Book.ets:43-48`：`tocUrl: string = ''`、`origin: string = BOOK_LOCAL_TAG`）。**为什么好**：relationalStore 反序列化必须有默认值，否则运行期 undefined 崩；与我们模型层 1:1 口径可逐字段对照。
6. **写代码前先 grep API 声明文件**（`CONVENTIONS.md:94-101`：`grep -rn "函数名" .compiler/types/api/`；缺了就 `node fetch-types.js`）。**为什么值得借鉴**：它把「API 是否存在」变成可查事实；但注意**它停在声明层**——「声明存在 ≠ 运行时可用」这条仍是我们更严。
7. **UI 验证边界写成实证文档**（`docs/UI-layer-verification-limits.md:1-30`：`blankBuilderBodies()` 把 `build()` 体换成 `build() {}`，注入 3 个明显错误后输出 `0 个错误`）。**为什么值得抄**：把「我们的静态检查覆盖不到哪」写成可复现实验，比口头声明有用。
8. **显式信号量做并发限流**（`net/Semaphore.ets`；`CONVENTIONS.md:85`「并发限流用显式信号量类，不要依赖第三方」）。**为什么好**：本仓 `libkn` 侧限流若无统一入口，容易出现各写一份。

## 5 它明显不如我们的地方

| # | 问题 | 证据 |
|---|---|---|
| 1 | **1:1 面没有 golden / 等价证据**，只有自写测试 | `grep -rln 'golden|fidelity' → 0`；`test/` 154 文件全是自定期望值 |
| 2 | **目录结构破坏同名配对**：`domain/help/lib` 被合并进 `core/rule/utils` | 一级目录表（§1）无这三个名字 → 本仓结构覆盖率口径对它失效，也无法逐文件 diff 上游 |
| 3 | **仓根入库大产物**：`bookSource_cleaned.json` 22 MB、`a.out` 416 B 二进制 | `ls -lh` 实测 |
| 4 | **文档 sprawl + 双机口径互不一致**：9 份 `HANDOFF*.md` 共 3,304 行，`HANDOFF-INDEX.md:10-20` 自述「两台机器测试数口径不同，不要互相覆盖」 | 与我们的「单源 + 指针」纪律相反 |
| 5 | **UI 层几乎没有静态证据**：自认 `build()` 体不可检查，几万行 UI 只靠上机清单 | `docs/UI-layer-verification-limits.md` |
| 6 | **同样自建令牌层**（3,908 行 `theme/`，双令牌 `ThemeTokens`+`HmosTokens`，`HmosTokens.ets:28-53` 满屏 `0xFF...`） | 说明「自建 UI 基础设施」这条路两个平行实现都走歪了 |
| 7 | **无 ohpm 依赖生态**：`CONVENTIONS.md:133` 自述「本机无 ohpm，装了也验证不了」 | 我们用 14 条 file:/registry 依赖，能力面更宽 |
| 8 | 依赖 HMS（`@hms.ai.textToSpeech`）与 `runtimeOS: HarmonyOS` | 我们 `runtimeOS: OpenHarmony`；它这部分代码**在我们环境不可编译** |

## 6 结论与建议

1. **拿它做交叉验证（最高价值，零风险）**：把 `docs/UI-layer-verification-limits.md` 的「注入 3 错仍 0 error」实验与 `test/run-all.js` 的 fail-open 记录，直接对照我们 `AGENTS.md` §4.2「探针无阳性对照」与 `gate-harmony-slice.mjs` 的统计解析——两处都是「看起来绿、其实没查」的同类缺陷，独立复现有说服力。
2. **可对照移植（需改造）**：`theme/ImmersiveMaterialConfig.ets:536`、`ui/NumberStepper.ets:512`、`ui/AloudFloatBar.ets:470`、`docs/HARMONYOS7_UI_SPEC.md` 的规范条目（圆角层级/4-8 间隔/安全区）。这些是我们确实缺的件（本仓 `grep` 全 0），且不依赖 HMS。
3. **不要跟的三件事**：① 自研 JS 解释器（9,812 行）——我们已选 QuickJS，性能与兼容不可比；② HMS TTS（`@hms.ai.textToSpeech`）——我们 `runtimeOS=OpenHarmony`；③ 把上游 `domain/help/lib` 合并改名——会直接毁掉 1:1 同名配对与本仓结构覆盖率口径。

**许可与复制边界**：它 `LICENSE` = GPL-3.0，与本仓同许可；即便如此，本页只做参考记录，**未复制任何代码**。若后续要移植片段，须在 PR 正文写明来源 `文件:行` + 提交 `535f2c1`，并遵守 GPL-3.0 署名（它自己也是这么做的：`NOTICE.md`）。
