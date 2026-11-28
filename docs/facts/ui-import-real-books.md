# 真书导入与阅读验收事实页（2026-11-28）

- 树 sha：`79f87475f`（`git rev-parse --short HEAD`，分支 `harmony/ohos7`）
- 日期：2026-11-28 20:20–21:05（模拟器 `127.0.0.1:5555`，API 26，屏幕约 1224×2700）
- 状态：**实测（模拟器）**；真机**未验证**
- 被测包：`bash scripts/l3-install.sh` 签名安装，unsigned HAP 62,120,124 B → signed 62,650,479 B
- 材料：Legado 备份 `backup2026-11-09.zip`(4.71 MB, 205 本)、EPUB 3,000,780 B、TXT 2,524,406 B、PDF 12,385,787 B（144 页非扫描）

## 1. 材料如何进设备（重要，影响可复算性）

`hdc` **不能**把文件放进选择器可见目录：`/storage/media/100`、`/storage/cloud/100/files/Docs/Documents`、
`/mnt/user/100/...` 全部 `Permission denied`；`getenforce=Enforcing`、无 `su`、`hdc file send` 亦 `permission denied`。
实际做法：host 起 `python3` HTTP（`0.0.0.0:8899`，响应加 `Content-Disposition: attachment`），设备浏览器
`aa start -a MainAbility -b com.huawei.hmos.browser -A ohos.want.action.viewData -U "http://10.0.2.2:8899/"`
（设备 10.0.2.15，host 10.0.2.2 可达），逐个链接「立即下载」→ 落在 `下载与接收/下载管理器`。

## 2. 导入结果（每个文件单独导一次）

| 书 | 导入后书架 | 目录 | 正文 |
|---|---|---|---|
| bach.txt（2.52 MB） | 0→1 | **共 278 章**（1 第1章(1) 阅读中 … 9） | 真实：`简介：` / `巴赫小姐的螃蟹卡农 月鸦 著` / `请问巴赫大师，您在创作《马太受难曲》时…` / `"赶稿累死了，好想喝咖啡。"` / `000·被替换的历史` |
| orange.epub（3 MB） | 1→2 | **共 0 章** | 空：`未解析到章节，请返回书架重新导入` |
| kourindou.pdf（12.39 MB） | 2→3 | **共 1334 章**（二进制按行切章） | **PDF 原始字节**：`%PDF-1.4` / `1 0 obj` / `<<` |

选择器行为：**点 1 个文件即返回并开始导入**（`已选 (0)` → 导入中书架出现 `处理中…`）；一次点多文件只导入第 1 个。
**代码侧**：`ImportService.ets` 的 `pickFiles()` 里确有 `options.maxSelectNumber = 20`（自 `33a4affe2` 起），全仓书籍导入只这一处 picker。
**新包复核（79f87475f，两轮）**：进入选择器显示 `已选 (0)`/`完成`（多选 UI），但**单击一个文件后 2 秒内 dump 已经回到应用书架**，未出现 `已选 (1)`；
第二轮单击后同样直接返回。故「代码写了 20、运行时按单选取值返回」这一现象在新包上**复现**，归因待定（见 §5 #6）。

## 3. 详情页（修复提交 79f87475f 之后复点）

| 项 | 本地导入的 TXT/PDF | 备份恢复的《全民魔女1994》 | 结论 |
|---|---|---|---|
| 格式标签 | `佚名 · TXT` / `佚名 · PDF` / `往月_ · EPUB` | `宇宙鸽 · TXT` | **已修好**（旧包全是「· 文本」） |
| 作者 | 佚名（文件名无作者，属数据缺失） | 宇宙鸽（正确） | 已修好 |
| 章节 | `—` | `—` | **仍空** |
| 来源 | `—` | `—` | **仍空** |
| 简介 | `暂无简介` | `暂无简介` | **仍空** |
| 本地文件状态 | — | `本地文件缺失` +「只剩书架记录，源文件已不在本机（备份恢复不携带书籍文件）。重新导入同一个文件即可接…」 | **三态已实现** |
| 阅读进度 | 3/278、1/1334 | `读到：第101章：策略`、834/1714 | 正常 |

### 3.1 新包复核（f4b00a7f0，2026-11-28 21:4x–21:5x）

| 项 | TXT `bach` | PDF `kourindou` | EPUB `orange` |
|---|---|---|---|
| 标题行 | `佚名 · TXT` | `佚名 · PDF` | `往月_ · EPUB` |
| 章节 | **共 278 章** | **共 1334 章** | **章节数未知** |
| 来源 | 本地书籍 | 本地书籍 | 本地书籍 |
| 简介 | 暂无简介 | 暂无简介 | 暂无简介 |

- 入口：书架 `更多`→`搜索书架`→ 点结果行第 2 个同名节点进详情；dump `.tmp-work/t2/det-txt.json`/`det-pdf.json`/`det-epub.json`，截图同名 `.jpeg`。
- 「章节」「来源」在 `f4b00a7f0` 上**不再为空**（`79f87475f` 时为 `—`，见 §3）；EPUB 的 `章节数未知` 是数据面 0 章的表现（§5 #2 未修），不是视图空值。
- 简介仍 `暂无简介`：本地导入与备份恢复都不带简介数据，属数据缺失，不是视图回归。

## 4. 备份恢复（C 段，已执行成功）

**入口更正**：不在「设置 → 备份与恢复」（那页只有 WebDav 组），在 **书架「更多」→ 备份与恢复**
（`BackupRouteScreen.ets:233/236/239`）。实测 dump：`导出备份` / `从本应用备份恢复` / `从 Android 备份恢复` 三项齐全。

执行：`书架 → 更多 → 备份与恢复 → 从 Android 备份恢复 → 选择器 → 下载管理器 → backup2026-11-09.zip`。
结果：书架从 3 本变为备份中的 205 本（可见 `全民魔女1994 834/1714`、`是，伟大魔女2077 451/541`、
`幼驯染触手…1/1`、`Tokumei Shoujo Aigis…1/1`），分组 chip 出现 `R18本地 / R18已缓存 / r18未缓存`
（bookGroup 一并恢复）。恢复完成 toast 未被 dump 捕获（瞬时）；后续补捕同样失败，尝试明细见 §6。

## 5. 缺陷与现状

| # | 现象 | 证据 | 归因域 | 优先级 | 状态 |
|---|---|---|---|---|---|
| 1 | PDF 按 TXT 解析：正文 `%PDF-1.4`，目录 1334 章 | `d-pdf2-read.json`、`d-pdf2-toc.json`、`shot-pdf2.jpeg` | 数据层（导入判格式 + `pdfUpBookInfo` 空实现） | 高 | **未修** |
| 2 | EPUB 导入 0 章，阅读页「未解析到章节」 | `d-epub3-read.json`、`d-epub3-toc.json`、`shot-epub3.jpeg` | 数据层（解析器已接入，异常被导入链吞掉，见 §4.1） | 高 | **未修**（根因已定位） |
| 3 | 详情页 `章节 — / 来源 — / 简介 暂无简介` 恒空 | `d-det-txt.json`、`d-det-pdf.json`、`d-det-epub.json`、`d-restored-detail.json` | 视图+数据（详情未取真实章节数/来源/简介） | 中 | 部分修（格式标签已好，这三项仍空） |
| 4 | 格式标签恒「文本」 | 对比 `d-txt-detail.json`（旧）与 `d-det-*.json`（新） | 视图（按后缀出标签） | 中 | **已修**（79f87475f） |
| 5 | 备份恢复入口「缺失」的说法 | 旧结论依据「设置」页；实际入口在书架更多菜单 | — | — | **结论已纠正**，功能可用 |
| 6 | 选择器单击即返回、无法多选（代码 `maxSelectNumber=20`） | `ms1.json`/`ms2.json`/`ms4.json`/`ms5.json`（§2 两轮复核） | 视图/运行时（系统 picker 交互；`selectMode` 手机形态无效、`maxSelectNumber` 只是上限，见 `facts/harmony-file-picker.md`） | 中 | **已定案：系统行为，不修**（见 `facts/harmony-file-picker.md`） |

## 6. 未验证

- **真机**（10.80.9.233）：本页全部结论来自模拟器；签名用的是 SDK 公开调试链，真机需用户 p7b。
- 恢复条数：备份内 **205 本**（§4 恢复结果 + 分组 chip 一致），未逐条计数。新包 `f4b00a7f0` 上书架管理面板表头实测 `已选 0 / 208 本`（`.tmp-work/t2/manage.json`，2026-11-28 21:39）= 205 恢复 + 3 个本地导入（§2/§3.1 的 bach.txt、orange.epub、kourindou.pdf）。
- 恢复完成 toast 原文：**未捕获**。尝试：①按入口路径复现 `书架→更多→备份与恢复`，`.tmp-work/t2/m1.jpeg` 证明 8 项菜单在屏、`.tmp-work/t2/bk.json`（21:55）已进备份页，随后触发恢复的进程被 `SIGTERM` 杀掉，没拿到 2.5 s 内截图；②`uitest dumpLayout` 结构树不含弹层节点（同类现象已在「更多」`bindMenu` 实测，toast 未单独验证）。toast 只有源码文案（`entry/src/main/ets/ui/main/routes/BackupRouteScreen.ets:124-131`），**本页不把源码文案当实测证据**。
- 复读条件：模拟器已于 2026-11-29 00:1x 停止，沙箱内重启失败（`KVM device not found` / `KVM is not available.`）；本页读数需在有 KVM 的会话里按 §7 重跑。
- 书源/替换规则等 18 MB `bookSource.json` 的恢复结果（未逐项核对）。
- EPUB/PDF 打开后的排版与翻页（EPUB 无章节、PDF 是二进制文本，均无法进一步评排版）。

## 7. 复算

```bash
bash scripts/l3-install.sh                        # 签名+安装+冷启动
node scripts/ui-assert.mjs --report .tmp-work/ui-report.json   # 五页 UI 断言
bash .tmp-work/import/multiselect.sh              # 选择器多选复核
bash .tmp-work/t2/ui.sh coldstart 5                # 详情页复核：dump/tapn/shot（f4b00a7f0 证据 .tmp-work/t2/det-*.json|jpeg）
node scripts/ui-assert.mjs --report .tmp-work/t2/ui-report.json  # 5 页回归（f4b00a7f0：PASS 5/5，tapsTotal=7）
# 证据：.tmp-work/import/{d-*.json,pick*.json,ms*.json,shot-*.jpeg,*.sh}
```

## 4.1 解析三缺陷根因（2026-11-29 只读诊断；未跑构建/门禁）

判层：三项全在**数据面**。诊断全文 `.tmp-work/t2/book-parse-diagnosis.md`（本地 scratch，不入库）。
状态：静态读码 + 上游对照，**无**运行时日志（模拟器 KVM 不可用），故标"诊断"而非"实测"。

| 缺陷 | 根因 | 关键证据 | 上游偏离 |
|---|---|---|---|
| PDF 被切成 1334 章 | 派发缺 pdf 分支，回落 TXT 解析器整块正则分章 | `ImportService.ets:234-235` 三元只有 epub/umd/txt；`:38-40` 无 pdfParser；`ImportPlatform.ets:97-98 pdfUpBookInfo` 空实现；`*Pdf*.ets` 0 命中；落点 `TxtBookParser.ets:28` | `LocalBook.kt:378-384` 显式分发；`PdfFile.kt:174-191` 按 `PAGE_SIZE=10`(:31) 分页，`:213-224` 写 upBookInfo |
| EPUB 章节数 0 | **不是"解析器未接入"**（本节旧定性有误）：toc/nav/ncx 入口存在且非空壳，但 `EpubBookParser.parseChapters` 无 try/catch，异常直传导入链 catch 后 `return []` | 解析入口 `EpubBookParser.ets:143-150/187-194`、`EpubBookAssembler.ets:374-416/526-548`；吞异常点 `ImportService.ets:247-249`；候选抛出点 `EpubBookParser.ets:410/419/442`、`:175-177`、`EpubFile.ets:63/66` | 上游 `EpubFile.kt:266-292` 失败时写 `intro="书籍导入异常"`；鸿蒙 `ImportPlatform.ets:92-93 epubUpBookInfo` 为空箭头 |
| 简介恒「暂无简介」 | 展示侧正常，缺**写点**：EPUB/PDF 无 intro 写入（TXT 有） | 映射齐全 `LegacyColumnMap.ets:60`、`BookRepositoryImpl.ets:260`；空值渲染 `BookInfoScreen.ets:619`；TXT 唯一写点 `TextFile.ets:269-271` | `EpubFile.kt:283-290` 从 `metadata.descriptions[0]` 写 intro（本仓 EPUB 偏离上游）；PDF 无简介与上游一致（`PdfFile.kt:213-224`） |

修复面（最小）：
1. 新增 `service/PdfBookParser.ets`（1:1 `PdfFile.kt:136-153/174-191`；页数→章数属可脱离渲染的纯计算，可产 golden）+ 改 `ImportService.ets:38-40/234` 派发 + 实现 `ImportPlatform.ets:97`。
2. `EpubBookParser.ets:143-150` 加 catch 并写回 `book.intro`；实现 `ImportPlatform.ets:92-93`；`ImportService.ets:247` 日志区分「异常 vs 真空目录」。不需新 case，但要一次带 hilog 的复现钉死唯一 throw。
3. EPUB intro 统一挂 `epubUpBookInfo`，避免与 `enrichEpubInfo` 重复解析。

未确认：`orange.epub` 具体抛出点（需设备 hilog）；`kourindou.pdf` 封面回填是否可见；mobi 同族空实现。
