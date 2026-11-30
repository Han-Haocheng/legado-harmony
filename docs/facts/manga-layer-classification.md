# manga/translation 剩余 27 件的三层分类（A 纯计算 / B 像素绘制 / C 混合）

树 sha：`feat/m1-integration @ abd5114`｜日期：2026-11-30｜状态：**实测（分类 + 行数，未编译未接入）**｜来源：上游 `data/repository/manga/translation/*.kt`（43 件）+ `docs/arkts-three-layer-spec.md`

## 结论

1. **剩余 27 件 / 5,821 行**（已落 16 件，43 − 16 = 27）。此前「28 件 / 5,870 行」是 `43 − 15` 的算术失误，已更正。
2. **A 类 8 件 / 1,992 行**是数据面确定剩余；**B 类 11 件 / 1,501 行**按三层划分归前端面（待重设计，按功能点点检），**不计入未翻译**；**C 类 8 件 / 2,328 行**拆纯算进数据面、像素归前端面。
3. 因此 manga/translation 的**数据面真实剩余 = 1,992 行（定数）+ C 类纯算子集（待逐件拆，量级 2,000–2,300 行）**；B 类 1,501 行不得计入「数据面缺口」。
4. B 类**不落签名占位**（Lead 裁定 2026-11-30）：占位会虚高结构覆盖率、把 Android 绘制模型提前钉死、并制造「看着有实际不能用」的债。

## 进展（滚动更新，最新在上）

| 日期 | 落地件 | 结果 |
|---|---|---|
| 2026-11-30 | `MangaBackgroundGroups`(85) | **A 类完成**：`mangaBackgroundGroups`（inset −2 接触判定／组内 ≤8／并集 ≤1M 面积／合并后排序）＋ `MangaBackgroundContacts`（缝检测/BFS 距离≤5/12 轮加权混合）；14 项不变量 0 失败 |
| 2026-11-30 | `MangaInpaintPixels`(51) | **C 类**：纯算三件（targetSize／pixelsFromResized／compositeInpainting）已实现，20 项不变量 0 失败；`mangaInpaintInput` 的 PixelMap 缩放+读像素留 TODO |
| 2026-11-30 | `MangaAiResponseRecovery`(48) | **契约占位（TODO）**：整段依赖 kotlinx JsonElement 树形读取与宽容降级，按 `MangaAiTypesetting.ets` 同裁决留 TODO + 依赖清单 + 13 条上游行为抄录；A 类可直翻件由 8 降为 7 件 / 1,944 行 |

## 判据（可复算）

按 `docs/arkts-three-layer-spec.md` §2 的 Q1–Q3 与 2026-11-28 二次修订（只有两面：数据面 1:1 / 前端面重设计）：

- **A 纯计算**：无 `Bitmap`/`Canvas`/`Paint`/`getPixels` 依赖，或只有类型引用，函数体是几何/分组/排序/编解码/阈值判定 → 数据面 1:1 + 不变量 oracle。
- **B 需像素绘制或平台 IO**：调用 `Bitmap` 读写、`Canvas`/`Paint` 绘制、`BitmapFactory` 编解码、或 Android 平台存储（`Context`/`AtomicFile`）→ 前端面用鸿蒙组件/能力实现，不逐行翻、不产 golden、不落签名。
- **C 混合**：算法在但入参要像素 → 纯算部分抽成独立函数翻（数据面），取像素部分留端口（前端面）。
- 信号统计口径：`px` = 命中 `Bitmap|getPixels|setPixels|Canvas|Paint|drawBitmap|android.graphics` 的行数；`composer` = 命中 `MangaPageComposer` 的行数；`json` = 命中 `kotlinx.serialization|parseToJsonElement` 的行数。

## 计数

| 类 | 件数 | 行数 | 归属 | 计入「数据面剩余」 |
|---|---|---|---|---|
| A 纯计算 | 8 | 1,992 | 数据面 | 是（全额） |
| B 像素/绘制/平台 | 11 | 1,501 | 前端面 | 否 |
| C 混合 | 8 | 2,328 | 数据面（纯算）+ 前端面（像素） | 只计纯算子集 |
| **合计** | **27** | **5,821** | | |

## A 类｜纯计算，1:1 翻 + 不变量 oracle（8 件 / 1,992 行）

| 文件 | 行 | px | 理由 |
|---|---|---|---|
| `MangaBubbleMaskAnalyzer.kt` | 928 | 0 | 无 `Bitmap` 导入，纯 `BooleanArray` 掩码分析 |
| `MangaShapeTextLayout.kt` | 482 | 0 | 纯排版数学（断行/行高/位置） |
| `MangaSourceInkCleanup.kt` | 182 | 1 | 只引用 `Rect` 类型；主体是 `mangaSourceInkCoverage(colors: IntArray, …)` |
| `MangaCloudOcrProtocol.kt` | 124 | 0 | 零 import；TC3 对 UTF-8 payload 签名与编码 |
| `MangaAiAnalysis.kt` | 92 | 0 | 流式 JSON 收集 + 节流，仅协程 |
| `MangaBackgroundGroups.kt` | 85 | 1 | 只引用 `Rect`；源字形连接分组纯几何 |
| `MangaInpaintPixels.kt` | 51 | 4 | 文件头自述 “pure pixel math”，操作 `IntArray`；`Bitmap` 仅容器类型 |
| `MangaAiResponseRecovery.kt` | 48 | 0 | 校验/比对逻辑；含 kotlinx 解码线（留 TODO） |

## B 类｜像素/绘制/平台 IO，归前端面（11 件 / 1,501 行）

| 文件 | 行 | px | composer | 理由 |
|---|---|---|---|---|
| `MangaPageComposer.kt` | 465 | 25 | 1 | 整页合成，绘制核心 |
| `MangaTranslationImages.kt` | 181 | 21 | 1 | 图像管线 |
| `MangaTextTypesetter.kt` | 166 | 14 | 0 | `Canvas`/`Paint` 绘制 |
| `MangaAiTypesetter.kt` | 144 | 14 | 2 | `Canvas`/`Paint` 绘制 |
| `MangaAiCrops.kt` | 107 | 6 | 3 | `Bitmap` 裁剪 + EXIF 显示帧 |
| `MangaOcrPreprocessor.kt` | 95 | 11 | 0 | `Bitmap` 缩放/裁剪 |
| `MangaOverlayTypesetter.kt` | 94 | 17 | 1 | `Canvas`/`Paint` 绘制 |
| `MangaCloudOcrConfigRepository.kt` | 66 | 0 | 0 | 非像素但非 1:1：`Context` + `android.util.AtomicFile` 平台存储 |
| `MangaPngWriter.kt` | 65 | 3 | 0 | 逐行 `Bitmap` 编码进 `OutputStream` |
| `MangaGeometryDiagnostic.kt` | 61 | 16 | 1 | `Canvas`/`Paint`/`Color` 画调试图 |
| `MangaImageEditor.kt` | 57 | 17 | 0 | `BitmapFactory`/`Canvas`/`Paint` 全套 |

## C 类｜混合，抽纯算 + 像素留端口（8 件 / 2,328 行）

| 文件 | 行 | px | composer | json | 拆分方案 |
|---|---|---|---|---|---|
| `MangaTranslationRepository.kt` | 1,216 | 51 | 16 | 2 | 编排逻辑（幂等/缓存键/状态机）可抽；图像与渲染留端口 |
| `MangaAiAnchors.kt` | 244 | 14 | 2 | 3 | 锚点/坐标校验纯算可翻；裁剪取像素与 json 解码留端口 |
| `MangaBubbleGeometry.kt` | 219 | 5 | 2 | 0 | 几何分组纯算可翻；遮罩取像素留端口 |
| `MangaContainerGeometry.kt` | 218 | 4 | 1 | 0 | 同上 |
| `MangaCloudOcr.kt` | 187 | 4 | 0 | 0 | 协议/响应解码可翻；`Bitmap` 编码留端口 |
| `MangaLetteringGeometry.kt` | 98 | 5 | 1 | 0 | **`mangaInkContrast` 在此**，纯 `Int` 颜色运算可翻；`Bitmap` 采样留端口 |
| `MangaOverlayFontPolicy.kt` | 93 | 4 | 0 | 0 | 字号区间换算是纯算；`Paint` 测量留端口 |
| `MangaVerticalGlyphs.kt` | 53 | 4 | 0 | 0 | 三段省略号规则是纯算；`Canvas`/`Paint` 测量留端口 |

## 与已有 TODO 的关系

- `MangaSourceColumns.ets` 的 `measureMangaSourceColumns` 依赖清单有 4 项，其中 `mangaInkContrast` 实际是**纯颜色运算**（在 `MangaLetteringGeometry.kt`），按 C 类翻该件即可清掉这一项，TODO 收敛到 3 项（`MangaPageComposer.background` / `MangaTextBox.pixels` / 位图读像素）。

## 推进顺序（Lead 批准 2026-11-30）

1. A 类按体量升序：`MangaAiResponseRecovery`(48) → `MangaInpaintPixels`(51) → `MangaBackgroundGroups`(85) → `MangaAiAnalysis`(92) → `MangaCloudOcrProtocol`(124) → `MangaSourceInkCleanup`(182) → `MangaShapeTextLayout`(482) → `MangaBubbleMaskAnalyzer`(928)。
2. C 类高纯算三件插在 A 类中间：`MangaOverlayFontPolicy`(93) → `MangaVerticalGlyphs`(53) → `MangaLetteringGeometry`(98)。
3. B 类 11 件只在本页登记，不落签名。

## 复算命令

```bash
cd "$APK2HAP_UPSTREAM_ROOT/app/src/main/java/io/legado/app/data/repository/manga/translation"
for f in *.kt; do
  px=$(grep -c 'Bitmap\|getPixels\|setPixels\|Canvas\|Paint\|drawBitmap\|android.graphics' "$f")
  printf '%-40s %4s px=%s\n' "$f" "$(wc -l < "$f")" "$px"
done | sort -k2 -n
```

口径说明：`px` 只是**必要条件信号**（命中不等于必须像素，未命中也不等于纯计算），逐件归类以文件头文档与 import 为准；改类需要重跑本页并更新 sha 与日期。

