# cases/js-host-log-f3 —— L3 log 宿主面 golden（A2-F3）

Goal: #183（书源 JS → A2 L3 宿主对象面，方法族 3：log/logType/toast/longToast）。

## 1. 被测对象与边界

- 实现：`JsPurePrelude.ets` 的 `java.log/java.logType` 路由化（log 走宿主桥带 console 兜底；
  logType 修正为上游 void 语义）+ `JsHostBridge.dispatch` 新增 `log` case
  （Debug.logMessage 无源路径 + Logger 环形缓冲 + 原值返回）。`toast/longToast` 已有接线（W 类），
  本批纳入 golden 断言其宿主协议形态。
- 取证：上游 log 面实为 **log/logType/toast/longToast 四方法**（JsExtensions.kt L1112-1146），
  无 debug/info/warn/error——按 1:1 逐字判据落地这四个。
- replay 通道：JsPurePrelude.ets 零 import（纯字符串常量）→ 直接复制 + node:vm 沙箱 eval，
  mock __hostCall 记录宿主协议（method + argsJson 文本）。
- 判据：verify-fidelity verdict=PASS / fidelityPct=100 / totalItems=10；阳性对照生效。

## 2. golden 向量 → 上游出处（人工推导，非 kotlinc 执行产物）

| 向量（场景内行） | 上游依据（@ 2e2c63c） |
|---|---|
| s1 java.log("x")="x" | L1128-1138：Debug.log(...) + AppLog.putDebug(...) + return msg |
| s2 java.log(123)=123（保型） | 同上（Any? 透传） |
| s3 java.logType("s")=undefined + log("string") | L1140-1146：logType 调 log；void 无返回。typeof 替身见 §3.1 |
| s4 java.logType(null)=undefined + log("null") | L1142：null → log("null") |
| s5 toast/longToast 协议形态 | L1112-1126（appCtx.toastForJs；Worker 无 UI → hilog，§3.3） |

golden 修正记录：无（本批向量一次推导通过）。

## 3. 本批缺口（1:1 缺口语明，失效范围写清）

1. **logType 的 Java 类名替身**：上游 log(any.javaClass.name)（如 "java.lang.String"）；QuickJS 无
   Java 类系统 → typeof 文本（"string"/"number"/…）。C 类替身，golden 断言的是路由与返回值语义，
   不断言类名文本。
2. **dispatch 层副作用不在 golden**：Debug.logMessage（环形缓冲/会话投递）与 Logger 环形缓冲是
   ArkTS 侧，Debug.ets 依赖闭包（WebBook/实体集）过重不可 replay——设备回归项；本 golden 覆盖
   「JS 路由层 + 宿主信封协议」两层。
3. **toast/longToast 的 UI 面**：上游 appCtx.toastForJs("${getTag()}: ${msg}")；Worker 无 UI →
   hilog 落日志（既有 W 类接线）。getTag 前缀待 E 类 getSource 接线后补。
4. **AppLog.putDebug 等价物缺失**：本端 utils/AppLog 无 putDebug → Logger.info（环形缓冲 I 级）
   近似，前缀「源调试输出: 」照抄上游 getTag null 缺省形态。
5. **有源前缀路径未接**：上游 log 在 getSource() 非空时走 Debug.log(it.getKey(), msg)；E 类
   getSource 接线（A3 批次）后补。

## 4. 为什么不是 kotlinc golden

上游 log 面依赖 rhinoContextOrNull/Debug/AppLog（Android 运行时），闭包不可独立执行（kotlinc 通道
本环境不可用，串行约束）。本 case 用「上游语义人工推导 + prelude 字符串 vm 重放对拍」通道，向量
逐条带上游 file:line（§2）。等价性证据为**弱化形态**，设备侧回归由 Lead 构建树门禁兜底。


## 证据边界

js-host-log-f3 证据边界：golden = 上游 JsExtensions.kt log 面语义人工推导 oracle + prelude 字符串 vm 沙箱重放对拍（10 向量）——**不等于**与原 Android 实现等价；
js-host-log-f3 失效范围见 §3（logType typeof 替身 / dispatch 副作用不在 golden / toast UI 面 / AppLog.putDebug 近似 / 有源前缀未接）；设备回归项由 Lead 构建树门禁兜底。

## 复现

```bash
node cases/_shared/runner.mjs --case js-host-log-f3
apk2hap verify-fidelity --golden cases/js-host-log-f3/golden.json --actual out/js-host-log-f3/actual.json --key scenario --items pages --field text --json
node cases/js-host-log-f3/poison.mjs
```

golden.json sha256: b48a463957743b77a1cdb58b1a028f6d3e86bfa144c30a1301608b18998f38b5

