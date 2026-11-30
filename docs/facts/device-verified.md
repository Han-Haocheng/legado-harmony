# 设备实测：像素能力探针 A–H（ImageKit / drawing.Canvas / 字体度量 / 旋转）

树 sha：`feat/m1-integration @ c14ce90`（全 sha `c14ce9031c8e6c3817a6e05eecbb3357555f15b7`，tree `ce222c8`）｜日期：2026-12-01（探针 `00:25:15` CST）｜状态：**实测（本机模拟器，一次冷启动探针；G 为「无法判定（按设计）」）**｜来源：`.tmp-work/device-probe/dsc.log`（44 行，`DSC|BEGIN` … `DSC|END`；`.tmp-work` 已 gitignore，本页按段原样摘录）

> 本页把 `domain/reader/MangaImageCodec.ets`、`MangaPixelBuffer.ets`、`MangaTextCanvas.ets` 里「按 d.ts 推断」的条目，第一次落成**设备端真/假读数**。
> **口径**：一台模拟器、一次冷启动、一份未签名调试 HAP；不是真机，也不是多设备抽样。判据列**原样保留**探针判据，不做美化；与判据不符的现象逐条列在 §4。

## 结论（A–H，判据原样）

| 组 | 判定 | 判据（原样） | 证据 |
|---|---|---|---|
| A | 真 | `before=00000000 afterAsync=ff0000ff afterSync=ff0000ff` → `drawing.Canvas` 写入立即落盘（异步/同步读一致） | `dsc.log` 第 2–4 行 |
| A2 | 真 | `in(4,3)=00ff00ff out(0,0)=000000ff` → 局部矩形正确，排除整张刷色假象 | 第 5–6 行 |
| B | 真 | `w=5 h=3 rowBytes=20 pixelBytes=60 readDiff=0 writeDiff=0` → 无行 padding；B2 `w=1 rowBytes=4 pixelBytes=8` | 第 7–10 行 |
| C | 真 | RGBA 内存序 R,G,B,A；BGRA 只做对称往返（**语义序未单独证明**） | 第 11–14 行 |
| D | 真 | 平台接受 ARGB_8888（pixelFormat 未被改写）；rgba-red → ARGB 读回 `ffff0000`（A 在首）→ 能力层拒绝它的理由成立 | 第 15–17 行 |
| E | 真 | `jpeg92=2670 > jpeg80=1824 > jpeg65=1386`；`png=3508` 且 `pngDecode diff=0/16384`（**仅全不透明像素**） | 第 18–21 行 |
| F | 真 | `LOWvsNONE=3060` `LOWvsHIGH=3060` **`LOWvsMEDIUM=0`（逐字节相同）**；取样 `NONE=ffffff LOW=9f9f9f MEDIUM=9f9f9f HIGH=9e9e9e` | 第 22–25 行 |
| G | 无法判定（按设计） | 9 行度量读数已取（metrics/advance/ink），但「能否与 MangaTextMeasurer 对齐」需同参对照参照实现，脚本不代判 | 第 26–38 行 |
| H | 真 | block ctrl `[16,16]-[25,19]` → rot90 `[12,16]-[15,25]` → **顺时针**，落点中心左下 | 第 39–43 行 |

一次运行的总账（`DSC|END` 原文）：`A:ok,B:ok,C:ok,D:ok,E:ok,F:ok,G:ok,H:ok|elapsedMs=52` —— **探针耗时 52 ms**，八组全部执行完（G 的 `ok` 指「读数取到」，不是「判定为真」，见 §4 第 6 条）。

## 1 设备与环境

| 项 | 值 | 取证方式 |
|---|---|---|
| 设备 | `127.0.0.1:5555`（本机 OpenHarmony 模拟器） | `hdc list targets` → `127.0.0.1:5555` |
| 系统 | `emulator 7.0.0.107(SP8DEVC00E999R4P11)` | `hdc shell param get const.product.software.version` |
| API | `26` | `param get const.ohos.apiversion` |
| 机型参数 | `const.product.model=emulator`、`const.product.name=emulator`、`const.build.characteristics=default` | `param get` 同上 |
| 安装包 | `entry/build/default/outputs/default/entry-default-unsigned.hap`，65,098,306 B（`12-01 00:24` 产出） | `ls -la` |
| 安装 | **未签名 HAP 直接 `hdc install` 成功**（Lead 现场记录）；复核 `bm dump -n io.legato.kazusa` 显示 `appProvisionType=debug`、`apiCompatibleVersion=26`、`apiTargetVersion=26` | `bm dump` |
| hdc | `/usr/bin/hdc`（3.2.0f 系，随 SDK 26.0.0 提供） | `which hdc` |
| 探针源码 | `entry/src/main/ets/dev/DeviceSelfCheck.ets`（548 行，23,845 B，hilog 域 `0xD001`/tag `DSC`）；调用点 `entryability/EntryAbility.ets:31-38` 为临时调用块 | 见 §6（**未跟踪**） |
| 日志 | `.tmp-work/device-probe/dsc.log`（44 行，2,888 B） | 见 §6（**已 gitignore**） |
| 冷启动存活对照 | 同次冷启动按 `Legado` 过滤 hilog 计数 = **57** 行（`run-probe.sh` 第 27 行打印到控制台，未落盘） | Lead 现场记录 |

## 2 探针与抓取命令

探针是「冷启动含调用块的 HAP → 等 16 s → 抓 hilog 里 `DSC|` 行」：

```bash
# 工作树根 = <repo>/.dsh-ops/worktrees/m1int
DEV=127.0.0.1:5555 BUNDLE=io.legato.kazusa ABILITY=EntryAbility WAIT=16 \
  bash .tmp-work/device-probe/run-probe.sh
# 脚本等价动作：hdc shell hilog -r；aa force-stop；aa start；sleep 16；
#   hdc shell hilog -x | grep 'DSC|' > dsc.log.raw；sed 去掉 hilog 前缀 → dsc.log；
#   node .tmp-work/device-probe/postprocess.mjs dsc.log 输出判定表
```

原始 hilog 前缀示例（`dsc.log.raw` 尾行，保留时间/进程/域以便复核）：

```text
12-01 00:25:15.902 15152 15152 I A0d001/DSC: DSC|H|glyph-rot90 bbox=[15,17]-[17,31] w=3 h=15 px=45
12-01 00:25:15.902 15152 15152 I A0d001/DSC: DSC|H|VERDICT|顺时针(rotate+90=屏幕顺时针，落点=中心左下)
12-01 00:25:15.902 15152 15152 I A0d001/DSC: DSC|END|A:ok,B:ok,C:ok,D:ok,E:ok,F:ok,G:ok,H:ok|elapsedMs=52
```

时间戳 `00:25:15.902` 与 `BEGIN` 行 `ts=1796055915850`（epoch ms）一致，即本页日期 `2026-12-01 00:25:15 CST`。

## 3 逐条结论与原始输出

### 3.1 A：Canvas 写入立即落盘，异步/同步读一致

```text
DSC|A|fmt=3 alphaType=3 rowBytes=32 pixelBytes=256 w*h*4=256
DSC|A|before=00000000 afterAsync=ff0000ff afterSync=ff0000ff expectRGBA=ff0000ff
DSC|A|VERDICT|true:drawColor-立即可见
```

**结论**：`drawing.Canvas` 在 `PixelMap` 上 `drawColor` 后，`readPixelsToBuffer` 与同步读回都是 `ff0000ff`（红），`before` 为全透明 0。**「画完要等一帧才能读」的担心在模拟器上不成立**（仅覆盖 `drawColor` 路径，画字/图像未在 A 段覆盖）。

### 3.2 A2：局部矩形正确（排除整张刷色）

```text
DSC|A2|in(4,3)=00ff00ff out(0,0)=000000ff expectIn=00ff00ff out=000000ff
DSC|A2|VERDICT|true:矩形区域正确
```

**结论**：在 `(4,3)` 画绿后，该点读 `00ff00ff`、未画点 `(0,0)` 仍是 `000000ff`（黑），说明 A 段不是「整张只出现最后一次刷色」的假象。

### 3.3 B：无行 padding（rowBytes = w×4 严格成立）

```text
DSC|B|w=5 h=3 rowBytes=20 w*4=20 rowBytes*h=60 pixelBytes=60 info.stride=20
DSC|B|readBackDiff=0 writeBackDiff=0/60 back2head=fffa00ffeedb07ff expect=fffa00ffeedb07ff
DSC|B|VERDICT|roundtrip=true stridePadding=no
DSC|B2|w=1 rowBytes=4 pixelBytes=8 (应为 4 / 8)
```

**结论**：`rowBytes == w*4`（5→20、1→4），`readBackDiff=0`、`writeBackDiff=0/60` 双向一致。**`MangaPixelBuffer` 里按 `w*h*4` 解释 buffer 的前提在模拟器上成立**（不含 stride 对齐补齐）。

### 3.4 C：RGBA 内存序 R,G,B,A；BGRA 只做了对称往返

```text
DSC|C|RGBA_8888 write=11223344 read=11223344 info.pixelFormat=3 alphaType=3
DSC|C|BGRA_8888 write=11223344 read=11223344 info.pixelFormat=4 alphaType=3
DSC|C|capabilityFromPixelMap ARGB=0xffff0000 expect=0xffff0000
DSC|C|VERDICT|rgba内存序=R,G,B,A(与能力层一致)
```

**结论**：`RGBA_8888` 写 `11223344` 读回 `11223344`（R=11,G=22,B=33,A=44），与能力层 `capabilityFromPixelMap` 的 `0xffff0000`（ARGB 红）一致。`BGRA_8888` 只验了「写什么读什么」的**对称往返**：`11223344` 读回仍 `11223344`，**不能据此断言 BGRA 的平台语义字节序**（见 §4 第 3 条）。

### 3.5 D：平台接受 ARGB_8888，读回 A 在首字节

```text
DSC|D|create ARGB_8888 ok write=11223344 read=11223344 info.pixelFormat=1 (请求=1)
DSC|D|rgba-red -> ARGB_8888 read=ffff0000 info.pixelFormat=1 (RGBA序=ff0000ff / A在首=ffff0000)
DSC|D|VERDICT|A在首字节(与RGBA不同序):能力层拒绝正确
```

**结论**：`createPixelMap` 接受 `ARGB_8888`（`pixelFormat` 原样为 1，未被改写）。把 RGBA 序的「红」写进 ARGB 图，读回是 `ffff0000`——**A 在首字节**，与 RGBA 的 `ff0000ff` 不同序。因此能力层拒绝 ARGB 的**理由成立**；「平台接受 ARGB」与「能力层拒绝」不矛盾（见 §4 第 4 条）。

### 3.6 E：JPEG 质量单调；PNG 无损（仅全不透明像素）

```text
DSC|E|jpeg92=2670 jpeg80=1824 jpeg65=1386 (92>80>65=true)
DSC|E|png=3508 jpeg92-vs-raw=16%
DSC|E|pngDecode diff=0/16384 info=64x64/fmt3/alpha2
DSC|E|VERDICT|jpegQualityMonotonic=true pngLossless=true
```

**结论**：`packToData` 的 JPEG 质量**单调**：92→2,670 B > 80→1,824 B > 65→1,386 B。PNG 编码 3,508 B，解码后与原始 64×64（`fmt3`/`alpha2`）逐字节 `diff=0/16384`，且 `jpeg92` 相对原图只省 16%。**PNG 无损结论仅覆盖 alpha=255 的全不透明像素**（见 §4 第 5 条）。

### 3.7 F：缩放档位开关生效，但本机 LOW 与 MEDIUM 塌成同一档

```text
DSC|F|dims=NONE=32x32,LOW=32x32,MEDIUM=32x32,HIGH=32x32
DSC|F|diff LOWvsNONE=3060 LOWvsMEDIUM=0 LOWvsHIGH=3060 total=4096
DSC|F|sample(1,1)rgb NONE=ffffff LOW=9f9f9f MEDIUM=9f9f9f HIGH=9e9e9e
DSC|F|VERDICT|LOWneqHIGH=true NONEeqLOW=false
```

**结论**：`PixelMap.scale` 的 `AntiAliasingLevel` **开关确实生效**（`LOW` 与 `NONE`、`HIGH` 各差 3,060 / 4,096 字节），但 **`LOW` 与 `MEDIUM` 输出逐字节相同（diff=0）**，且 `LOW` 不是最近邻（`NONE` 与 `LOW` 差 3,060 字节）。取样点 `(1,1)` 的 RGB：`NONE=ffffff`、`LOW=9f9f9f`、`MEDIUM=9f9f9f`、`HIGH=9e9e9e`（见 §4 第 1、2 条）。

### 3.8 G：9 行度量读数（能否与 MangaTextMeasurer 对齐 = 无法判定，按设计）

```text
DSC|G|metrics size=16 top=-16.9 ascent=-14.85 descent=3.9 bottom=4.34 leading=0
DSC|G|size=16 text=Hello advance=38 ink=[l=1,t=-13,r=38,b=1] w=37 h=14
DSC|G|size=16 text=一 advance=16 ink=[l=0,t=-8,r=16,b=-5] w=16 h=3
DSC|G|size=16 text=测试ABC advance=63 ink=[l=0,t=-14,r=64,b=2] w=64 h=16
DSC|G|metrics size=32 top=-33.79 ascent=-29.7 descent=7.81 bottom=8.67 leading=0
DSC|G|size=32 text=Hello advance=77 ink=[l=2,t=-25,r=76,b=1] w=74 h=26
DSC|G|size=32 text=一 advance=32 ink=[l=1,t=-15,r=31,b=-11] w=30 h=4
DSC|G|size=32 text=测试ABC advance=127 ink=[l=1,t=-28,r=127,b=3] w=126 h=31
DSC|G|metrics size=48 top=-50.69 ascent=-44.54 descent=11.71 bottom=13.01 leading=0
DSC|G|size=48 text=Hello advance=112 ink=[l=4,t=-37,r=111,b=1] w=107 h=38
DSC|G|size=48 text=一 advance=48 ink=[l=2,t=-22,r=46,b=-17] w=44 h=5
DSC|G|size=48 text=测试ABC advance=190 ink=[l=1,t=-41,r=190,b=4] w=189 h=45
DSC|G|VERDICT|collected(见上行读数，取整口径需与MangaTextMeasurer对照)
```

**结论**：三档字号（16/32/48）× 三种文本（`Hello`/`一`/`测试ABC`）的 `advance` 与 `ink` 矩形都已取到；**「能否与 `MangaTextMeasurer` 对齐」需要同参对照参照实现，脚本不代判**（见 §4 第 6 条）。

### 3.9 H：rotate(+90) 是屏幕顺时针，落点中心左下

```text
DSC|H|block-ctrl bbox=[16,16]-[25,19] w=10 h=4 px=40
DSC|H|block-rot90 bbox=[12,16]-[15,25] w=4 h=10 px=40
DSC|H|glyph-ctrl(一) bbox=[17,14]-[31,16] w=15 h=3 px=45
DSC|H|glyph-rot90 bbox=[15,17]-[17,31] w=3 h=15 px=45
DSC|H|VERDICT|顺时针(rotate+90=屏幕顺时针，落点=中心左下)
```

**结论**：10×4 的块旋转后 4×10、面积 40 不变；`(x, y) → (H - 1 - y, x)` 的方向是**屏幕顺时针**，旋转后落点中心在原始中心左下（与 `MangaRegionDecoder`/旋转贴图的目标矩形口径一致）。

## 4 六条异常/未验证（原文照抄，不得改写为「正常」）

> 以下六条是**本页必须保留的负面读数**。任何汇总/引用都要带上它们；把 F 说成「档位都生效」、把 E 说成「PNG 无损已验证」、把 C 说成「BGRA 已验证」都是错误转述。

1. F：LOW 与 MEDIUM 输出逐字节相同，档位开关生效但本机 LOW/MEDIUM 塌成同一档。
2. F：NONE(最近邻) 与 LOW 差 3060 字节，LOW 不是最近邻。
3. C：BGRA_8888 只做了写读对称往返，语义字节序未单独证明。
4. D：平台接受 ARGB_8888，与能力层拒绝不矛盾（拒绝理由是 A 在首字节）。
5. E：PNG 无损只在 alpha=255 全不透明像素上验证；含半透明时未验证。
6. G：`测试ABC` ink 宽 64 > advance 63（横向溢出 1px）——读数，未与参照实现对照。

## 5 未验证清单（按依赖面）

| 项 | 状态 | 缺什么 |
|---|---|---|
| G 与 `MangaTextMeasurer` 的对齐 | 未验证 | 需要同参（字号/字体/取整口径）对照参照实现；`测试ABC` 的 1px 横向溢出就是待解释的读数 |
| 含半透明像素的 PNG 无损 | 未验证 | E 段只测 alpha=255；需构造半透明图重跑 decode 对拍 |
| BGRA_8888 的语义字节序 | 未验证 | C 段只做对称往返；需用「已知颜色 + 单通道」证明 B/G/R 的位置 |
| LOW/MEDIUM 塌档的边界 | 未验证（平台现象） | 本机两档逐字节相同；是否所有模拟器/真机都如此、是否随源图尺寸变化，未测 |
| 真机 | 未验证 | 本页全部结论来自模拟器；真机行为未测 |
| 编码字节与 Skia 逐字节一致 | 未验证 | E 只比了尺寸单调与 PNG 解码 diff，没和上游 `Bitmap.compress` 产物对比 |
| `desiredPixelFormat=RGBA_8888` 解码保证 / `desiredSize` 取整 | 未验证 | 本轮未单独跑 decode-format 断言 |
| `mimeType` 是否等于「格式」、EXIF 方向对 size 的影响 | 未验证 | 本轮未覆盖 |
| `util.Base64Helper` 运行时输出 | 未验证 | 本轮未覆盖 Base64 路径 |
| `PixelMap.scale` 与上游 `isFilterBitmap=true` 的等价 | 未验证 | F 只证明开关生效与塌档，未与参照实现同参对照 |

## 6 凭证留存状态（重要）

- 探针源码 `entry/src/main/ets/dev/DeviceSelfCheck.ets`：**未被 git 跟踪**（`git status` 显示 `?? entry/src/main/ets/dev/`），入口调用块带 `[DEVICE-SELF-CHECK]` 标记，原计划「验证完一起删」。
- 原始日志 `.tmp-work/device-probe/dsc.log`：**已被 gitignore**（`.gitignore:41 .tmp-work/`）。`dsc.log.raw`（含 hilog 前缀，4,868 B）同样在 `.tmp-work` 内。
- 结论：**本页 §3 的摘录是当前唯一入库凭证**；§2 的命令在工作区文件被删除后无法原样复算。若要长期可复算，应把 `dsc.log`（44 行）与 `DeviceSelfCheck.ets` 归档到受版本控制的位置（如 `refs/`），或把探针入口并入正式调试入口。
- 本页作者只**复核**了 `dsc.log` 与设备参数（`hdc`/`bm dump`），**未重跑探针**，未改任何代码。

## 7 复算

```bash
cd <repo>/.dsh-ops/worktrees/m1int
# 0) 前置：设备在线、装的是含 [DEVICE-SELF-CHECK] 调用块的 HAP
hdc list targets                      # 期望 127.0.0.1:5555
bash .tmp-work/device-probe/run-probe.sh   # 产出 dsc.log + 控制台判定表（需探针源码仍在工作区）
```

复算判据（三条同时成立）：`dsc.log` 从 `DSC|BEGIN` 到 `DSC|END` 连续；`END` 行八组 `ok`；`elapsedMs` 有值。**G 的 `ok` 只表示读数取到，不表示判定为真**。

## 8 相关文件

| 文件 | 关系 |
|---|---|
| `entry/src/main/ets/dev/DeviceSelfCheck.ets` | 探针本体（548 行，**未跟踪**） |
| `entry/src/main/ets/entryability/EntryAbility.ets:31-38` | 临时调用块（`[DEVICE-SELF-CHECK]`） |
| `.tmp-work/device-probe/run-probe.sh` | 冷启动 + 抓日志脚本 |
| `.tmp-work/device-probe/postprocess.mjs` | `dsc.log` → 判定表 |
| `entry/src/main/ets/domain/reader/MangaImageCodec.ets` | §4「未验证」清单已按本页结果标注已验/未验 |
| `entry/src/main/ets/domain/reader/MangaPixelBuffer.ets` | RGBA/BGRA 字节序解释；BGRA 语义仍缺（本页 §4 第 3 条） |
| `docs/known-deviations.md`「环境与工具链」 | 登记「LOW/MEDIUM 塌档」平台事实 |
---

## 书架（M2）前端面点检

树 sha：`feat/m1-integration @ 504c886`（全 sha `504c8863243e977068a4f5e3dd2d785cbdff6152`）｜日期：2026-12-01｜状态：**实测**｜设备：`127.0.0.1:5555`，`emulator 7.0.0.107(SP8DEVC00E999R4P11)`（API 26），bundle `io.legato.kazusa`｜取证方式：`hdc shell uitest dumpLayout`（组件树 + `focused`/`clickable`/`bounds`）、`keyEvent` 键盘序列、`sqlite3 -readonly`（`book_groups`）、`persistent_storage` XML（`shelfLayout`/`shelfSortCode`）；**全程不用坐标点击**（AGENTS §9 原则 4）。

> 本节是追加在「像素能力探针 A–H」页上的前端面点检记录；上文 A–H 各节原样保留、未改写。命令小抄见 `docs/facts/device-ui-cheatsheet.md`。

### 1 点检结论（真）

- 顶栏三图标 `clickable` 且 `bounds` 不重叠；分组 Tab「全部」存在；空态三段文案齐备（`text` / `detail` / `actionText`），且「导入本地书」真的拉起系统文件选择器（`ModalPage`/`UIExtensionComponent`，页签「最近 | 浏览」）。
- 搜索图标激活后 `Search` 出现；建分组后 `book_groups` 0→1、Tab 变「全部 | shfa 0」。
- 搜索 `zzqqxx` 出现「没有找到匹配的书 / 换个关键词再试」。
- `force-stop` 重启后分组仍在（`book_groups=1`）。
- 设置持久化：`shelfLayout` 1→0 跨两次重启保持（`persistent_storage` XML）。

### 2 修复前无法判定、修复后可验（真 a11y 缺陷）

| 缺陷 | 修复前（设备读数） | 修复后（设备读数） | 仓内锚点 |
|---|---|---|---|
| 顶栏「更多」不在 TAB 焦点序列 | 10 次 TAB 从未获得焦点 | 补 `focusable(true)` 后 TAB3 落到「更多」，ENTER 打开 12 项菜单 | `entry/src/main/ets/ui/main/bookshelf/BookshelfScreen.ets:268-273`（`.accessibilityText('更多操作')` + `.focusable(true)`；同段另两图标 `:252`/`:264`） |
| 排序面板 7 选项与升/降序行无 `focusable` | TAB×14 只在 `SheetPage` 容器循环；升/降序此前无可读标签 | 补 `focusable` + `accessibilityText` 后各行为可聚焦项、读屏有标签 | 同文件 `sortSheet()` `:529-589`：7 项 `ForEach(SHELF_SORT_OPTIONS)`（常量 `:36-38` = TIME/LATEST/NAME/MANUAL/DOUBLE/AUTHOR/ADDED）`.focusable(true)` `:546`、`.accessibilityText('排序 …')` `:545`；升序 `:563-564`、降序 `:580-581` |

修复提交：`ae1f8b7`（顶栏三图标 `focusable(true)`）、`504c886`（排序面板 7 选项与升/降序行补 `focusable` + `accessibilityText`）——即本页树 sha 所在提交。

**这些是真正的无障碍缺陷，不是为测试而加的钩子**：无 `focusable` 时，键盘用户与读屏用户**根本无法操作**顶栏三图标与整个排序面板；补 `.focusable(true)` + `.accessibilityText(...)` 是产品侧修复，`uitest` 点检只是把修复效果读出来。

### 3 口径纠正

设置**不落** `preferences/`（该目录始终为空），实际在 `/data/app/el2/100/base/<bundle>/haps/entry/files/persistent_storage`（XML，`PersistentStorage` 的落盘位置）；键名见 `entry/src/main/ets/pages/Index.ets:61/65`（`shelfLayout` / `shelfSortCode`）。**此前「prefs 为空 → 从未落盘」的结论作废。**

### 4 复算

按 `docs/facts/device-ui-cheatsheet.md` 的 10 条执行；复算判据三条：①`dumpLayout` 里 `focused=true` 的叶子节点随 TAB 逐次前进（第 3 次到顶栏「更多」）；②建组后 `select count(*) from book_groups` 与 Tab 文案同时变；③两次 `force-stop` 冷启动后 `persistent_storage` 中 `shelfLayout` 仍为动作后的值。

