# manga-png-writer

MangaPngWriter PNG 编码链（backend-gap-audit B②，#557）。被测对象：MangaPngWriter.ets 真身
（产品 .ets 复制为 .ts 在 Node 直跑），9 场景字节级断言（chunk 序 / IDAT 原字节 / UA 不涉及 /
校验错误路径 / 像素行展开位序）。

## 逐接口 pin → 落点

| 上游（data/repository/manga/translation/MangaPngWriter.kt，66 行，pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| internal class MangaPngWriter（sig+IHDR 构造 / append 逐行 / chunk 组帧 / close FINISH+IEND） | data/repository/manga/translation/MangaPngWriter.ets | 1:1+golden（导入族，不豁免） |
| java.util.zip.DeflaterOutputStream（512B 缓冲、zlib 封装、缺省级） | zlib.createZip + deflateInit2(DEFLATED, 15, memLevel=8, DEFAULT_STRATEGY, DEFAULT_COMPRESSION) + drain ≤512B 逐块 IDAT | 1:1（块粒度对齐） |
| Bitmap.getPixels(pixels,0,width,0,y,width,1) | domain/reader/MangaPixelBuffer.ets（#549 能力层）：fromPixelMapSync + 8 参 GetPixels | 平台边界（AlphaType/PREMUL 已在该文件登记） |

## 场景表（9）

| # | 场景 | 断言 |
|---|---|---|
| 01 | 完整编码（3x2 两行） | chunk 序 IHDR,IDAT,IEND + IHDR 字节(宽高/8,6,0,0,0) + IDAT 原字节 == node:zlib deflateSync(行字节)（同参数字节级等价）+ IEND 空 + 流已关 |
| 02 | 分两次 append vs 整段 append | IDAT 连续状态一致（流式状态跨 append 保持） |
| 03 | 512 宽 4 行 | IDAT 逐块 ≤512B（上游 DeflaterOutputStream 缓冲粒度） |
| 04 | 宽度不符 | Invalid PNG tile 9x2（上游 require 文案） |
| 05 | count=0 | 非法（上游 require count > 0） |
| 06 | 行数不足 close | Incomplete translated image + 不产 IEND + 流仍关（finally） |
| 07 | RGBA 行展开位序 | filter 0 + R=(shr16) G=(shr8) B= A=(ushr24) |
| 08 | chunk 组帧 | length=数据长 + type ASCII + CRC 只覆盖 type+data |
| 09 | IHDR | 宽高 + 位深 8/色型 6/压缩 0/滤波 0/隔行 0 |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256（前 16 位） |
|---|---|
| cases/manga-png-writer/case.json | （由 PRODUCT_PIN_SHA/钉机制覆盖，见 prepare） |
| cases/manga-png-writer/src/prepare.mjs | 同上 |
| cases/manga-png-writer/src/scenarios.ts | 同上 |
| cases/manga-png-writer/golden.json | 同上 |

## 证据边界（替身可证/失效范围）

- **zlib 替身（KitZlib）**：FINISH 时 node:zlib deflateSync 一次性收尾（zlib 封装 + windowBits 15 + 缺省级——与 java.util.zip.DeflaterOutputStream 同参数）。可证范围 = IDAT 原字节与上游 zlib 流**字节级同流**（zlib 标准实现确定性）；失效范围 = NO_FLUSH 增量产出时机（node 流式缓冲会把小块合并，块粒度由产品 drain 切片对齐上游 ≤512B，而非替身流式产出）。
- **@kit.CoreFileKit 替身**：fs.Stream = 内存字节收集器（writeSync/closeSync）。可证 = PNG 字节序列完整可解析；失效范围 = 真实文件 IO（错误码/编码）。
- **@kit.ImageKit 替身**：PixelMap 仅 getImageInfoSync/getBytesNumberPerRow/getPixelBytesNumber/readPixelsToBufferSync 鸭子（RGBA_8888 + UNPREMUL，与 MangaPixelBuffer §3/§4 口径一致）；可证 = append 的像素读取链路；失效范围 = PREMUL 反预乘路径（场景未覆盖，由 MangaPixelBuffer 自己的对拍承载）。
- **PixelMap 通道序**：append 用 ARGB int（Android getPixels 口径），MangaPixelBuffer 保证 0xAARRGGBB；场景 07 直接断言行展开位序。

## 复现

```bash
apk2hap case --case cases/manga-png-writer --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case manga-png-writer --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```