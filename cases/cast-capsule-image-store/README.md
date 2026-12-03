# case: cast-capsule-image-store（朗读胶囊底图 —— 选图落盘/删除/预热 + 位图缓存 · JVM golden）

**证据边界（重要）**：本 case 有两个证据面，强弱不同，不能互相替代。

| 面 | 对象 | 判据 | 实测 |
|---|---|---|---|
| A JVM golden（§4.1） | 上游 `CastCapsuleStyleStore.kt` 的 `saveImage / deleteImage / preload` + `CastCapsuleImageCache`（cached/load/decode/coverRects） | `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems>0` | `PASS`、100%、0、**38 项 / 11 场景** |
| B 产品侧 runner | 产品 §.ets§ 转 §.ts§ 后同一批 11 场景的 38 条断言 | `pass=true`、38 项 | 实测 38/38 |

面 A 是上游 Kotlin 真跑（kotlinc，两跑逐字节一致）与产品 §.ets§ 转 §.ts§（只改 import 与平台替身）同一批场景的文本对拍。
面 B 是 ETS 语义等价（PIPELINE 硬性规则 8），**不是** ArkTS 运行时等价。证据只到「与本案 golden/断言一致」，
不把结论外推到 Android 运行时或真实设备解码结果。

上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`，被拷对象只有一个文件：
§app/src/main/java/io/legado/app/help/readaloud/cast/CastCapsuleStyleStore.kt§（180 行）

| 上游 | 行 | 本端 |
|---|---|---|
| `const val IMAGE_DIR = "cast_capsule_images"` | :35 | `CastCapsuleStyleStore.IMAGE_DIR` |
| `fun saveImage(context, source: Uri): String` | :95-103 | `CastCapsuleStyleStore.saveImage(sourceUri)`（同步，返回 `file://§ 串） |
| `fun deleteImage(uri: String)` | :106-112 | `CastCapsuleStyleStore.deleteImage(uri)` |
| `suspend fun preload(style)` | :114-116 | `CastCapsuleStyleStore.preload(style): Promise<void>` |
| `LruCache(maxOf(8MB, maxMemory/16))` | :127-129 | 模块常量 `CAPSULE_MAX_BYTES` + 私有 Map/访问序（C 类，见下） |
| `fun cached(uri): Bitmap?` | :131-132 | `CastCapsuleImageCache.cached(uri)` |
| `suspend fun load(uri): Bitmap?` | :134-140 | `CastCapsuleImageCache.load(uri)`（async） |
| `private fun decode(uri): Bitmap?` | :142-156 | `private static async decode`（createImageSource → getImageInfoSync → createPixelMap） |
| `fun coverRects(bitmap, l, t, r, b): Pair<Rect, RectF>?` | :159-179 | `CastCapsuleImageCache.coverRects(pixelMap, …): CoverRects | null` |
| decode 内 `(maxOf(w,h)/1024).coerceAtLeast(1)` | :146-148 | 模块级纯函数 `capsuleSampleSide(w,h)`（测试接缝，非上游类成员；同 §CastCapsuleGeometry.ets§ 抽算术的既有做法） |

## A 面 golden 覆盖（11 场景 / 38 项）

| 场景 | 断言 |
|---|---|
| `s1_saveImage` | 目录 `cast_capsule_images` 被创建；文件名匹 `^capsule_[0-9]+[.]img$`；字节数=4；返回串 `file:///` 开头；返回串 == `file://` + 落盘绝对路径 |
| `s2_saveTwice` | 连拍两个 → 目录内 2 个文件、名不同、第二个字节数=2 |
| `s3_deleteOwn` | 自己目录里的文件被删（真 `java.io.File` 落盘/删除），目录剩 1 |
| `s4_deleteOutside` | `<filesDir>/other/x.img` **不被删**；带 `../` 的路径也不被删（**重点**） |
| `s5_deleteBlank` | 空串 no-op，文件数不变 |
| `s6_deleteMalformed` | 非法串不抛异常，文件数不变 |
| `s7_cached` | 空串→null；未命中→null；load 后命中且**同一实例** |
| `s8_load` | 解码失败→null 且不入缓存；正常图首次 decode 1 次、第二次命中后 0 次 |
| `s9_sample` | 边长 2048/1024/5000/500/0 → inSampleSize 2/1/4/1/none，0 边长→null（**重点**） |
| `s10_coverRects` | 0.5/1/2/4 倍缩放与带偏移框的 src/dst 精确值；0 宽框→null |
| `s11_preload` | `bgImage=""` 不解码（delta 0）；非空解码 1 次 |

## 桩中介断言（mediated by stubs）

golden 两侧用的是**同一套桩语义**，因此这些场景证的是「同输入下分支与算术等价」，不是「真实平台行为等价」：

- `s7_cached / s8_load`：经 `android.graphics.BitmapFactory` 桩（记录 `Options`、返回可配置尺寸的 Bitmap）+ `androidx.collection.LruCache` 桩（只实现 get/put，**不做**字节淘汰）。
- `s9_sample`：经 `BitmapFactory.Options` 桩——上游把算出的 `inSampleSize` 写进 Options，桩把它记下来再断言那个整数。
- `s1 / s3 / s4`：用真 `java.io.File`（JVM 上真建/真删临时文件），替身只有 `android.content.Context/Uri`；
  `saveImage` 的输入字节来自 `ContentResolver` 桩（可配置），这是「内容 URI 打不开」这一平台面的替身。

**失效范围（这些事本 case 证不到）**：

1. 真实图片解码结果（像素、色彩、锐度）；采样只证整数因子，不证解码后的实际边长与画质。
2. `Bitmap.sizeOf` / `Runtime.maxMemory()` 的字节计量与 LRU 淘汰顺序（见「C 类替身」第 1 条）。
3. content URI 的授权生命周期（上游靠「复制进私有目录」规避；本 case 只证复制动作本身）。
4. 系统选图器交互（picker 属屏侧接线，见「转写面」）。
5. GSON 序列化输出（闭包剔除了 GsonExtensions.kt，见下）。

## C 类替身（平台替身，必须与上游语义分开说）

1. **缓存上限与淘汰**：上游是 `maxOf(8MB, maxMemory/16)` + 按 Bitmap 字节计量的 LruCache；本端固定 8 MB、按 `width*height*4` 估算、自管 Map + 访问序数组。
   可证范围：同一 URI 命中同一实例、空/未命中返回 null、decode 次数受控。失效范围：字节计量与淘汰顺序不可等价，**不得**声称「8 MB 上限等价」；淘汰行为只作本端自定策略，不进 golden。
2. **`!isRecycled`**：PixelMap 无对应物，本端用「`getImageInfoSync` 抛错即视为已释放」。
3. **`private fun decode` 是阻塞同步**：本端 `createPixelMap` 只有 Promise 形态，故 `decode` 为 async（同 §MangaImageCodec.ets§ 选型）。
4. **`saveImage(context, source: Uri)` → `saveImage(sourceUri)`**：Context 由组合根 `install()` 注入（同 prefs 口径），Uri 退化为 string。
5. **`coverRects(bitmap, …)` → `coverRects(pixelMap, …)`**：Bitmap→PixelMap；`Pair<Rect, RectF>`→本文件 `CoverRects`（`CastCapsuleRect` + `CastCapsuleRectF`，平台无同名类型）。
6. **`File.canonicalFile` → 字符串守卫**：上游用 canonical 路径比较父目录（抵消 `..`）；本端显式拒绝 `..` 段 + 父目录字符串相等 + 存在才删。可证范围：目录外文件（含 `..` 绕过）不被删；失效范围：符号链接指向目录内的情形本端拦不住（上游 canonical 会解析）。

## 闭包剔除（证据边界）

`apk2hap extract-closure` 把 §utils/GsonExtensions.kt§ 一并拖进闭包（Store 的 `raw/set` 用到 `GSON`）。该文件依赖 `com.google.gson.*`，
而 §gen-golden§ 的 kotlinc 只传 `-d <classes>`、运行期 classpath 只有 classes+kotlin-stdlib，外部 jar 进不来。
§prepare.mjs§ 因此**剔除该文件**，改由 §manual-extractions.json§ 提供 `io.legado.app.utils.GSON` 内联桩（只保证编译）。
本 case 的 11 个场景都不碰序列化，**GSON 的序列化/反序列化输出不在本 golden 取证范围内**。
剔除后闭包 = 4 文件：§CastCapsuleStyleStore.kt§、§CastCapsuleStyle.kt§、§CastCapsuleGeometry.kt§、§utils/MapExtensions.kt§。

## 转写面（重要：未覆盖的部分不计入任何一面）

| 未覆盖 | 理由 |
|---|---|
| 系统 picker 的选图（§DocumentViewPicker§ / §photoAccessHelper§） | 上游调用在 §CastCapsuleStyleScreen.kt§ 里，不在 store；按 2026-12-03 裁决由屏侧接线卡做，store 只收 URI（先例 §BookInfoEditScreen.ets:177-215§ 的选图+落盘） |
| 底图预览渲染（§Image§ + `objectFit(Cover)`） | 前端面（显示侧），不产 golden |
| `CastCapsuleStyleStore` 的 prefs/signature/resolved | 已由 §cases/cast-capsule-style§ 覆盖，本 case 不重复 |

## 复现

```bash
cd /mnt/d/Project/legado-harmony/.dsh-ops/worktrees/m1int
node cases/cast-capsule-image-store/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/cast-capsule-image-store/closure-min --main refs/b2/cast-capsule-image-store/closure-min/Main.kt --manual-extractions cases/cast-capsule-image-store/manual-extractions.json --out out/case/cast-capsule-image-store/golden --json
node cases/cast-capsule-image-store/run.mjs --golden > out/case/cast-capsule-image-store/actual.json
apk2hap verify-fidelity --golden cases/cast-capsule-image-store/golden.json --actual out/case/cast-capsule-image-store/actual.json --json
node cases/cast-capsule-image-store/run.mjs --json               # 实测 baseline pass=true total=38 failed=0
node cases/cast-capsule-image-store/run.mjs --json --selftest    # 基线 + 4 个变异全红
node scripts/check-case-conventions.mjs --case cast-capsule-image-store
apk2hap case --case "$PWD/cases/cast-capsule-image-store" --refs "$PWD/refs" --json
```

## 变异验证（实测，只改 `out/` 副本）

| 变异 | 改动 | 变红项 |
|---|---|---|
| `sample` | `capsuleSampleSide` 的 `Math.floor` → `Math.ceil` | 1（5000×3000 的 sample 5≠4） |
| `guard` | `path.substring(0, slash) !== imageDir` → `===` | 6（S4 两个文件被误删 + 后续计数连带） |
| `prefix` | `return 'file://' + target;` → `return target;` | 2（uri 不是 file:// 形） |
| `cachehit` | `cached()` 命中后直接 `return null;` | 3（S7 同一实例、S8 第二次解码次数） |

## sha256（产物固定）

```text
08d52d2a6b8c8bb8e7d8e96e1555c43cfe0a0f3feea33487d52d2e42871eb5b1  entry/src/main/ets/feature/reader/core/cast/CastCapsuleImageCache.ets
a2f4992fcca90ac6cce3cbaee6df2208bb35bfc25ea05f324dee35881ed9c6ba  entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyleStore.ets
8862e2e45a6379c10b99a971be82ab0666f4caa091699f6324b7250695ef125f  cases/cast-capsule-image-store/harness/Main.kt
cc024840d86a30613bb63e7612f92a8aa96f1ef59c79095ad6988b8cc0fba71a  cases/cast-capsule-image-store/golden.json
3c74fcedcdcd631d905edadf680b51410177e6187783e6368040e7da4757f445  cases/cast-capsule-image-store/manual-extractions.json
a3e1714a9da5ba96bbf5691b280fe9aab807c4991cbf20b0d2f2b13f3dca7934  cases/cast-capsule-image-store/scenario.ts
f1dd764ee1a7fc034256132bc1d44621c08273efb922eabdacb95d558edd4d68  cases/cast-capsule-image-store/run.mjs
79f0fa8561462d2a5f4bd02c12fc0505c7556d4c64fe8f4b5b7998d43a731f62  cases/cast-capsule-image-store/replay.ts
7b0826a137c944f521044507982602ce51645e01fd757b2d8b01c8fac4909cff  cases/cast-capsule-image-store/golden-replay.ts
c7eaced237e8f785bb8936f80fa51d7003691f238fccbd16195bcc76679c6d58  cases/cast-capsule-image-store/prepare.mjs
```
