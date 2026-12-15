# docs/facts/reader-layout-measure-probe.md — issue #361 W0 设备探针（getParagraphs 行数 vs Text 实排行数）

- **状态**：实测（设备探针，非静态推断）
- **树 sha**：工作树 @ `c380187`（`feat/issue-361-w0-probe`，探针提交见 PR head）
- **日期**：2026-12-15 15:39:41 +08:00
- **设备**：本机模拟器 `127.0.0.1:5555`（API 26；`densityPixels=3.5`、`scaledDensity=3.5`）
- **产物**：`entry/build/default/outputs/default/entry-default-unsigned.hap`（70 448 135 B，`sha256` 前 32 位 `24f25ad9dc53368403643d40eaa36f55`）
- **原始输出**：`.tmp-work/probe-hilog-final.txt`（gitignored，tag=`LayoutProbe` 共 64 行；原文见第 5 节）
- **命令**：`bash scripts/build.sh debug` → `hdc -t 127.0.0.1:5555 uninstall io.legato.kazusa` → `hdc -t 127.0.0.1:5555 install -r <hap>` → `hdc -t 127.0.0.1:5555 shell hilog -r` → `hdc -t 127.0.0.1:5555 shell aa start -a LayoutProbeAbility -b io.legato.kazusa` → `sleep 35` → `hdc -t 127.0.0.1:5555 shell "hilog -x" | grep -a '/LayoutProbe:'`

## 结论：**A′ 可走**（全部 Δ=0）

40 组对比（5 组字符集 × 3 内容宽 + 5 组字符集 × 5 字号档位）**全部 `gp == txt`**，非零 Δ 计数 **0**；
既没有 |Δ|>1 的样本，也没有 |Δ|=1 的边界样本，因此未触发「任一段 |Δ|>1 → 升级方案 B」的判定线。

结论只覆盖本次探针的取数面（单一 `Text` 组件、`TextAlign.JUSTIFY`、字重 400、同一 fp 字号/字距、`constraintWidth` 显式 px、无容器内边距）。
未覆盖：多段合排（本仓渲染侧一段一个 `Text`）、图片块与分页块序列、字体族/自定义字体、`wordBreak`/`lineBreakStrategy` 非默认取值、真机（本结论只取模拟器）。

## ⚠️ 两条 landmine（W0 落地前必读）

1. **分页侧 `fontSizePx = textSize × densityPixels` 只在 fontScale=1 成立。** 实测 `fp2px(20)` 在字号档位 1.0/0.85/1.15/1.3 下是
   **70 / 59.5 / 80.5 / 91.0**（density=3.5），而该公式恒给 70 —— 档位 1.3 时差 **30%**。
   `display.getDefaultDisplaySync().scaledDensity` 在五个档位下**恒为 3.5**，**不能**当 fp 比例用；要拿 fp↔px 关系只能用 `UIContext.fp2px`。
2. **字距 px 模型与渲染 fp 差 20 倍。** 分页器 `letterSpacingPx = letterSpacing × fontSizePx`（`view/ReaderView.ets:1756`，默认值 = 0.1 × 70 = **7 px**），
   渲染侧 `Text.letterSpacing(0.1)` 的数字单位是 **fp**（默认值 ≈ **0.35 px**）。本次探针两侧同用 fp `0.1`（Δ=0），结论不受影响；
   W0 若落地到分页器，这个 px 模型必须先与渲染侧对齐。

读数取自 `d58e0b9` 构建的 HAP（HAP `sha256` 前 32 位 `24f25ad9dc53368403643d40eaa36f55`）。
其上仅追加了 `LayoutProbeAbility` 的 release 门控（`appProvisionType !== 'debug'` 时不加载页面并 `terminateSelf`，见 PR #372 末笔提交），
门控只决定「是否加载探针页」，不改任何测量路径，故上述读数仍代表当前探针实现。

## 0. 探针位置与用途（临时验证件，不接主路径）

| 文件 | 用途 |
|---|---|
| `entry/src/main/ets/probe/LayoutMeasureProbe.ets` | `@Entry` 探针页；5 组字符集 × 3 宽度 × 5 字号档位对拍 + 线程 + 失效探针 |
| `entry/src/main/ets/entryability/LayoutProbeAbility.ets` | 独立 UIAbility，只为零触控拉起探针页（`aa start`） |
| `entry/src/main/ets/ui/debug/`、`ui/main/`、`pages/Index` | **未改**：探针页没有任何 UI 入口，主路径不引用 |

登记：`module.json5` 增一个 ability、`main_pages.json` 增一条页面（`probe/LayoutMeasureProbe`）；两处都是启动必需项。
`docs/facts/reuse-index.json` 登记族 `readerParagraphLineMeasure`（登记时全仓唯一 `getParagraphs` 调用点即该探针；结论落地后随探针删除）。

## 1. 五组字符集 × 三内容宽（同一字号档位 scale=1.0）

| 组 | 字符数 | w=220vp（770px） | w=300vp（1050px） | w=360vp（1260px） |
|---|---|---|---|---|
| cn（纯中文） | 105 | gp=11 txt=11 Δ=0 | gp=8 txt=8 Δ=0 | gp=7 txt=7 Δ=0 |
| mixed（中英混排） | 129 | gp=10 txt=10 Δ=0 | gp=7 txt=7 Δ=0 | gp=6 txt=6 Δ=0 |
| punct（标点开头/结尾） | 104 | gp=11 txt=11 Δ=0 | gp=8 txt=8 Δ=0 | gp=7 txt=7 Δ=0 |
| longEn（超长英文单词+句子） | 296 | gp=16 txt=16 Δ=0 | gp=11 txt=11 Δ=0 | gp=9 txt=9 Δ=0 |
| emoji（含 ZWJ / 肤色修饰） | 116 | gp=9 txt=9 Δ=0 | gp=7 txt=7 Δ=0 | gp=6 txt=6 Δ=0 |

`gp` = `getUIContext().getMeasureUtils().getParagraphs(styledString, { constraintWidth: LengthMetrics.px(约束宽) })[0].getLineCount()`；
`txt` = `TextController.getLayoutManager().getLineCount()`（同一 `Text` 实排）。

## 2. (a) px↔fp 换算逐档对拍（`ApplicationContext.setFontSizeScale`）

| 字号档位 | `fp2px(20)` | `fp*density`（=20×3.5） | 比值 | 五组 Δ |
|---|---|---|---|---|
| 1.0 | 70 | 70 | 1.00 | 全 0（cn8/mixed7/punct8/longEn11/emoji7） |
| 0.85 | 59.500001668930054 | 70 | 0.85 | 全 0（7/6/7/9/6） |
| 1.15 | 80.49999833106995 | 70 | 1.15 | 全 0（9/8/9/12/8） |
| 1.3 | 90.99999666213989 | 70 | 1.30 | 全 0（10/9/10/14/9） |
| 1.0（复位） | 70 | 70 | 1.00 | 全 0（8/7/8/11/7，回到首档读数） |

**本次用的换算式**（探针两侧同源，因此 Δ 与字号档位无关）：

- `vp -> px`：`px = UIContext.vp2px(vp) = vp × densityPixels`（实测 `vp2px(1)=3.5`）
- `fp -> px`：`px = UIContext.fp2px(fp) = fp × densityPixels × fontScale`（实测 `fp2px(20)` 随档位 70/59.5/80.5/91.0）
- `Text(…).fontSize(number)` / `.letterSpacing(number)` 的数字单位是 **fp**；描写的 `StyledString` 用 `LengthMetrics.fp()` 显式声明同一 fp，`constraintWidth` 用 `LengthMetrics.px()` 显式声明 px。
⚠️ 见顶部 landmine ①（分页侧 px 换算式与 fp 的关系）。

`display.getDefaultDisplaySync().scaledDensity` 在本次五个档位下**恒为 3.5**，不随 `setFontSizeScale` 变；要取 fp 比例请用 `UIContext.fp2px`。

## 3. (b) 线程

| 调用位置 | 读数 |
|---|---|
| UI 线程 microtask（`Promise.resolve().then`） | `gp=8` 成功（无抛错） |
| UI 线程 `setTimeout` 回调 | `gp=8` 成功（无抛错） |
| taskpool 子线程（只回标识串） | `worker-alive len=105`（子线程本身可起） |
| taskpool 子线程 + 传入 `UIContext` 再调用 `getMeasureUtils()` | `threw name=TypeError msg=getMeasureUtils is not callable, getMeasureUtils is undefined` |

注：把 `UIContext` 作为 `taskpool.Task` 参数**不会**抛序列化错误，它在子线程里已退化成普通对象，只有真的去调方法时才报 `TypeError`（不是带错误码的 `BusinessError`）。
因此 `getParagraphs` 只能在 UI 线程调用；误在子线程调用会得到难以归因的 `TypeError`，建议调用方在测量入口显式断言线程。

## 4. (c) 字号档位变化后同一 `StyledString` 实例是否失效

```
invalidate before scale=1.0 cachedGp=8 freshGp=8
invalidate setFontSizeScale ok scale=1.3
invalidate after  scale=1.3 cachedGp=10 freshGp=10 txt=10 cachedFreshDelta=0
```

同一个 `StyledString` 实例在字号档位变化后重新 `getParagraphs` **自动得到新读数的行数**（cachedGp 10 = fresh 新建实例 10 = 同一 `Text` 实排 10），
即 **不需要调用方主动失效/重建 StyledString**。

## 5. 原始 hilog 行（tag=`LayoutProbe`，逐行原文）

```
12-15 15:39:48.482 31645 31645 I A00000/LayoutProbe: LayoutProbeAbility onCreate
12-15 15:39:48.585 31645 31645 I A00000/LayoutProbe: LayoutProbeAbility loadContent ok
12-15 15:39:48.594 31645 31645 I A00000/LayoutProbe: probe start groups=5 contentWVp=300
12-15 15:39:51.303 31645 31645 I A00000/LayoutProbe: pass=w=300 density=3.5 scaledDensity=3.5 fp2px(20)=70 fp*density=70 constraintPx=1050 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:39:51.304 31645 31645 I A00000/LayoutProbe: pass=w=300 group=cn len=105 gp=8 txt=8 delta=0
12-15 15:39:51.305 31645 31645 I A00000/LayoutProbe: pass=w=300 group=mixed len=129 gp=7 txt=7 delta=0
12-15 15:39:51.305 31645 31645 I A00000/LayoutProbe: pass=w=300 group=punct len=104 gp=8 txt=8 delta=0
12-15 15:39:51.306 31645 31645 I A00000/LayoutProbe: pass=w=300 group=longEn len=296 gp=11 txt=11 delta=0
12-15 15:39:51.306 31645 31645 I A00000/LayoutProbe: pass=w=300 group=emoji len=116 gp=7 txt=7 delta=0
12-15 15:39:52.008 31645 31645 I A00000/LayoutProbe: pass=w=220 density=3.5 scaledDensity=3.5 fp2px(20)=70 fp*density=70 constraintPx=770 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:39:52.009 31645 31645 I A00000/LayoutProbe: pass=w=220 group=cn len=105 gp=11 txt=11 delta=0
12-15 15:39:52.009 31645 31645 I A00000/LayoutProbe: pass=w=220 group=mixed len=129 gp=10 txt=10 delta=0
12-15 15:39:52.009 31645 31645 I A00000/LayoutProbe: pass=w=220 group=punct len=104 gp=11 txt=11 delta=0
12-15 15:39:52.009 31645 31645 I A00000/LayoutProbe: pass=w=220 group=longEn len=296 gp=16 txt=16 delta=0
12-15 15:39:52.009 31645 31645 I A00000/LayoutProbe: pass=w=220 group=emoji len=116 gp=9 txt=9 delta=0
12-15 15:39:52.712 31645 31645 I A00000/LayoutProbe: pass=w=360 density=3.5 scaledDensity=3.5 fp2px(20)=70 fp*density=70 constraintPx=1260 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:39:52.713 31645 31645 I A00000/LayoutProbe: pass=w=360 group=cn len=105 gp=7 txt=7 delta=0
12-15 15:39:52.713 31645 31645 I A00000/LayoutProbe: pass=w=360 group=mixed len=129 gp=6 txt=6 delta=0
12-15 15:39:52.714 31645 31645 I A00000/LayoutProbe: pass=w=360 group=punct len=104 gp=7 txt=7 delta=0
12-15 15:39:52.714 31645 31645 I A00000/LayoutProbe: pass=w=360 group=longEn len=296 gp=9 txt=9 delta=0
12-15 15:39:52.714 31645 31645 I A00000/LayoutProbe: pass=w=360 group=emoji len=116 gp=6 txt=6 delta=0
12-15 15:39:53.416 31645 31645 I A00000/LayoutProbe: thread=ui-microtask gp=8
12-15 15:39:53.416 31645 31645 I A00000/LayoutProbe: thread=ui-setTimeout gp=8
12-15 15:39:53.416 31645 31645 I A00000/LayoutProbe: thread=taskpool-plain result=worker-alive len=105
12-15 15:39:53.417 31645 31645 I A00000/LayoutProbe: thread=taskpool-uicontext result=getMeasureUtils threw name=TypeError msg=getMeasureUtils is not callable, getMeasureUtils is undefined
12-15 15:39:53.419 31645 31645 I A00000/LayoutProbe: setFontSizeScale ok scale=1
12-15 15:39:54.920 31645 31645 I A00000/LayoutProbe: pass=scale=1 density=3.5 scaledDensity=3.5 fp2px(20)=70 fp*density=70 constraintPx=1050 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:39:54.921 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=cn len=105 gp=8 txt=8 delta=0
12-15 15:39:54.921 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=mixed len=129 gp=7 txt=7 delta=0
12-15 15:39:54.921 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=punct len=104 gp=8 txt=8 delta=0
12-15 15:39:54.922 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=longEn len=296 gp=11 txt=11 delta=0
12-15 15:39:54.922 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=emoji len=116 gp=7 txt=7 delta=0
12-15 15:39:54.925 31645 31645 I A00000/LayoutProbe: setFontSizeScale ok scale=0.85
12-15 15:39:56.427 31645 31645 I A00000/LayoutProbe: pass=scale=0.85 density=3.5 scaledDensity=3.5 fp2px(20)=59.500001668930054 fp*density=70 constraintPx=1050 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:39:56.428 31645 31645 I A00000/LayoutProbe: pass=scale=0.85 group=cn len=105 gp=7 txt=7 delta=0
12-15 15:39:56.429 31645 31645 I A00000/LayoutProbe: pass=scale=0.85 group=mixed len=129 gp=6 txt=6 delta=0
12-15 15:39:56.429 31645 31645 I A00000/LayoutProbe: pass=scale=0.85 group=punct len=104 gp=7 txt=7 delta=0
12-15 15:39:56.429 31645 31645 I A00000/LayoutProbe: pass=scale=0.85 group=longEn len=296 gp=9 txt=9 delta=0
12-15 15:39:56.430 31645 31645 I A00000/LayoutProbe: pass=scale=0.85 group=emoji len=116 gp=6 txt=6 delta=0
12-15 15:39:56.431 31645 31645 I A00000/LayoutProbe: setFontSizeScale ok scale=1.15
12-15 15:39:57.933 31645 31645 I A00000/LayoutProbe: pass=scale=1.15 density=3.5 scaledDensity=3.5 fp2px(20)=80.49999833106995 fp*density=70 constraintPx=1050 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:39:57.934 31645 31645 I A00000/LayoutProbe: pass=scale=1.15 group=cn len=105 gp=9 txt=9 delta=0
12-15 15:39:57.935 31645 31645 I A00000/LayoutProbe: pass=scale=1.15 group=mixed len=129 gp=8 txt=8 delta=0
12-15 15:39:57.935 31645 31645 I A00000/LayoutProbe: pass=scale=1.15 group=punct len=104 gp=9 txt=9 delta=0
12-15 15:39:57.936 31645 31645 I A00000/LayoutProbe: pass=scale=1.15 group=longEn len=296 gp=12 txt=12 delta=0
12-15 15:39:57.936 31645 31645 I A00000/LayoutProbe: pass=scale=1.15 group=emoji len=116 gp=8 txt=8 delta=0
12-15 15:39:57.938 31645 31645 I A00000/LayoutProbe: setFontSizeScale ok scale=1.3
12-15 15:39:59.440 31645 31645 I A00000/LayoutProbe: pass=scale=1.3 density=3.5 scaledDensity=3.5 fp2px(20)=90.99999666213989 fp*density=70 constraintPx=1050 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:39:59.441 31645 31645 I A00000/LayoutProbe: pass=scale=1.3 group=cn len=105 gp=10 txt=10 delta=0
12-15 15:39:59.442 31645 31645 I A00000/LayoutProbe: pass=scale=1.3 group=mixed len=129 gp=9 txt=9 delta=0
12-15 15:39:59.442 31645 31645 I A00000/LayoutProbe: pass=scale=1.3 group=punct len=104 gp=10 txt=10 delta=0
12-15 15:39:59.443 31645 31645 I A00000/LayoutProbe: pass=scale=1.3 group=longEn len=296 gp=14 txt=14 delta=0
12-15 15:39:59.443 31645 31645 I A00000/LayoutProbe: pass=scale=1.3 group=emoji len=116 gp=9 txt=9 delta=0
12-15 15:39:59.445 31645 31645 I A00000/LayoutProbe: setFontSizeScale ok scale=1
12-15 15:40:00.947 31645 31645 I A00000/LayoutProbe: pass=scale=1 density=3.5 scaledDensity=3.5 fp2px(20)=70 fp*density=70 constraintPx=1050 letterSpacingFp=0.1 letterSpacingPx_readerFormula=7 lineHeightFp=24 lineHeightPx=84 paragraphSpacingPx=16.8
12-15 15:40:00.947 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=cn len=105 gp=8 txt=8 delta=0
12-15 15:40:00.948 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=mixed len=129 gp=7 txt=7 delta=0
12-15 15:40:00.949 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=punct len=104 gp=8 txt=8 delta=0
12-15 15:40:00.949 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=longEn len=296 gp=11 txt=11 delta=0
12-15 15:40:00.949 31645 31645 I A00000/LayoutProbe: pass=scale=1 group=emoji len=116 gp=7 txt=7 delta=0
12-15 15:40:00.950 31645 31645 I A00000/LayoutProbe: invalidate before scale=1.0 cachedGp=8 freshGp=8
12-15 15:40:00.951 31645 31645 I A00000/LayoutProbe: invalidate setFontSizeScale ok scale=1.3
12-15 15:40:02.454 31645 31645 I A00000/LayoutProbe: invalidate after scale=1.3 cachedGp=10 freshGp=10 txt=10 cachedFreshDelta=0
12-15 15:40:03.257 31645 31645 I A00000/LayoutProbe: probe done
```

## 6. 顺带发现（不属本卡结论，交 layout-arbiter 判定）

- ⚠️ 见顶部 landmine ②（字距 px 模型与渲染 fp 差 20 倍）。
- 探针的 `gp`/`txt` 两侧都用**同一组** fp 参数（字号 fp、字距 fp、行高 fp、段距 px），未逐参数做单变量差值；
  因此本页证明的是「同参数下行数等价」，不是「各参数单位混用也等价」。
