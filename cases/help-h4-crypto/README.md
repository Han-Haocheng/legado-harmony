# help-h4-crypto（逻辑层 1:1 · help 其它域批 H4：加解密 5 文件）

来源：任务卡 #736（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H4）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-736-help-h4`。上游路径前缀 `app/src/main/java/io/legado/app/help/`，产品路径前缀 `entry/src/main/ets/help/`。

## 被测面（5 目标 + 1 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `crypto/CryptoUtils.kt` | 55 | `help/crypto/CryptoUtils.ets` | `toHexString` / `hexToByteArray` / `toBase64` / `base64ToByteArray`（Hutool 宽容解码）/ `digest` / `hmac` |
| `crypto/SymmetricCryptoAndroid.kt` | 109 | `help/crypto/SymmetricCryptoAndroid.ets` | 对称加解密基类：`setIv` / `encrypt` / `decrypt` / `encryptBase64` / `decryptStr` / `encryptHex` / `decryptHex` / `decryptBase64` / `encryptStr`；AES/DES/DESede/SM4 变换与密钥规范化 |
| `crypto/AsymmetricCrypto.kt` | 135 | `help/crypto/AsymmetricCrypto.ets` | 非对称加解密：`setPrivateKey` / `setPublicKey` / `decrypt` / `decryptStr` / `encrypt` / `encryptHex` / `encryptBase64` / `decryptHex` / `decryptBase64`；RSA 分块（PKCS1/OAEP/NoPadding）、hex-or-base64 自动判定 |
| `crypto/Sign.kt` | 70 | `help/crypto/Sign.ets` | 签名验签：`setPrivateKey` / `setPublicKey` / `sign` / `signHex` / `verify`；RSA PKCS1 与 ECDSA |
| `storage/BackupAES.kt` | 10 | `help/storage/BackupAES.ets` | 备份 AES：继承 `SymmetricCryptoAndroid`，密钥 = MD5(本地密码) 32 位小写 hex 字符串的 UTF-8 前 16 字节 |
| `utils/MD5Utils.kt`（上游依赖） | 25 | `utils/MD5Utils.ets`（既有 canonical） | 闭包真身参与 golden 编译；产品侧 `md5Encode` 复用既有实现，不重写 |

本地辅助文件（非上游）：`help/crypto/CryptoKeySupport.ets` —— PKCS#8 / X.509 DER 解析出 RSA 模数位数 / EC 曲线名，给出鸿蒙 `AsyKeyGenerator` 规格名；以及 `keyAlgorithm` 派生（逐字对齐上游 `substringBefore('/')` + 最后一个 `with` + `ECDSA→EC`）。

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 6 个上游 pin 文件（5 目标 + `utils/MD5Utils.kt`），0 个 stub 预置在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`（两次 stdout 逐字节一致）；5 场景 / 111 项 |
| golden sha256 | `23d20143ccf22eb12ab7f0dc56a9fe43f7aa37bd3cb051c0338b480acc5d285b` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（111/111 项、5/5 场景）、`missingScenarios=0`、`totalItems=111` |
| case | `pass=true counts={pass:3,warn:0,fail:0,skip:0}`（prepare / replay / fidelity 三 stage 全 PASS） |
| 产品依赖钉 | `prepare.mjs` 12 条（6 目标 + `utils/Crypto.ets` + 重放依赖 `Charsets` / `EncoderUtils` / `StringExtensions` / `kt/KtText` / `MD5Utils`），`check-case-pin-drift --changed` PASS |

## 场景表（5 场景 / 111 项 KAT 固定向量）

| 场景 | 项 | 断言 |
|---|---:|---|
| `cryptoUtils` | 40 | hex 往返（空/大小写/偶数长度校验错文/非法字符抛错）；Base64 编码 5 例；Base64 解码 6 例（标准/缺填充 2 例/URL-safe/空白/空串）；digest 8 例（MD5/SHA-1/SHA-256/SHA-512、别名、空串、二进制、InputStream 折叠）；hmac 9 例（HmacSHA256/SHA1/MD5/SHA512/SHA384、超块长 key RFC4231 case6、空数据、空 key 抛错与文案）；`utils/Crypto` 收口对拍 4 例 |
| `symmetric` | 25 | AES-ECB 默认/KAT（PKCS5）/NoPadding（含非法长度抛错）；AES-CBC 固定 IV（含 setIv 返回 this、base64）；hex/base64 自动判定 6 例；`encrypt(Base64|bytes|InputStream|charset)`；charset UTF-8/ISO-8859-1；key=null 随机密钥往返；3DES-ECB/CBC + 密钥截断；AES-CBC base64 解密 |
| `backupAes` | 5 | password=test-password 密文 KAT、往返；password=null 密文 KAT；空串与 null 同值；second-password 密文 KAT |
| `asymmetric` | 21 | RSA-2048 PKCS1 往返/长度 256/多块 600→768/hex/base64/decryptHex/decryptBase64/私钥加密→公钥解密/Unicode 往返；RSA-1024 长度 128 + 往返；NoPadding 256 字节固定 KAT + 解密回读；OAEP SHA-256 往返/长度/多块 400→768；非法字符串密钥抛错；构造器创建 |
| `sign` | 20 | 无密钥错误文案 2 例；set* 返回 this；RSA-2048 的 SHA256/SHA1/SHA384/SHA512/MD5 PKCS1 确定性签名 KAT；验签 true / 篡改数据 false / 篡改签名 false；sign(ByteArray/InputStream) 同值；RSA-1024 签名验签；ECDSA P-256 与 P-384 签名→验签 true、篡改数据 false、签名非空 |

## 平台替身与证据边界（help 批 H4 四档登记，登记见 `docs/known-deviations.md`「help 批 H4 四档登记」）

- **统一替身口径（B 档）**：JCA `MessageDigest` / `Mac` / `Cipher` / `KeyGenerator` / `KeyFactory` / `Signature` / `KeyPairGenerator` → `@kit.CryptoArchitectureKit` 同步接口（`createMd` / `createMac` / `createSymKeyGenerator` / `createAsyKeyGenerator` / `createCipher` / `createSign` / `createVerify` 的 `*Sync` 形态）；JDK/JCA 规格串 → 鸿蒙规格串按 `安全规格表`（AES128/192/256、DES64、3DES192、SM4_128 | ECB/CBC/CTR/OFB/CFB | PKCS5/PKCS7/NoPadding；`RSA<bits>|PKCS1` / `|NoPadding` / `|PKCS1_OAEP|<md>|MGF1_SHA1`；`<md>withRSA` → `RSA<bits>|PKCS1|<md>`，`<md>withECDSA` → `ECC<bits>|<md>`）。
- **CryptoUtils**：`kotlin.io.encoding.Base64` 编码复用 `utils/EncoderUtils.ets#base64Encode`（`BASE64_NO_WRAP`）；Hutool 宽容解码按 `Base64Decoder` 语义（忽略非字母表字符与 `=`、`-`/`_`→`+`/`/`、余 1 字符丢弃、缺填充补齐）后复用 `EncoderUtils.base64DecodeToByteArray`。**可证范围**：场景 `cryptoUtils` 40 项；**失效范围**：golden 侧 Hutool 用共享 stub `cases/_shared-stubs/hutool/cn/hutool/core/codec/Base64.java`（对非法字符抛错，与真实 Hutool 5.8.22 源码的「忽略非法字符」在非法输入上不同，故 KAT 只取合法/缺填充/URL-safe/空白输入）；未覆盖的 JCA 算法名（如 SHA-512/256）抛错；`digest(algorithm, InputStream)` 折叠为 `digest(algorithm, Uint8Array)`（不建模流式分块）。
- **SymmetricCryptoAndroid**：**可证范围**：AES/DESede（+ DES 映射已写但未进 KAT，见下）的 ECB/CBC + PKCS5/PKCS7/NoPadding、密钥截断、key=null 随机密钥往返、UTF-8/ISO-8859-1 charset；**失效范围**：GCM/CCM/XTS 未实现（上游用 `IvParameterSpec`，GCM/CCM 本就需专用参数）；DES 未进 KAT（Node/OpenSSL 3 默认 provider 不提供单 DES，replay 替身行为不可用；产品映射 `DES64` 依鸿蒙短信规格表保留但未被 golden 覆盖）；非 UTF-8/US-ASCII/ISO-8859-1 charset 抛不支持；短于标准长度的 DES/DESede 密钥抛错；CBC 未 setIv 时行为未进 KAT（JVM 缺省随机 IV、鸿蒙要求显式 IV）。
- **AsymmetricCrypto**：**可证范围**：RSA-1024/2048 PKCS1、NoPadding 固定 KAT、OAEP SHA-256 单块/多块往返与分块长度；**失效范围**：EC/ECIES 等非 RSA 加密算法抛错；DSA/Ed25519/SM2/非标准 OAEP 拼写抛错；构造器缺省密钥对由「构造时生成」改为「首次使用缺省密钥时生成」（golden 只断言构造成功，set* 路径行为一致，**不等同**于原实现的随机密钥时机）；`OAEPWithSHA-*AndMGF1Padding` 映射到鸿蒙 `PKCS1_OAEP|<md>|MGF1_SHA1`（对齐 SunJCE 缺省 MGF1=SHA-1）；replay 的 Node 替身只用单一 `oaepHash`，不建模 md 与 MGF1 摘要分离（golden 侧为 JVM 真 JCA，往返/长度一致）。
- **Sign**：**可证范围**：RSA PKCS1（SHA256/SHA384/SHA512/SHA1/MD5）确定性签名 KAT 与验签、篡改拒绝；ECDSA P-256/P-384 往返；**失效范围**：RSASSA-PSS/DSA/SM2/Ed25519 未映射；PSS 盐长与参数配置未实现；JCA `SignatureException` 异常类型与平台 `BusinessError` 不逐类对拍；错误文案保留 `requireNotNull` 文本（按 Error.message 对拍，不按异常类名）。
- **BackupAES**：`LocalConfig.password` 在产品侧读 `help/config/LocalConfig.ets`（#728 H3 落地）；golden 侧 LocalConfig 为最小 stub（`var password: String?`，只覆盖 BackupAES 读取面）。**可证范围**：场景 `backupAes` 5 项；**失效范围**：真实 SharedPreferences/DataStore 持久化与并发不在本 case（由 `cases/help-h3-localconfig` 覆盖）。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 5 个目标 Kotlin 文件 + 上游 `MD5Utils.kt` 经 kotlinc 编译在 JVM 真 JCA 上执行；边界 stub 只在 `manual-extractions.json`（`androidx.annotation.Keep` / `cn.hutool.core.codec.Base64` 共享 stub / `io.legado.app.utils.isHex` / `LocalConfig`）。**golden 基于上述 stub，不等同于真实 Android 运行时等价；测试密钥为公开 KAT 固定向量，不进 golden/README，不代表应用密钥。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（`@kit.CryptoArchitectureKit` 用 Node crypto 同步同形替身、`@kit.ArkTS` TextDecoder 替身、LocalConfig 内存替身，见 `cases/_shared-stubs/help-h4/replay/`），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**；真实 HarmonyOS cryptoFramework 规格串与同步 API 行为未在设备/模拟器执行（由 Lead 构建与后续设备点检覆盖）。
- **替换即删除**：`utils/Crypto.ets` 原内联 SHA-256（sha256Words/rotr/SHA256_K/utf8Bytes）同 PR 删除，`sha256`/`sha256Bytes` 改委托 `help/crypto/CryptoUtils.ets#digest` + `utils/Charsets.ets#utf8Encode`；`cases/help-h4-crypto` 场景 c37–c40 对拍。旧函数签名/输出契约不变。
- **转写面**：5/5 目标文件全部转写，无未转文件；辅助代码：`CryptoKeySupport.ets`（非上游，DER 解析 + 算法名派生）；`utils/Crypto.ets` 收口为转发。

## 复现

```bash
node cases/help-h4-crypto/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/help-h4-crypto/closure --main .tmp-work/refs/help-h4-crypto/closure/Main.kt --manual-extractions cases/help-h4-crypto/manual-extractions.json --out out/case/help-h4-crypto/golden --json
node --experimental-strip-types cases/help-h4-crypto/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h4-crypto/golden.json --actual out/case/help-h4-crypto/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/crypto/CryptoUtils.ets` | `b5d5b0fd84ecbf97c3dbf3291c584b3f2dc016648e124af34e0064db5475b700` |
| `entry/src/main/ets/help/crypto/CryptoKeySupport.ets` | `5e03b5a29922f1c111d1cb070a2bbb89be359f3611cfd1a0b2481a62651c3bfe` |
| `entry/src/main/ets/help/crypto/SymmetricCryptoAndroid.ets` | `79e59414865e38b5bb9550884f5551cf769c1a12711f4e68df03c01f446e0524` |
| `entry/src/main/ets/help/crypto/AsymmetricCrypto.ets` | `64d006eca581f2fdab7d7362c28837abe71c30154cf303efb1f3c898107852f5` |
| `entry/src/main/ets/help/crypto/Sign.ets` | `7f67de4a89643020d43d457a7cc2bdf36fb602fd09ba3d75301064c130543355` |
| `entry/src/main/ets/help/storage/BackupAES.ets` | `dbd45426ba394e9057e7bddd185e7048d4ccb234b27f0ba9dbcbfe35b13e064a` |
| `entry/src/main/ets/utils/Crypto.ets` | `e9b124057f29658374045a4985bdc35e2c6d18a0dd0feb15660e527c8939bfac` |
| `cases/help-h4-crypto/golden.json` | `23d20143ccf22eb12ab7f0dc56a9fe43f7aa37bd3cb051c0338b480acc5d285b` |
| `cases/help-h4-crypto/actual.json` | `3e641cdbef93dd62625be2ff5e84223c5703e3f0b87b16e0baa816b843cf4e21` |
| `cases/help-h4-crypto/harness/Main.kt` | `1b19b2afe2acce1d805842e4758295e5d9bf5d188fe54d84cba58046bb06aed7` |
| `cases/help-h4-crypto/src/scenarios.ts` | `0acdb9e8f30dae6bfc60a1fb4f1bc783ce4bb5a42d749d2bf2e5b6be2594a8d0` |
| `cases/help-h4-crypto/src/prepare.mjs` | `a861c4180bc40b8f89a0493a801030acda6bd840e29ec5ce9e738ea314979824` |
| `cases/help-h4-crypto/manual-extractions.json` | `dad3259d2ac85362955469b2224f0d6d8d9be9740169d6e4cd81d3a3c6238b52` |
