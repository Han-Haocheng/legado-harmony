# L3 宿主对象桥（JS -> QuickJS C -> napi_call_function -> ArkTS）

> 文件域：`harmony/lib/quickjs/**`（native 桥 + HAR 门面 + golden）+ `harmony/entry/src/main/ets/service/jsengine/**`（分发器/prelude）。`
model/analyzeRule/**` 未改动，只由上层按下面的契约接线。

## 1. 结论：同线程同步回调可行（真机实测）

问题：QuickJS 的 C 回调里能不能调 `napi_call_function` 回 ArkTS？

| 场景 | 结果 | 证据 |
| --- | --- | --- |
| 主线程：JS -> C -> `napi_call_function` -> ArkTS | **通** | getrefStatus=0 / argStatus=0 / callStatus=0，返回值原样回到 JS |
| Worker 线程：同上（worker 自己的 env/runtime） | **通** | initTid == worker tid，每个 ArkTS runtime 各有一份模块 Init/env |
| 一次 JS 里连续多次回调 | **通** | cbCount=2，`"A1Z|A2Z"` |
| 4KB / 200KB 字符串往返 | **通，无截断** | 本次生产链真机：maxIn=200004 / maxOut=200040 |
| 回调抛异常 | 可控 | `napi_call_function` 返回 **status=10 (napi_pending_exception)**，可 `napi_is_exception_pending` + `napi_get_and_clear_last_exception` 取回并转成 JS 异常，进程不崩 |
| **跨线程**误用（A 线程捕获的 env/fn 在 B 线程调用） | **进程直接死** | 探针跑到 cross 步骤后无任何日志、进程消失（SIGABRT） |

结论口径：**不是"不支持重入"，而是 "env 只能在本线程使用"**。因此 JS 引擎与宿主对象（AnalyzeRule）必须同线程（Worker 内实例化）。

另有两处实测行为：

- 回调里再同步 `evalInRuntime` 同一 runtime 会被桥的 `in_eval` 守卫拒绝
  （`EngineError: reentrant eval on the same runtime is not allowed`）。**当前按 Lead 决定保留**；
  但见 §7 的风险项：上游 `java.getString('@js:...')` 会嵌套 eval，接线 AnalyzeRule 时要重新裁决。
- 模块 `Init` 的 env 是 per-runtime 的：主线程与每个 worker 各一份，互不通用。

## 2. 生产用 trampoline（已实现，`native/bridge.c`）

```
JS:  java.getString(rule)
  -> globalThis.__hostCall("getString", '["rule text"]')        // C 函数，装在每个 JSContext 上
  -> napi_get_reference_value(host_obj) -> napi_get_named_property(obj, "invoke")
  -> napi_call_function(env, host_obj /* recv */, invoke, 2, [method, argsJson])
  -> ArkTS: JsHostBridge.invoke(method, argsJson): string        // 返回信封 JSON
  -> C: 把结果字符串交回 JS；失败则 throw JS Error
```

要点（都是真机踩过的）：

1. **recv 必须是宿主对象**。第一版用 `napi_get_undefined` 当 recv，ArkTS 侧 `this` 是 undefined，
   报 `Cannot read property dispatch of undefined`。现在 `setHostObject` 统一把回调包成
   `{ invoke: fn }` 并以其为 recv。
2. **单次 payload 上限 8 MB**（参数/结果各自）。超限抛 `HostBridgeError`，
   消息里带实际字节数——**不静默截断**（书源整章正文最大约 2 MB，8 MB 留余量）。
3. **绑定线程校验**：`setHostObject` 记录 runtime 的 owner tid，线程不符直接返回 false，
   把"以后必然 abort"变成"当场失败"。
4. 结果信封：`{"ok":true,"v":...}` / `{"ok":false,"e":{"n":name,"m":message,"s":stack}}`；
   JS 侧把它还原成**同名异常**（`err.name = e.n`），规则看到的异常类型与上游一致。
5. 诊断：`globalThis.__hostStats()` -> `{bound,calls,maxIn,maxOut}`；`setHostObject`/probe 之外无入口。
6. `resetRuntime` 重建 JSContext 时会重新 `JS_SetContextOpaque` + 重装 `__hostCall`，
   宿主绑定（napi_ref）留在 JsEngine 上，不需要重绑。

## 3. P 类（纯计算，23 个）：已全部实现

分两处，理由是"热路径留 JS、唯一真源留 ArkTS"：

| 实现位置 | 方法 | 说明 |
| --- | --- | --- |
| JS prelude（`JsPurePrelude.ets`） | md5Encode md5Encode16 base64Encode base64Decode base64DecodeToByteArray hexEncodeToString hexDecodeToString hexDecodeToByteArray encodeURI strToBytes bytesToStr timeFormat timeFormatUTC toURL digestHex digestBase64Str HMacHex HMacBase64 | 手写 UTF-8/base64/md5/SHA-1/SHA-256/HMAC/URLEncoder/SimpleDateFormat/URL 解析（QuickJS 没有 TextEncoder/btoa/URL） |
| 宿主（`JsHostBridge.ets`） | toNumChapter randomUUID htmlFormat t2s s2t | 复用已有 ArkTS 真源：`BookHelp.stringToInt`、`util.generateRandomUUID`、`HtmlFormatter.formatKeepImg`、`ChineseUtils` |

对齐细节（都是容易抄错的地方）：

- 字节用**有符号**值（Rhino 的 `ByteArray` 是 NativeJavaArray over byte[]）：`0xFF -> -1`。
- base64 的 Android flags：DEFAULT=0（76 列 + 末尾 `\n`）、NO_PADDING=1、NO_WRAP=2、CRLF=4、URL_SAFE=8；
  `base64Encode` 默认 flags=2。
- 解码走一条**宽松**路径（吃空白、缺 `=` 填充、`-_`）。上游实际有两条解码路径
  （Hutool `base64ToByteArray` 与 `android.util.Base64.decode`），对**非法输入**的宽容度略有差别，
  这里统一成宽松版（对合法输入逐字节一致）。
- `encodeURI` 是 `java.net.URLEncoder.encode`：空格 -> `+`，保留 `[A-Za-z0-9.-*_]`，
  其余按 UTF-8 字节 `%XX`（大写）。**不是** `encodeURIComponent`。
- `hexDecode*` 长度奇数抛 `Hex input must contain an even number of characters`（抄上游 require）。
- `toNumChapter` **照抄上游 bug**：`match[1] + stringToInt(match[2]) + match[3]`，中间那段（含后缀文字）被丢掉
  ——`"第十二章 标题"` -> `"第12章"`。
- `toURL` 照抄 `JsURL.kt` 的 `origin` bug（`protocol + "://" + host + ":" + url + ":" + port`），
  以及 `searchParams` 用 `URLDecoder.decode(value)`、键不解码、缺少 `=` 时抛异常。
- `timeFormatUTC(time, format, sh)`：`sh` 是 `SimpleTimeZone` 的 **rawOffset（毫秒）**，不是小时。
- HMAC 空 key 抛 `IllegalArgumentException("Empty key")`（`SecretKeySpec` 的行为）。

## 4. C 类（加密，23 个）：**未落地，且有硬性阻塞**（待裁决）

发现（这条会改变原计划）：

> **ArkTS `cryptoFramework`（`@kit.CryptoArchitectureKit`）只有 async API**（`md.update()`/`cipher.doFinal()`
> 都返回 Promise）。而 L3 的宿主回调必须**同步**返回给 QuickJS——在 Worker 线程上 `await` 会把
> 正在跑 JS 的线程让出去，等回来时 JS 栈已经不在了。所以 **C 类不能在 ArkTS 层同步实现**。

可行路径（按推荐度）：

1. **纯 JS 实现**（AES-CBC/ECB、DES、3DES、PKCS5/7）。同步、零平台依赖、可用 JDK oracle 做离线
   golden（和本次 digest/HMAC 同一套方法）。DES 可以用 3DES 等 key 退化（`K|K|K`）逐字节等价。
   预计 400-500 行。
2. **native OH_Crypto***（`libohcrypto.so`，SDK 已带 `CryptoArchitectureKit/crypto_{digest,mac,sym_cipher,sym_key,rand}.h`，
   全部**同步 C 接口**）：在 `bridge.c` 里再暴露 `__cipher*` 给 JS，零 NAPI 往返。需要真机验证。
3. 现在 `JsHostBridge` 对 `sym.*` / `asym.create` / `sign.create` 抛
   `JsL3UnsupportedError: L3 未实现: ...`，**不会静默返回错误值**。20 个 `@Deprecated` 包装在 prelude 里
   已经接好（`createSymmetricCrypto(...).decryptStr(...)` 形态），等 sym 落地即自动可用。

## 5. E 类（引擎回调，10 个）：传输层已完成并真机验证，语义待接线

- 契约：`service/jsengine/JsHostBridge.ets` 的 `JsHostEngineCallbacks`
  （getString/getStringList/getElement/getElements/setContent/put/get/evalJS/getSource/getTag）。
- 接线方式：**在 Worker 线程内**实例化引擎对象后
  `JsHostBridge.setEngineCallbacks(engineObj)`。传主线程对象 = 跨线程 = 进程 abort。
- 返回值必须可 JSON 化；元素类按 L2 约定用 outerHTML 字符串。
- 未接线时调用 -> 抛 `JsL3UnsupportedError: L3 未实现: 引擎回调未接入...`（上层可统计）。
- **已真机验证的是传输与语义**（探针桩）：getString/getElements/put/get/getTag/getStringList 全部往返成功，
  宿主抛错在 JS 侧拿到同名异常（`ProbeEngineError`），未知方法名保持 `undefined`（对齐上游 Rhino 的 TypeError）。
- **未验证**：真实书源规则上的 E 调用（需要 AnalyzeRule 在 Worker 内接线，属上层）。

## 6. N 类（网络，16 个）与 F/T/W/A

按计划后置。`java.log`/`java.logType` 已在 prelude 用 console 捕获实现（上游 log 690 次/206 源，
不依赖宿主）；`toast`/`longToast` 落 hilog（Worker 无 UI）。

## 7. 已知差异 / 风险（都要在接线前裁决）

1. **GBK 等非 UTF-8 字符集的 `encodeURI(str, enc)` 未实现**：返回 `""`
   （上游按该字符集编码）。golden 里标了 `knownDivergence`。
2. `strToBytes(str, charset)` / `bytesToStr(bytes, charset)` / `base64Decode(str, charset)` 的
   charset 参数被忽略（恒 UTF-8）。
3. `SimpleDateFormat` 只实现常用模式（y/M/d/H/m/s/S/a/E），Locale 相关文本（星期/AM-PM）固定英文；
   超出范围的模式字符按字面量输出。
4. `toURL` 是 `java.net.URL` 的子集（http/https/ftp 形态 + 相对解析）；遇到未知协议/畸形输入抛
   `MalformedURLException`（上游同）。
5. **嵌套 eval 风险（最需要裁决）**：上游 `AnalyzeRule.getString` 遇到 `@js:` 会再进 `evalJS`
   （新开 Rhino Context，允许嵌套）。本桥的 `in_eval` 守卫会拒绝嵌套，症状是
   `EngineError: reentrant eval on the same runtime is not allowed`。
   如果接线后出现这个错误，说明该源走的是"JS 里调 java.getString('@js:...')"。
   修法（未做）：`engine_eval` 里把 deadline/interrupt 状态存栈、允许同一 ctx 的嵌套 `JS_Eval`，
   或为嵌套层新建子 JSContext。
6. base64 解码的宽松口径统一（见 §3）。

## 8. 验证

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 离线 golden（P 类 23 个） | `testdata/jshost/`：`node extract.mjs <ets> prelude.js && java Oracle.java > golden.json && qjs run-golden.js golden.json prelude.js` | **114 pass / 0 fail / 1 knownDivergence（GBK）/ 115** |
| 真机生产链（主线程） | 探针 HAP（`.refs/jsvm-probe`） | **39 pass / 0 fail**，436 ms，maxIn=200004 / maxOut=200040 |
| 真机生产链（Worker） | 同上 | **39 pass / 0 fail**，507 ms，同 payload |
| 汇编级 | `native/build-native.sh` | 通过，NEEDED 只有 `libace_napi.z.so`/`libhilog_ndk.z.so`/`libc.so` |

593 行 C（bridge.c）中的新段落与 4 个 ArkTS 文件由 `b6` 之外的真机日志复核：

- `.refs/jsvm-probe/logs/live.log` 10:44–10:49（探针：主/Worker/跨线程）
- 本轮 `L3_MAIN_REPORT` / `L3_WORKER_INNER`（生产链 39/39）

## 9. 复现（干净检出）

```bash
# 1) 原生库
SDK=.ohos-sdk/linux/26.0.0/native QJS_SRC=.refs/jsengine-case/work/quickjs-2025-09-13 \
  bash harmony/lib/quickjs/native/build-native.sh
# 2) 离线 golden（需要 JDK 21+ 与 host qjs）
cd harmony/lib/quickjs/testdata/jshost
node extract.mjs ../../../../entry/src/main/ets/service/jsengine/JsPurePrelude.ets prelude.js
TZ=Asia/Shanghai java Oracle.java > golden.json
/path/to/qjs run-golden.js golden.json prelude.js
# 3) 真机（探针副本，勿污染主树）
#    见 .refs/jsvm-probe/harmony/scripts/build.sh + .refs/sign-hap.sh + hdc install
```
