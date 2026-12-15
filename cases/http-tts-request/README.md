# cases/http-tts-request —— HttpTTS 请求构造 golden（#380 A2 运行时面）

Goal: #380（TTS A2：HttpTTS 运行时补齐七项；本 case 覆盖其中的模板求值顺序 / 选项段切分 / URL 形态 / binding 面）。

## 1. 被测对象与边界

- 实现：`model/tts/HttpTtsRequest.ets`（纯函数，零平台依赖）——`splitOptions` / `render`（analyzeJs →
  replaceKeyJs）/ `build`（URL 形态 / method / headers / body / charset 字段）。
- replay：产品文件按 replay-plan 拷成 `.ts`，`JsRuleEval` 换成 node:vm 替身（`stubs/JsRuleEval.ts`），
  `AppLog` 换成静默替身（`stubs/AppLog.ts`）。
- 判据：`apk2hap case --case http-tts-request` = PASS 3 / WARN 0 / FAIL 0 / SKIP 0；
  `verify-fidelity` verdict=PASS / fidelityPct=100 / totalItems=20；阳性对照必 FAIL。

## 2. golden 向量 → 上游出处（人工按行号推导，非 kotlinc 执行产物）

在线包求值面的上游**不是** legado-with-MD3（那份只提供 A 线 binding），而是 MultiTTS 1.8.3 的反编译产物：
`/mnt/d/Project/AndroidStudy/.re/multitts-1.8.3/tts-engine/01-src-java/org/nobody/multitts/plugin/httptts/RequestObject.java`
（752 行那份；字面量 XOR 混淆，行号即该文件行号）。

| 向量 | 上游依据 |
|---|---|
| s1 选项段切分（含 ` , {`） | `RequestObject.java:60` `paramPattern = /\s*,\s*(?=\{)/`、`:482-483` `find()` 取第一个 |
| s2 `<js>` 段前文本丢弃 | `:452-477`（`:456-462` 那次 replace 结果被丢弃——smali 实证 `String.replace` 后紧接 `:cond_0`，无 `move-result`=`tts-engine/02-src-smali/smali_classes3/org/nobody/multitts/plugin/httptts/RequestObject.smali` `analyzeJs`） |
| s3 `@js:` 整条求值 | `:61` `JS_PATTERN`（第二分支贪到串尾）、`:463-467` |
| s4 `@result` 尾巴替换 | `:470-475` `tail.trim().replace("@result", strReplace)` |
| s5 求值失败 → 字面量 `null` | `:467` `String.valueOf(evalJS(...))` + `:598-605` `evalJS` catch → null |
| s6 \{\{\}\} 段间拼接 | `:570-596` + `RuleAnalyzer.innerRule(startStr,endStr,fr)`（legado `RuleAnalyzer.kt:339-365`，抽出件 `RuleAnalyzer.java:389-419`） |
| s7 \{\{\}\} 求值为空 → 整串不替换 | `:591-593` |
| s8 binding 面 | `:404-408` `params` / `voiceCode` / `speakText` / `speakSpeed` / `speakVolume`；A 线 6 个见 `AnalyzeUrl.kt:387-392`（@2e2c63c3） |
| s9 \{\{\}\} 求值异常 → 空串 | `:576-579` `if (objEvalJS == null) objEvalJS = ""` |
| s10 POST 形态 | `:500`（只认字面量 "POST"）、`:507-516`（headerMap 的 Content-Type）、`:524-533` + `:658-669`（POST 用 `getUrlNoQuery()`） |
| s11 GET 形态 | `:524-533`（urlNoQuery 截到 `?`）、`F6/l.smali:1498`（GET 用 `getUrl()`） |

## 3. 本批缺口（失效范围写清）

1. `java.sleep / java.fetch` 已在 prelude 接线（`JsPurePrelude.ets`），但**本 case 不覆盖**——它跑在
   vm 沙箱里，没有真 prelude；prelude 侧的接线证据是源码面 + `build rc=0`。
   失效范围：`java.ajax` 在上游是「重新跑一遍 RequestObject 模板」的嵌套求值（`RequestObject.java:71-78`），
   本端走宿主同步网络面，**不递归求值嵌套 URL 模板**。
2. `charset: "escape"` 的重编码链（`analyzeFields` / `EncoderUtils.escape`）**判定不做**：上游该链是死码
   （`getFieldMap` / `getQueryStr` / `getCharset` 在整份 apktool smali 里 0 命中，F6/l 从来到不了那里）。
   本 case 只断言 `charset` 字段面（`build POST charset=<empty>`）。
3. POST 的 Content-Type 默认值（`bodyType` = F6/l 构造器实参 `this.h`）未解码出来，本端不发明默认值：
   只取选项/源 header 合并结果。
4. ``{{}}`` 的嵌套括号平衡（`chompCodeBalanced`）不适用于 `{{}}` 这条重载（`RuleAnalyzer.kt:339-365` 用的是
   `consumeTo`），本端同形；但 `<js>` 段里的 `</js>` 转义未覆盖。

## 4. 为什么不是 kotlinc golden

在线包求值面在 Android 上由 Cronet + Rhino 宿主驱动（`RequestObject.request()` 依赖 `cronetEngineRef`），
闭包不可独立执行；且源是反编译产物而非可编译上游。所以判据是「**上游语义人工推导 + 产品文件 Node 重放对拍**」，
向量逐条带上游 file:line（§2），并附阳性对照（篡改必 FAIL）。

## 证据边界

http-tts-request 证据边界：golden = MultiTTS 1.8.3 `RequestObject.java` 语义人工推导 oracle（20 向量，
逐条带 file:line）+ `HttpTtsRequest.ets` Node 重放对拍——**不等于**与原 Android 实现等价，也**不等于**
ArkTS 运行时等价（PIPELINE 硬性规则 8）；失效范围见 §3（java 桥不递归求值嵌套模板 / charset 重编码死码未做 /
POST Content-Type 默认值未定 / `<js>` 内 `</js>` 转义未覆盖）；真机出声项本卡未验证，归 device 角色。

## 复现

```bash
export PATH="$HOME/.local/bin:$PATH"
node cases/_shared/runner.mjs --case http-tts-request
apk2hap verify-fidelity --golden cases/http-tts-request/golden.json --actual out/http-tts-request/actual.json --key scenario --items pages --field text --json
node cases/http-tts-request/poison.mjs
apk2hap case --case http-tts-request
```

golden.json sha256: 5c30c983a6c51307edcb4e53a8271ef7fc701280f1efd2836eaf5746d17c16e6
