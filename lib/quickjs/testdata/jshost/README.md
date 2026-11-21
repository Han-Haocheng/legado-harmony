# L3 宿主桥 golden（jsbridge 门禁）

上游：`help/JsExtensions.kt`、`help/JsEncodeUtils.kt`、`help/crypto/{SymmetricCryptoAndroid,CryptoUtils}.kt`、
`utils/{EncoderUtils,JsURL,MD5Utils}.kt`。实现：`lib/quickjs/native/bridge.c` +
`entry/src/main/ets/service/jsengine/{JsPurePrelude,JsHostBridge}.ets`。

## 文件

| 文件 | 作用 |
| --- | --- |
| `prelude.generated.js` | 从 `JsPurePrelude.ets` 抽出的 JS（`extract.mjs` 生成，便于阅读/比对；门禁每次重新生成） |
| `golden.json` | **JDK oracle** 生成的期望值（`Oracle.java`），125 条：P 类 114 + 1 条 knownDivergence + 10 条 deviceOnly(sym) |
| `Oracle.java` | 期望值来源：`MessageDigest`/`Mac`/`URLEncoder`/`SimpleDateFormat`/`java.net.URL`/`Cipher` 的真实现；`android.util.Base64` 的 flag 语义按 Android 文档复刻 |
| `run-golden.js` | host qjs 里的重放器：加载 prelude，逐条比对，`FAIL` 行 + 计数 + 退出码 |
| `run-sym-wiring.js` | 对称加密 18 个 `@Deprecated` 包装的**参数接线**离线校验（桩掉 `__cipher*`，检查 transformation/key/iv 是原始字节还是 base64 解码、加解密方向、上游 bug 是否照抄），23 断言 |
| `extract.mjs` | 从 `.ets` 的模板字符串里抽出 JS |
| `gen-sym-golden.mjs` | 从 golden.json 抽出 `fn=sym` 用例，生成探针用的 ArkTS 常量 |

## 复跑

```bash
node extract.mjs ../../../../entry/src/main/ets/service/jsengine/JsPurePrelude.ets prelude.js
TZ=Asia/Shanghai java Oracle.java > golden.json
qjs run-golden.js golden.json prelude.js       # 期望：pass=114 fail=0 knownDivergence=1 deviceOnly=10
qjs run-sym-wiring.js prelude.js              # 期望：SYM-WIRING pass=22 fail=0
```

## 口径

- `knownDivergence`：已记录的差异（目前只有 GBK 的 `encodeURI`），不计入 pass/fail，但必须留在文件里。
- `deviceOnly`：对称加密只能在真机上跑（依赖 `libohcrypto.so`）。真机侧由探针套件
  （`.refs/jsvm-probe` 的 `ProbeSuite.ets`）用同一批用例与 JDK oracle 逐字节比对。
- 时间相关用例需要 `TZ=Asia/Shanghai`（JDK 与 qjs 两侧同一时区）。
