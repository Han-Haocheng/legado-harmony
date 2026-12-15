# PDF 链路证据页（导入分章 · 页数/页位图 · 封面缺口）

树 sha：`b1156398fef8594277764cfff59720dfc3498431`（`origin/main`，2026-12-15T16:26 +08:00 取回后即本工作树 HEAD）｜工作树/分支：`.worktrees/issue-348-pdf-evidence` / `docs/issue-348-pdf-evidence`（issue #348）｜日期：2026-12-15｜状态：**静态链 = 实测**；**设备侧 = 未验证**（§4）｜依据：`AGENTS.md` §6（证据页带树 sha / 日期 / 状态 / 命令 / 数字）

## 0. 边界（先读）

本页只回答一件事：**PDF 链在本端「平台替身」这一层走到了哪一步、证据在哪**。

- **离线可判部分**（分章算式 / 页号归一 / 空值契约）**不在本页复述**：真源是 `cases/pdf-pixel-chain/README.md` 的「判据结果」与「证据边界」两节（指针，数字不复制）。
- **平台 API 面**（真页数 / 页位图字节）**无 golden**：两侧都是平台 API（上游 Android `PdfRenderer`，本端 `@kit.PDFKit`），没有可对拍 oracle。本页给它静态链证据（§2）与设备侧状态（§4）。
- 本页**不是**「上游语义」的证据：`pdfService` 是本端**平台替身**，替身可证 / 失效范围登记在 `docs/known-deviations.md`「产品树」节 PDF 行。

## 1. 接线（本树逐跳，行号按本页树 sha）

| 跳 | 文件:行 | 事实 |
|---|---|---|
| 导入判格式 | `service/ImportService.ets:294` | `Book.isPdf(book) ? this.pdfParser`（PDF 不再回落 TXT 行切分；同文件 `:292-293` 注释记 #270 前的旧缺陷「设备上 PDF 显示 1334 章」） |
| 阅读页装配 | `di/AppModule.ets:1132-1137` | `isPdf` 最优先分支 → `AppModule.pdfParser`（`:757` 构造 `new PdfBookParser()`） |
| 平台替身注入 | `service/localBook/import/ImportPlatform.ets:109` | `pdfUpBookInfo: (book) => PdfBookParser.upBookInfo(book)`（说明注释 `:99-108`） |
| 数据面 | `service/PdfBookParser.ets:118-128` / `:135-157` | `pageCount(uri)` → `PdfPageCount.pageCountFromPath`；`readImageBytes` → `PdfPageCount.pageBytesFromPath` |
| 平台 API 面 | `service/PdfPageCount.ets:25`（import）/ `:36-67` / `:74-118` | `pdfService` 出口：`import { pdfService } from '@kit.PDFKit'`；`loadDocument → PARSE_SUCCESS → getPageCount`；`getPage(index).getPagePixelMap() → ImagePacker packToData(image/jpeg, quality 90)` |

命令（cwd = 仓根）：

```bash
grep -n "isPdf" entry/src/main/ets/di/AppModule.ets entry/src/main/ets/service/ImportService.ets   # → AppModule :1132-1133、ImportService :292-294
grep -rn "pdfService" entry/src/main/ets/service/PdfPageCount.ets                                 # → :25 import、:36-67 页数、:74-118 页字节
grep -n "upBookCover" entry/src/main/ets/service/PdfBookParser.ets                                 # → :19/:107/:161 注释，0 处调用（缺口见 §5）
```

## 2. 静态证据：@kit.PDFKit 链

**SDK 布局与产品编译配置（本机实测 2026-12-15）**

```bash
ls -d /opt/deveco-sdk/openharmony-sdk/26.0.0/ets   # → 存在（OpenHarmony 基线）
ls -d /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets    # → 存在（@kit.PDFKit 只在这棵 hms 树）
grep -nE "compileSdkVersion|runtimeOS" build-profile.json5   # → :6 compileSdkVersion "26.0.1"；:9 runtimeOS "HarmonyOS"
```

**kit 出口与 sha256（两枚，2026-12-15）**

| 文件 | sha256 |
|---|---|
| `/opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/kits/@kit.PDFKit.d.ts` | `4798aa65455f75800408994a04e16c16a81090453a96e52643790cf0a8ca0ce6` |
| `/opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/api/@hms.officeservice.pdfservice.d.ts` | `3f65d10fea377fc1196ad614eb43a3d7f0edd0e9d47b6b254edca4447afb0d09` |

`@kit.PDFKit.d.ts`（全文 11 行）：`@since 5.0.0(12)`（:7）；`import pdfService from '@hms.officeservice.pdfservice'`（:9）；`export { pdfService, pdfViewManager, PdfView }`（:11）。

被消费的 API（`@hms.officeservice.pdfservice.d.ts`，26.0.1；原文照抄）：

| 符号 | 行 | 读到的原文 / 签名 |
|---|---|---|
| `declare namespace pdfService` | :29 | 带 `@syscap SystemCapability.OfficeService.PDFService.Core`（:21 / :25）与 `@since 5.0.0(12)`（:27） |
| `export class PdfDocument` | :647 | 构造 `constructor()`（:655）；类注释带 `@stagemodelonly`（:644） |
| `loadDocument` 单轮约束 | :657-659 | 「Repeated **loadDocument** calls are not supported. Before any subsequent call, you must use **releaseDocument** to release the loaded document.」 |
| `loadDocument(path, password?, onProgress?)` | :670 | 同步返回 `ParseResult` |
| `releaseDocument()` | :678 | `void` |
| `getPagePixelMap()` | :2527 | 返回 `image.PixelMap` |
| `export enum ParseResult` | :3109 | `PARSE_SUCCESS = 0`（:3117） |

> 行号注：`#270` 的 PR 正文引的是同一文件在 **26.0.0** 的行号（`:657-678`）；本机 SDK 现为 **26.0.1**，上表是本页 26.0.1 的实测行号（契约仍在 `:657-659`，`releaseDocument` 在 `:678`）。

**编译期证据（「SDK 声明存在」→「本工程真能编译这条链」）**

```bash
DEVECO_SDK_HOME=/opt/deveco-sdk bash scripts/build.sh     # stdout 落本树 .tmp-work/build-348c.log
echo "rc=$?"                                              # → rc=0
grep -c ERROR .tmp-work/build-348c.log                    # → 0
grep -nE "BUILD SUCCESSFUL|tasks in total" .tmp-work/build-348c.log   # → BUILD SUCCESSFUL in 7 s 892 ms ；41 tasks in total: 20 executed, 21 up-to-date
```

- 产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`（70 681 958 B）；副本 `out/legado-3.26.68-main-b115639.hap`（同 70 681 958 B）。
- 日志内 `ArkTS:WARN` 计数 **3473**，全部为 WARN；判据只认 **ERROR 行 = 0**。
- 本次 `.ets` 变更（`PdfPageCount.ets` / `ImportPlatform.ets` 注释）**之后**才跑的构建，故 ArkTS 编译任务确实重跑（不是缓存绿）。
- 工具链：`/opt/deveco-sdk/cmdline-tools/hvigor/hvigor/package.json` = **6.26.22**（`scripts/build.sh` 优先用它并设 `DEVECO_SDK_HOME`）；旧链路 `.ohos-tools/node_modules/@ohos/hvigor` = 6.26.9（任务书给定其 `compileSdkVersion` 不兼容为**假红**，本轮未复测）。

- 校订（2026-12-15，合并后复跑）：把 `origin/main`（`19f9ee1`，PR #383 已并入）合进本分支后，又在合并树上跑一次 —— **rc=0 / ERROR 0 / `BUILD SUCCESSFUL in 13 s 774 ms`**（日志 `.tmp-work/build-348d.log`）。§2 主读数仍是 `b1156398` 那一跑；合并只带进 main 的 WebDAV 面（#383），PDF 链文件未变。

**静态证据只到「编译期可解析 + 打包成功」**：运行期能否加载 PDFService 不由它证明（§4）。

## 3. 离线面复跑（指针）

```bash
apk2hap case --case pdf-pixel-chain --stage golden --refs refs --json   # → pass=true（golden 阶段 exit 0）
apk2hap case --case pdf-pixel-chain --refs refs --json                  # → pass=true（5 阶段 prepare/golden/freeze/replay/fidelity 全 PASS，fail=0）
node scripts/gate-harmony-slice.mjs --case pdf-pixel-chain --json       # → pass=true（fail=0、skip=0）
```

- 复跑顺序的坑：该 case 是 `"mode": "stages"`，`prepare.mjs:24` 断言 `out/case/pdf-pixel-chain/golden/golden.json` 存在；**首次必须先跑 `--stage golden`**，否则 `--stage all` 的第一步就 exit 2。
- **项数 / 场景数 / 证据边界（含「未覆盖（必须设备定论）」四条）以 `cases/pdf-pixel-chain/README.md` 为准，本页不复制。**

## 4. 设备侧：**未验证**（显式标注）

**结论：本卡未做设备 / 模拟器点测**（`implementer` 口径下装机与点检归 device 角色），且**仓内至今没有 PDF 链路的设备读数**。

「读数见 PR 正文」是**空指针**，取证如下：

- `#270` 的 PR **#274**（merged 2026-12-14T04:29:19Z，merge sha `adf90263f0a14ccf70eea61340576c1548d3956a`）正文「VM 断言读数（ADJTEST 样本）」段自述：VM 锁 `.tmp-work/vm-lock.mtx` 被占（`impl-f267`），**读数在锁释放后补录**；该段只给预期值（PDF 章节数 = ceil(26/10) = 3、hilog `PDF pdfService 真页数: … pages=26`），**无任何实测读数**。
- 本轮实测（2026-12-15）：
  - `ls /mnt/d/Project/legado-harmony/.tmp-work/adjtest/` → **不存在**
  - `ls .worktrees/issue-348-pdf-evidence/.tmp-work/adjtest/` → **不存在**
  - `ls /mnt/d/Project/legado-harmony/.tmp-work/vm-lock.mtx` → **不存在**
- 设备能力旁证（**不是** PDF 打开读数，不可当验收）：`docs/facts/harmony-book-ref-review.md` §6.1（2026-12-03，树 `feat/facts-harmony-ref @ f2a9b1f`）记设备 `hidumper -ls` / `syscap.json` 未见 Reader/PDF 能力；该页自标口径「设备未声明该能力」≠「已确认库缺失」。
- 同型空指针（**本卡未改**，写域限 PDF）：`docs/known-deviations.md`「产品树」节本地漫画路由门行（本地 CBZ 那条）也写「读数见 #270 PR 正文」。

**待补的最小设备读数（未做，留给 device 角色 / 后续卡）**：ADJTEST 前缀 PDF → 导入后章节数 = ceil(真页数/10)，hilog `PDF pdfService 真页数: <path> pages=N`（`PdfPageCount.ets:53`）+ 阅读器首页非空白（页图字节来自 `getPagePixelMap`）。

## 5. 未转写 / 缺口

| 缺口 | 位置 | 登记 |
|---|---|---|
| PDF 封面（上游 `upBookCover(:193-211)` 渲染第 0 页写 `coverUrl`）**未转写** | `PdfBookParser.ets:19` / `:107` / `:161`（3 处注释自述、**0 处调用**）；`upBookInfo(:100-111)` 只做真页数判定 + 书名回填 | `docs/known-deviations.md`「PDF 封面缺口（issue #348）」节（2026-12-15 新增） |
| kit 的内嵌 `PdfView` / `pdfViewManager`（`@kit.PDFKit.d.ts:11` 的出口）未接入 | `PdfPageCount.ets:25` 只 import `pdfService` | #270 卡片 ③④ 的后续卡；本页不主张已实现 |
| `getImage`（上游按页缓存 Bitmap）未转写 | — | `docs/known-deviations.md`「产品树」节 PDF 行「失效范围」 |

## 6. 复现命令（cwd = 仓根）

```bash
# 1) SDK / 工具链静态证据
sha256sum /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/kits/@kit.PDFKit.d.ts \
          /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/api/@hms.officeservice.pdfservice.d.ts
node -e 'console.log(require("/opt/deveco-sdk/cmdline-tools/hvigor/hvigor/package.json").version)'
grep -nE "compileSdkVersion|runtimeOS" build-profile.json5

# 2) 编译期链（先改过 .ets 再跑，确保 ArkTS 真编译）
DEVECO_SDK_HOME=/opt/deveco-sdk bash scripts/build.sh; echo "rc=$?"
grep -c ERROR .tmp-work/build-348c.log

# 3) 离线 case（stages 模式：先 golden 再 all）
apk2hap case --case pdf-pixel-chain --stage golden --refs refs --json
apk2hap case --case pdf-pixel-chain --refs refs --json
node scripts/gate-harmony-slice.mjs --case pdf-pixel-chain --json

# 4) 设备侧状态（当前为空）
ls /mnt/d/Project/legado-harmony/.tmp-work/adjtest/
gh api repos/Han-Haocheng/legado-harmony/pulls/274 --jq .body
```

## 7. 未验证项（显式清单）

1. `pdfService` 运行期可用性（设备 / 模拟器能否 `loadDocument` 成功）；
2. 真页数读数与页位图字节读数；
3. 阅读器首页非空白；
4. `loadDocument` / `releaseDocument` 单轮收敛的**运行时**行为（本页只有 SDK 文档契约 + 代码结构）；
5. 加密 PDF → `ParseResult` 非 `PARSE_SUCCESS` → `-1` 错误路径的设备行为；
6. 封面回填链（本卡只登记缺口，未实现）。
