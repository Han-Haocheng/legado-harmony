/**
 * 上游 help/crypto/AsymmetricCrypto.kt（135 行）1:1 落地：非对称加解密（RSA 为主）。
 *
 * 字段/方法逐项对齐：algorithm / keyAlgorithm / publicKey / privateKey；setPrivateKey(String|ByteArray)、
 * setPublicKey(String|ByteArray)、decrypt/decryptStr/encrypt/encryptHex/encryptBase64/decryptHex/decryptBase64，
 * 以及私有 crypt / rsaEncryptBlockSize / decode 的分块与 hex-or-base64 判定逻辑。
 *
 * 形态差异（ArkTS 无重载 / 无 Any / 无 InputStream）：
 *   - setPrivateKey/setPublicKey(String|ByteArray) 合并为 setPrivateKey(key: Uint8Array | string)（String 走
 *     UTF-8 encodeToByteArray，与上游一致）；返回 this。
 *   - encrypt/decrypt 等 Any 入参收窄为 Uint8Array | string（InputStream 由调用方先读成 Uint8Array；
 *     其它类型上游抛 IllegalArgumentException('Unexpected input type')，本端在类型层拒绝）。
 *   - Boolean? 默认 true 保留：usePublicKey: boolean | null = true，null 走私钥（同上游 == true 判断）。
 *
 * 平台替身（B 档，四档登记见 docs/known-deviations.md「help 批 H4 四档登记」）：
 *   - java.security KeyFactory / KeyPairGenerator / Cipher → @kit.CryptoArchitectureKit：
 *     ① 由 CryptoKeySupport.parseAsymKey 从 PKCS#8 / X.509 DER 解析 RSA 位数或 EC 曲线，给
 *        createAsyKeyGenerator(名).convertKeySync(null|pub, pri|null)；
 *     ② 构造器上游立即 KeyPairGenerator.generateKeyPair()（缺省 RSA3072 / EC P-384），本端**延迟**到
 *        首次缺省密钥 crypt 时生成（同规格、同随机语义；可证范围=set* 路径，失效范围=构造即生成的时机）；
 *     ③ Cipher 规格串按 JCA → 鸿蒙映射：RSA/ECB/PKCS1Padding → RSA<bits>|PKCS1；NoPadding → RSA<bits>|NoPadding；
 *        OAEPWithSHA-2xxAndMGF1Padding → RSA<bits>|PKCS1_OAEP|<md>|MGF1_SHA1（SunJCE 缺省 MGF1 摘要为 SHA-1）；
 *        OAEPPadding → RSA<bits>|PKCS1_OAEP|SHA1|MGF1_SHA1。
 *   - 分块：照抄上游（RSA 加密块 = keySize 减填充开销：OAEP SHA-512/384/256/224 分别 -130/-98/-66/-58，
 *     OAEP SHA-1/OAEPPadding -42，NoPadding keySize，其余 PKCS1 -11；解密块 = keySize），每块新建 Cipher
 *     并 initSync 后 doFinalSync（等价于 JCA 单 Cipher 多次 doFinal 的逐块结果；不依赖 Cipher 复用语义）。
 *   - byte[] → hex/base64/hex-or-base64 复用 help/crypto/CryptoUtils.ets；hex 判定复用 utils/StringExtensions.ets#isHex；
 *     UTF-8 编解码复用 utils/Charsets.ets。
 *
 * 可证范围：RSA-1024/2048 的 PKCS1（单块/多块往返、hex/base64 往返、私钥加密→公钥解密、Unicode 往返）、
 * NoPadding 固定 KAT、OAEP SHA-256 单块/多块往返（cases/help-h4-crypto 场景 asymmetric）。
 * 失效范围：EC/ECIES 等非 RSA 加解密算法抛不支持错误；DSA/Ed25519/SM2 密钥解析抛不支持；
 * 非标准 OAEP 变换拼写（无 dash 等）抛不支持；跨端密文互不可解与否不做对拍（本端密文只在本端解）；
 * 真实 HarmonyOS cryptoFramework 规格串与同步 API 行为未在设备/模拟器执行（replay 用 Node crypto 同形替身）。
 */
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { toHexString, hexToByteArray, toBase64, base64ToByteArray } from './CryptoUtils';
import { AsymmetricKeyInfo, deriveKeyAlgorithm, defaultAsyKeyGenerator, isRsaKeyAlgorithm, parseAsymKey } from './CryptoKeySupport';
import { utf8Encode, forName } from '../../utils/Charsets';
import { isHex } from '../../utils/StringExtensions';

class SelectedAsymKey {
  readonly key: cryptoFramework.Key;
  readonly bits: number;

  constructor(key: cryptoFramework.Key, bits: number) {
    this.key = key;
    this.bits = bits;
  }
}

function harmonyOaepDigest(digestPart: string): string {
  const upper: string = digestPart.toUpperCase();
  if (upper === 'SHA-1' || upper === 'SHA1') {
    return 'SHA1';
  }
  if (upper === 'SHA-224' || upper === 'SHA224') {
    return 'SHA224';
  }
  if (upper === 'SHA-256' || upper === 'SHA256') {
    return 'SHA256';
  }
  if (upper === 'SHA-384' || upper === 'SHA384') {
    return 'SHA384';
  }
  if (upper === 'SHA-512' || upper === 'SHA512') {
    return 'SHA512';
  }
  if (upper === 'MD5') {
    return 'MD5';
  }
  throw new Error('Unsupported OAEP digest: ' + digestPart);
}

export class AsymmetricCrypto {
  private readonly algorithm: string;
  private readonly keyAlgorithm: string;
  private publicKey: cryptoFramework.PubKey | null = null;
  private privateKey: cryptoFramework.PriKey | null = null;
  private publicKeyBits: number = 0;
  private privateKeyBits: number = 0;
  private defaultPublicKey: cryptoFramework.PubKey | null = null;
  private defaultPrivateKey: cryptoFramework.PriKey | null = null;
  private defaultBits: number = 0;

  constructor(algorithm: string) {
    this.algorithm = algorithm;
    this.keyAlgorithm = deriveKeyAlgorithm(algorithm);
    const upper: string = this.keyAlgorithm.toUpperCase();
    if (upper !== 'RSA' && upper !== 'EC') {
      throw new Error('Unsupported key algorithm: ' + this.keyAlgorithm);
    }
  }

  /** 上游 setPrivateKey(ByteArray|String) → 返回 this。 */
  setPrivateKey(key: Uint8Array | string): AsymmetricCrypto {
    const bytes: Uint8Array = typeof key === 'string' ? utf8Encode(key as string) : (key as Uint8Array);
    const info: AsymmetricKeyInfo = parseAsymKey(this.keyAlgorithm, bytes, true);
    const keyBlob: cryptoFramework.DataBlob = { data: bytes };
    const pair: cryptoFramework.KeyPair = cryptoFramework.createAsyKeyGenerator(info.generatorName)
      .convertKeySync(null, keyBlob);
    this.privateKey = pair.priKey;
    this.privateKeyBits = info.bits;
    return this;
  }

  /** 上游 setPublicKey(ByteArray|String) → 返回 this。 */
  setPublicKey(key: Uint8Array | string): AsymmetricCrypto {
    const bytes: Uint8Array = typeof key === 'string' ? utf8Encode(key as string) : (key as Uint8Array);
    const info: AsymmetricKeyInfo = parseAsymKey(this.keyAlgorithm, bytes, false);
    const keyBlob: cryptoFramework.DataBlob = { data: bytes };
    const pair: cryptoFramework.KeyPair = cryptoFramework.createAsyKeyGenerator(info.generatorName)
      .convertKeySync(keyBlob, null);
    this.publicKey = pair.pubKey;
    this.publicKeyBits = info.bits;
    return this;
  }

  private ensureDefaultKeys(): void {
    if (this.defaultPublicKey !== null && this.defaultPrivateKey !== null) {
      return;
    }
    const info: AsymmetricKeyInfo = defaultAsyKeyGenerator(this.keyAlgorithm);
    const generator = cryptoFramework.createAsyKeyGenerator(info.generatorName);
    const pair: cryptoFramework.KeyPair = generator.generateKeyPairSync();
    this.defaultPublicKey = pair.pubKey;
    this.defaultPrivateKey = pair.priKey;
    this.defaultBits = info.bits;
  }

  /** 上游 key(usePublicKey: Boolean?)：== true 用公钥，否则私钥。 */
  private resolveKey(usePublicKey: boolean | null): SelectedAsymKey {
    if (usePublicKey === true) {
      if (this.publicKey !== null) {
        return new SelectedAsymKey(this.publicKey, this.publicKeyBits);
      }
      this.ensureDefaultKeys();
      if (this.defaultPublicKey === null) {
        throw new Error('Default public key generation failed');
      }
      return new SelectedAsymKey(this.defaultPublicKey, this.defaultBits);
    }
    if (this.privateKey !== null) {
      return new SelectedAsymKey(this.privateKey, this.privateKeyBits);
    }
    this.ensureDefaultKeys();
    if (this.defaultPrivateKey === null) {
      throw new Error('Default private key generation failed');
    }
    return new SelectedAsymKey(this.defaultPrivateKey, this.defaultBits);
  }

  /** 上游 rsaEncryptBlockSize(keySize)：按变换串里的 OAEP 摘要/NoPadding 扣减填充开销。 */
  private rsaEncryptBlockSize(keySize: number): number {
    const lower: string = this.algorithm.toLowerCase();
    if (lower.indexOf('oaepwithsha-512') >= 0) {
      return keySize - 2 * 64 - 2;
    }
    if (lower.indexOf('oaepwithsha-384') >= 0) {
      return keySize - 2 * 48 - 2;
    }
    if (lower.indexOf('oaepwithsha-256') >= 0) {
      return keySize - 2 * 32 - 2;
    }
    if (lower.indexOf('oaepwithsha-224') >= 0) {
      return keySize - 2 * 28 - 2;
    }
    if (lower.indexOf('oaepwithsha-1') >= 0 || lower.indexOf('oaeppadding') >= 0) {
      return keySize - 42;
    }
    if (lower.indexOf('nopadding') >= 0) {
      return keySize;
    }
    return keySize - 11;
  }

  /** JCA 变换串 → 鸿蒙 createCipher 规格串（按实际密钥位数带长度）。 */
  private harmonyTransformation(bits: number): string {
    const parts: string[] = this.algorithm.split('/');
    const name: string = parts[0].toUpperCase();
    if (name !== 'RSA') {
      throw new Error('Unsupported asymmetric cipher algorithm: ' + this.algorithm);
    }
    const padding: string = parts.length > 2 ? parts[2].toUpperCase() : 'PKCS1PADDING';
    const prefix: string = 'RSA' + String(bits);
    if (padding === 'PKCS1PADDING' || padding === 'PKCS1') {
      return prefix + '|PKCS1';
    }
    if (padding === 'NOPADDING') {
      return prefix + '|NoPadding';
    }
    if (padding === 'OAEPPADDING') {
      return prefix + '|PKCS1_OAEP|SHA1|MGF1_SHA1';
    }
    if (padding.indexOf('OAEPWITH') === 0 && padding.length > 22 &&
      padding.substring(padding.length - 14) === 'ANDMGF1PADDING') {
      const digestPart: string = padding.substring(8, padding.length - 14);
      return prefix + '|PKCS1_OAEP|' + harmonyOaepDigest(digestPart) + '|MGF1_SHA1';
    }
    throw new Error('Unsupported asymmetric cipher padding: ' + padding);
  }

  private doFinalChunk(data: Uint8Array, offset: number, length: number, key: cryptoFramework.Key,
    mode: cryptoFramework.CryptoMode, bits: number): Uint8Array {
    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher(this.harmonyTransformation(bits));
    cipher.initSync(mode, key, null);
    const slice: Uint8Array = data.slice(offset, offset + length);
    const input: cryptoFramework.DataBlob = { data: slice };
    const output: cryptoFramework.DataBlob = cipher.doFinalSync(input);
    return output.data;
  }

  /** 上游 crypt(data, usePublicKey, mode)：RSA 按密钥字节长度分块，非 RSA 直接 doFinal。 */
  private crypt(data: Uint8Array, usePublicKey: boolean | null, mode: cryptoFramework.CryptoMode): Uint8Array {
    const selected: SelectedAsymKey = this.resolveKey(usePublicKey);
    const bits: number = selected.bits;
    if (!isRsaKeyAlgorithm(this.keyAlgorithm)) {
      return this.doFinalChunk(data, 0, data.length, selected.key, mode, bits);
    }
    const keySize: number = Math.floor((bits + 7) / 8);
    const blockSize: number = mode === cryptoFramework.CryptoMode.DECRYPT_MODE
      ? keySize : this.rsaEncryptBlockSize(keySize);
    if (data.length <= blockSize) {
      return this.doFinalChunk(data, 0, data.length, selected.key, mode, bits);
    }
    const chunks: Uint8Array[] = [];
    let total: number = 0;
    let offset: number = 0;
    while (offset < data.length) {
      const len: number = Math.min(blockSize, data.length - offset);
      const part: Uint8Array = this.doFinalChunk(data, offset, len, selected.key, mode, bits);
      chunks.push(part);
      total += part.length;
      offset += blockSize;
    }
    const out: Uint8Array = new Uint8Array(total);
    let position: number = 0;
    for (let i: number = 0; i < chunks.length; i++) {
      out.set(chunks[i], position);
      position += chunks[i].length;
    }
    return out;
  }

  /** 上游 decode(data: String)：偶数长度全 hex 字符走 hex，否则走 base64（Hutool 宽容）。 */
  private decode(data: string): Uint8Array {
    if (data.length % 2 === 0 && isHex(data)) {
      return hexToByteArray(data);
    }
    return base64ToByteArray(data);
  }

  /** 上游 decrypt(data, usePublicKey = true)。 */
  decrypt(data: Uint8Array | string, usePublicKey: boolean | null = true): Uint8Array {
    if (typeof data === 'string') {
      return this.crypt(this.decode(data as string), usePublicKey, cryptoFramework.CryptoMode.DECRYPT_MODE);
    }
    return this.crypt(data as Uint8Array, usePublicKey, cryptoFramework.CryptoMode.DECRYPT_MODE);
  }

  /** 上游 decryptStr(data, usePublicKey = true)：解密后按 UTF-8 解码。 */
  decryptStr(data: Uint8Array | string, usePublicKey: boolean | null = true): string {
    return forName('UTF-8').decode(this.decrypt(data, usePublicKey));
  }

  /** 上游 encrypt(data, usePublicKey = true)：String 走 UTF-8。 */
  encrypt(data: Uint8Array | string, usePublicKey: boolean | null = true): Uint8Array {
    const bytes: Uint8Array = typeof data === 'string' ? utf8Encode(data as string) : (data as Uint8Array);
    return this.crypt(bytes, usePublicKey, cryptoFramework.CryptoMode.ENCRYPT_MODE);
  }

  /** 上游 encryptHex(data, usePublicKey = true)。 */
  encryptHex(data: Uint8Array | string, usePublicKey: boolean | null = true): string {
    return toHexString(this.encrypt(data, usePublicKey));
  }

  /** 上游 encryptBase64(data, usePublicKey = true)。 */
  encryptBase64(data: Uint8Array | string, usePublicKey: boolean | null = true): string {
    return toBase64(this.encrypt(data, usePublicKey));
  }

  /** 上游 decryptHex(data, usePublicKey = true)：显式按 hex 解码。 */
  decryptHex(data: string, usePublicKey: boolean | null = true): Uint8Array {
    return this.crypt(hexToByteArray(data), usePublicKey, cryptoFramework.CryptoMode.DECRYPT_MODE);
  }

  /** 上游 decryptBase64(data, usePublicKey = true)：显式按 base64 解码。 */
  decryptBase64(data: string, usePublicKey: boolean | null = true): Uint8Array {
    return this.crypt(base64ToByteArray(data), usePublicKey, cryptoFramework.CryptoMode.DECRYPT_MODE);
  }
}
