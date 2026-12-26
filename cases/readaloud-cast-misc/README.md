# readaloud-cast-misc

readaloud 批 6（backend-gap-audit A② 实现，#569）。被测对象：
- help/readaloud/cast/CastSpeechOverlay.ets（513 行 / 上游 471）
- help/readaloud/cast/CastRenderOptions.ets（152 行 / 上游 104）
- help/readaloud/cast/AiCastProgress.ets（110 行 / 上游 95）
- help/readaloud/cast/CastAvatarCache.ets（107 行 / 上游 90）

## 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/cast/CastSpeechOverlay.kt(471) | help/readaloud/cast/CastSpeechOverlay.ets | 1:1+golden |
| help/readaloud/cast/CastRenderOptions.kt(104) | help/readaloud/cast/CastRenderOptions.ets | 1:1+golden |
| help/readaloud/cast/AiCastProgress.kt(95) | help/readaloud/cast/AiCastProgress.ets | 1:1+golden |
| help/readaloud/cast/CastAvatarCache.kt(90) | help/readaloud/cast/CastAvatarCache.ets | 1:1+golden |

## 场景表（11）

| # | 场景 | 断言 |
|---|---|---|
| 01 | append 流式窗口 | ≤4000 保留 / >4000 折叠记账 |
| 02 | setRequest/reset/subscribe | 截断标注/reset 清空/subscribe 广播+退订 |
| 03 | AvatarCache | decode→裁方→缓存命中+LRU 6MB 淘汰 |
| 04 | dropSilentUnits | 空白单元丢+音效并给下一单元+章末并回最后 |
| 05 | piecesOf | span 切片+同角色合并+空碎片滤除 |
| 06 | spansOf | 引号栈跨单元配对+marker 认领+章末未闭合兜底 |
| 07 | signatureFor | 开关关 0 / 开变声器+头像+气泡影响签名 |
| 08 | load 两态 | Disabled / 全装配（档案+变声器+气泡） |
| 09 | apply 整章旁白 | 无 span 无 effects → 不发声单元丢 |
| 10 | apply span 角色音 | marker 认领 → 角色音 v1 |
| 11 | apply 正则 effects | split 走 → 正则音色顶上 |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256 |
|---|---|
| cases/readaloud-cast-misc/case.json | （由 PRODUCT_PIN_SHA 钉机制覆盖） |
| cases/readaloud-cast-misc/src/prepare.mjs | 同上 |
| cases/readaloud-cast-misc/src/scenarios.ts | 同上 |
| cases/readaloud-cast-misc/golden.json | 同上 |

## 证据边界（替身可证/失效范围）

- **OverlayVoicePort（平台替身档 4）**：getEnabledVoices/getBinding。case 内存实现；失效 = 真实 DB（产品 gateway 面接线卡落）。
- **OverlayGatePort（平台替身档 4）**：useMultiSpeaker 开关。case 注入固定值；失效 = ReadConfig 真值。
- **AvatarDecoderPort（平台替身档 4）**：decode/centerSquareCrop/sizeOf。case 内存实现；失效 = 真位图像素（产品接线侧 ImageKit）。
- **BubbleStylePort（平台替身档 4）**：currentConfigName/styleOf。case 回 null；失效 = LegacyReaderStyleRangeMapper（未移植）。
- **Math.random 非确定性**：AvatarCache LRU 淘汰由确定性 while 循环实现（非 Math.random），场景 03 可复算。
- **SpeechRoleType 值**：deEnum 产出 lowercase（'narrator'/'character'），与上游 Kotlin 枚举名大写不同——产品 ReadAloudTypes.ets 已有相同 deEnum 处理（与语音链其余模块一致）。
- **prepare.mjs ifaceNames 修复**：deEnum 产出的 const+type 双导出名（如 SpeechRoleType）从 type-only 导入列表剔除（运行期是值）。前卡靠手工 COPY_SET 补齐掩盖的此项也已修正。
## 复现

```bash
apk2hap case --case cases/readaloud-cast-misc --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case readaloud-cast-misc --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```
