# L3 宿主对象桥（JS -> QuickJS C -> napi_call_function -> ArkTS）

> 文件域：`harmony/lib/quickjs/**`（native 桥 + HAR 门面 + golden）+ `harmony/entry/src/main/ets/service/jsengine/**`（分发器/prelude）。
> `model/analyzeRule/**` 未改动；E 类的接线契约见 §6，由上层在 Worker 内完成。

## 1. 结论：同线程同步回调可行（真机实测）

问题：QuickJS 的 C 回调里能不能调 `napi_call_function` 回 ArkTS？

| 场景 | 结果 | 证据 |
| --- | --- | --- |
| 主线程：JS -> C -> `napi_call_function` -> ArkTS | **通** | getrefStatus=0 / argStatus=0 / callStatus=0，返回值原样回到 JS |
| Worker 线程：同上（worker 自己的 env/runtime） | **通** | initTid == worker tid，每个 ArkTS runtime 各有一份模块 Init/env |
| 一次 JS 里连续多次回调 | **通** | cbCount=2，`"A1Z|A2Z"` |
| 4KB / 200KB 字符串往返 | **通，无截断** | 生产链真机：maxIn=200004 / maxOut=200040 |
| 回调抛异常 | 可控 | `napi_call_function` 返回 **status=10 (napi_pending_exception)**，可 `napi_is_exception_pending` + `napi_get_and_clear_last_exception` 取回并转成 JS 异常，进程不崩 |
| **跨线程**误用（A 线程捕获的 env/fn 在 B 线程调用） | **进程直接死** | 探针跑到 cross 步骤后无任何日志、进程消失（SIGABRT） |

结论口径：**不是"不支持重入"，而是 "env 只能在本线程使用"**。因此 JS 引擎与宿主对象（AnalyzeRule）必须同线程（Worker 内实例化）。

## 2. 生产用 trampoline（`native/bridge.c`）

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
2. **单次 payload 上限 8 MB**（参数/结果各自）。超限抛 `HostBridgeError`，消息带实际字节数，
   **不静默截断**（书源整章正文最大约 2 MB，8 MB 留余量）。
3. **绑定线程校验**：`setHostObject` 记录 runtime 的 owner tid，线程不符返回 false，
   把"以后必然 abort"变成"当场失败"。
4. 结果信封：`{"ok":true,"v":...}` / `{"ok":false,"e":{"n":name,"m":message,"s":stack}}`；
   JS 侧还原成**同名异常**（`err.name = e.n`）。
5. 诊断：`__hostStats()` -> `{bound,calls,maxIn,maxOut}`；加密自检 `__cryptoInfo()` -> `{loaded,error,path}`。
6. `resetRuntime` 重建 JSContext 时重新 `JS_SetContextOpaque` + 重装全部 JS 内建函数；宿主绑定
   （napi_ref）留在 JsEngine 上，不需重绑。

## 3. 嵌套 eval：子 JSContext（不是同 context 重入）

上游 `AnalyzeRule.evalJS` 每次调用都进一个新的 Rhino Context（`RhinoScriptEngine` 里
`Context.enter()/exit()`），所以 `java.getString("@js:...") -> getString -> evalJS` 天然可以嵌套。

QuickJS 侧的等价实现：**同一 JSRuntime 上新建子 JSContext**。

- 子 context 有自己的 globals → 不污染外层变量（对齐上游"新 scope"）；
- runtime 的 interrupt handler 不变 → **外层 deadline 仍然约束整棵树**，内层不重置超时状态；
- 子 context 重新 bootstrap prelude 并重装 `__hostCall`/`__cipher*`，所以子层里 `java.*` 照常可用；
- 深度上限 `MAX_NESTED_EVAL=8`，超过抛 `EngineError: nested eval depth exceeds 8`；
- **同 context 重入仍然被 `in_eval` 守卫拒绝**（那是真错误：ArkTS 侧直接 `evalInRuntime` 当前 ctx
  会踩栈）。真机验证：`nestedCalls=2`，两种嵌套（数字、字符串）都对。

## 4. C 类（加密，21 个名字）：已实现，native `OH_Crypto*`

**为什么不是 ArkTS**：`@kit.CryptoArchitectureKit` 的 JS API 全是 async（`update/doFinal` 返回 Promise），
而 L3 回调必须同步返回；在 Worker 上 `await` 会把正在跑 JS 的线程让出去。原生这层是**同步 C 接口**。

**为什么 dlopen**：`libohcrypto.so` 不在应用默认依赖里，直接链接会让整个 HAP 在缺库时加载失败
（所有 JS 书源一起废）。现在惰性 `dlopen` + `dlsym`，缺库时 JS 拿到 `CryptoUnavailableError`，
其它功能不受影响。真机自检：`__cryptoInfo() = {loaded:true, path:"libohcrypto.so"}`。

实现要点（对齐 `SymmetricCryptoAndroid.kt`）：

| 上游行为 | 本实现 |
| --- | --- |
| transformation 无 `/` 时补 `/ECB/PKCS5Padding` | 同 |
| key 算法 = transformation 第一段；DES>8 / DESede>24 截断 | 同 |
| `PKCS5Padding` / `PKCS7Padding` | OH 名 `PKCS7` |
| `NoPadding` | OH 名 `NoPadding` |
| ECB 忽略 IV；非 ECB 用 IV | 同（`CRYPTO_IV_DATABLOB`） |
| 单 DES | OH 只支持 3DES192 → 用 **K|K|K 等 key 退化**，逐字节等价于单 DES |
| `decrypt(String)`：偶数长度且全 hex → hex，否则 base64 | JS 侧同（`__symInputBytes`） |
| 句柄 | `__cipherCreate` 返回 id；相同 (transformation,key,iv) **复用同一 id**；表 256 槽、满时回收最久未用 |

JS 面（`SymmetricCryptoAndroid` 的等价物）：`setIv / encrypt / decrypt / encryptBase64 / encryptHex /
encryptStr / decryptStr / decryptHex / decryptBase64 / decryptBase64Str`。

21 个名字：`createSymmetricCrypto`（4 个重载折叠成 1）、`createAsymmetricCrypto`、`createSign`，
加 18 个 `@Deprecated` 包装（`aesDecodeToByteArray` … `tripleDESEncodeArgsBase64Str`）。
18 个包装的签名与 body 逐条照抄，**包括上游的 bug**：`aesEncodeToString` 实际调的是 `decryptStr`
（`JsEncodeUtils.kt:232-248`）；`aesEncodeArgsBase64Str` 的 key/iv 是原始字符串，而
`aesDecodeArgsBase64Str` 的是 base64 解码后的字节；`tripleDES*ArgsBase64Str` 的 iv 是
`iv.encodeToByteArray()`。

**仍未实现**（未使用或极低频，抛 `JsL3UnsupportedError`，不静默返回错误值）：
`createAsymmetricCrypto` / `createSign` 返回的对象（RSA 等，需再包一层对象方法），
以及 key 为 null 的"随机密钥"分支（随机密钥解不出任何东西，显式报
`IllegalArgumentException: random key (key == null) is not supported`）。

## 5. P 类（纯计算，23 个）：已全部实现

| 实现位置 | 方法 |
| --- | --- |
| JS prelude（`JsPurePrelude.ets`） | md5Encode md5Encode16 base64Encode base64Decode base64DecodeToByteArray hexEncodeToString hexDecodeToString hexDecodeToByteArray encodeURI strToBytes bytesToStr timeFormat timeFormatUTC toURL digestHex digestBase64Str HMacHex HMacBase64 |
| 宿主（`JsHostBridge.ets`，复用 ArkTS 真源） | toNumChapter（BookHelp.stringToInt） randomUUID htmlFormat（HtmlFormatter.formatKeepImg） t2s/s2t（ChineseUtils） |

手写实现的原因：QuickJS 没有 TextEncoder/TextDecoder/btoa/atob/URL，也没有同步摘要 API。
对齐细节：字节用**有符号**值（Rhino 的 `ByteArray` 是 NativeJavaArray over byte[]，`0xFF -> -1`）；
base64 按 Android flags（DEFAULT=0 折行 76+末尾 `\n`、NO_PADDING=1、NO_WRAP=2、CRLF=4、URL_SAFE=8，
默认 flags=2）；`encodeURI` 是 `java.net.URLEncoder`（空格 -> `+`，保留 `[A-Za-z0-9.-*_]`）；
`hexDecode*` 奇数长度抛 `Hex input must contain an even number of characters`；
`toNumChapter` 照抄上游丢中间段的 bug；`toURL` 照抄 `JsURL.origin` 拼整串 URL 的 bug；
`timeFormatUTC` 的 `sh` 是 `SimpleTimeZone` rawOffset（毫秒）；HMAC 空 key 抛 `IllegalArgumentException("Empty key")`。

## 6. E 类（引擎回调，10 个）：传输层已真机验证，语义待接线

契约：`service/jsengine/JsHostBridge.ets` 的 `JsHostEngineCallbacks`。接线方式：**在 Worker 线程内**
实例化引擎对象后 `JsHostBridge.setEngineCallbacks(obj)`（传主线程对象 = 跨线程 = 进程 abort）。

| 契约方法 | 上游（`model/analyzeRule/AnalyzeRule.kt`） | 上游签名 / 返回 | 接线注意 |
| --- | --- | --- | --- |
| `getString(rule)` | `getString(ruleStr, mContent, isUrl)` :291 | `String` | 保留默认 `mContent=null/isUrl=false`；`@js:` 分支会走嵌套 eval（§3） |
| `getStringList(rule)` | `getStringList(rule, mContent, isUrl)` :194 | `List<String>?` | JSON 数组返回 |
| `getElement(rule)` | `getElement(ruleStr)` :380 | `Any?`（jsoup Element） | **返回 outerHTML 字符串**（L2 约定），规则里 `.text()` 需另议 |
| `getElements(rule)` | `getElements(ruleStr)` :419 | `List<Any>` | 同上，字符串数组 |
| `setContent(content)` | `setContent(content, baseUrl=null)` :98 | 返回 `AnalyzeRule`（链式） | 契约返回 void；上游 `java.setContent(x)` 的返回值规则几乎不接 |
| `put(key, value)` | `put(key, value)` :801 | `String` | 上游变量域顺序 chapter→book→ruleData→source |
| `get(key)` | `get(key)` :812 | `String` | 同上 |
| `evalJS(jsStr, result)` | `evalJS(jsStr, result=null)` :832 | `Any?` | 会再次进 JS：本桥用子 context，不会撞守卫 |
| `getSource()` | `getSource()` :871 | `BaseSource?` | 目前返回 JSON/字符串 |
| `getTag()` | `getTag()` :875 | `String?` | 用于日志与 toast 前缀 |

未接线时调用抛 `JsL3UnsupportedError: L3 未实现: 引擎回调未接入...`（上层可统计）。
真机验证（探针桩）：getString/getElements/put/get/getTag/getStringList 全部往返成功，
宿主抛错在 JS 侧拿到同名异常（`ProbeEngineError`），未知方法名保持 `undefined`（对齐 Rhino 的 TypeError）。
**未验证**：真实书源规则上的 E 调用（需 AnalyzeRule 在 Worker 内接线）。

## 7. 已知差异 / 边界（影响面标注）

| 差异 | 影响面 | 说明 |
| --- | --- | --- |
| `encodeURI(str, enc)` 非 UTF-8 字符集（如 GBK）返回 `""` | 检测到 49 次调用中的少数带 charset 参数；具体源未逐个统计 | 上游按该字符集百分号编码。golden 里标了 `knownDivergence` |
| `strToBytes/bytesToStr/base64Decode` 的 charset 参数被忽略（恒 UTF-8） | 同上 | 这些重载在书源里极少用（UTF-8 是默认） |
| `SimpleDateFormat` 只实现 y/M/d/H/m/s/S/a/E；星期与 AM/PM 固定英文 | 用到 `EEE`/`a` 的源会得到英文 | 上游按 `Locale.getDefault()`（中文设备是"星期X/上午"） |
| `toURL` 是 `java.net.URL` 子集（http/https/ftp + 相对解析） | 用 `java.toURL` 的源 | 未知协议/畸形输入抛 `MalformedURLException`（上游同） |
| base64 解码统一成一条宽松路径 | 仅非法输入 | 上游有 Hutool / android.util.Base64 两条路径，合法输入逐字节一致 |
| 对称加密 key 为 null（随机密钥） | `createSymmetricCrypto(t, null)` | 随机密钥无法解密，显式抛 `IllegalArgumentException` |
| 对称加密只支持 AES/DES/DESede 与 ECB/CBC/CTR/OFB/CFB + PKCS5/7/NoPadding | 用 SM4、GCM、ZeroPadding 的源 | 抛 `IllegalArgumentException`（padding）/ `GeneralSecurityException`（算法） |
| `createAsymmetricCrypto` / `createSign` 未实现 | 极少（RSA 签名类源） | 抛 `JsL3UnsupportedError` |
| 子 context 内 `console.log` 不并入外层 logs | 仅调试日志 | 结果值不受影响 |

## 8. 验证

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 离线 golden（P 类） | `testdata/jshost/`：`node extract.mjs <ets> prelude.js && java Oracle.java > golden.json && qjs run-golden.js golden.json prelude.js` | **114 pass / 0 fail / 1 knownDivergence(GBK) / 10 deviceOnly / 125** |
| 真机生产链（主线程） | 探针 HAP（`.refs/jsvm-probe`） | **61 pass / 0 fail**，476 ms，maxIn=200004 / maxOut=200040 |
| 真机生产链（Worker） | 同上 | **61 pass / 0 fail**，489 ms，同 payload |
| 真机对称加密 vs JDK | 探针内嵌 golden（10 transformation × 加密/解密 = 20 断言） | **20/20 逐字节一致**（AES-128/256 CBC/ECB、NoPadding、DES CBC/ECB、DESede CBC/ECB、缺省模式、空串） |
| 离线对称加密接线 | `testdata/jshost/run-sym-wiring.js`（桩掉 `__cipher*`） | **22/22**：transformation 拼接、key/iv 是原始字节还是 base64 解码、加解密方向、`aesEncodeToString` 的上游 bug、null key 报错 |
| 真机嵌套 eval | 探针 `nestedCalls=2` | 数字/字符串两种嵌套都对（子 context 路径） |
| `libohcrypto.so` 是否存在 | `__cryptoInfo()` 真机 | **loaded=true**（`ls /system/lib64` 无权限，dlopen 才能确认） |
| 原生库编译 | `native/build-native.sh` | 通过，NEEDED 只有 `libace_napi.z.so`/`libhilog_ndk.z.so`/`libc.so`（crypto 走 dlopen） |

## 9. 复现

```bash
# 1) 原生库
SDK=.ohos-sdk/linux/26.0.0/native QJS_SRC=.refs/jsengine-case/work/quickjs-2025-09-13 \
  bash harmony/lib/quickjs/native/build-native.sh
# 2) 离线 golden（JDK 21+ 与 host qjs；sym 用例标为 deviceOnly 自动跳过）
cd harmony/lib/quickjs/testdata/jshost
node extract.mjs ../../../../entry/src/main/ets/service/jsengine/JsPurePrelude.ets prelude.js
TZ=Asia/Shanghai java Oracle.java > golden.json
/path/to/qjs run-golden.js golden.json prelude.js
# 3) 真机（探针副本，勿污染主树）：.refs/jsvm-probe/harmony/scripts/build.sh + .refs/sign-hap.sh + hdc install
```
