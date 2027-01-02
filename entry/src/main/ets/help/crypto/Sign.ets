/**
 * 上游 help/crypto/Sign.kt（70 行）1:1 落地：签名 / 验签工具。
 *
 * 字段/方法逐项对齐：algorithm / keyAlgorithm / privateKey / publicKey；
 * setPrivateKey(String|ByteArray)、setPublicKey(String|ByteArray)、sign / signHex / verify。
 *
 * 形态差异（ArkTS 无重载 / 无 InputStream）：
 *   - setPrivateKey/setPublicKey(String|ByteArray) 合并为 setPrivateKey(key: Uint8Array | string) / setPublicKey(...)；
 *     String 走 UTF-8 encodeToByteArray（同上游 encodeToByteArray()）。
 *   - sign(ByteArray|String|InputStream) 合并为 sign(data: Uint8Array | string)；signHex 同理。
 *   - verify 只保留 ByteArray 重载（上游也只有 ByteArray）。
 *
 * 平台替身（B 档，四档登记见 docs/known-deviations.md「help 批 H4 四档登记」）：
 *   - java.security KeyFactory / Signature → @kit.CryptoArchitectureKit：
 *     ① 密钥解析走 CryptoKeySupport.parseAsymKey（PKCS#8 私钥 / X.509 公钥 DER），
 *        createAsyKeyGenerator(名).convertKeySync(null|pub, pri|null)；
 *     ② 算法串映射：JCA `<摘要>withRSA` → RSA<bits>|PKCS1|<摘要>；`<摘要>withECDSA` → ECC<bits>|<摘要>；
 *        createSign/createVerify(名).initSync(key).signSync(data) / verifySync(data, signature)；
 *        每调用新建 Sign/Verify 实例（文档：Sign 不支持重复 initSync，上游也是每次 Signature.getInstance）。
 *   - 空密钥错误文案照抄上游 requireNotNull：'Private key is required for signing' /
 *     'Public key is required for verification'（ArkTS 抛 Error，message 相同）。
 *   - byte[] → hex 复用 help/crypto/CryptoUtils.ets；UTF-8 编码复用 utils/Charsets.ets。
 *
 * 可证范围：RSA-1024/2048 的 SHA256/SHA384/SHA512/SHA1/MD5 with RSA 签名确定性 KAT + 验签（含篡改数据/篡改
 * 签名）、ECDSA P-256/P-384 签名→验签往返与篡改数据拒绝（cases/help-h4-crypto 场景 sign）。
 * 失效范围：DSA / SM2 / Ed25519 / PSS（RSASSA-PSS）等未映射算法抛不支持；PSS 盐长/参数配置未实现；
 * 签名异常类型（JCA SignatureException → 平台 BusinessError）不做逐类对拍；真实 HarmonyOS 行为未设备执行
 * （replay 用 Node crypto 同形替身）。
 */
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { toHexString } from './CryptoUtils';
import { AsymmetricKeyInfo, deriveKeyAlgorithm, parseAsymKey } from './CryptoKeySupport';
import { utf8Encode } from '../../utils/Charsets';

function normalizeSignatureDigest(digestPart: string): string {
  const upper: string = digestPart.toUpperCase();
  if (upper === 'MD5') {
    return 'MD5';
  }
  if (upper === 'SHA' || upper === 'SHA1' || upper === 'SHA-1') {
    return 'SHA1';
  }
  if (upper === 'SHA224' || upper === 'SHA-224') {
    return 'SHA224';
  }
  if (upper === 'SHA256' || upper === 'SHA-256') {
    return 'SHA256';
  }
  if (upper === 'SHA384' || upper === 'SHA-384') {
    return 'SHA384';
  }
  if (upper === 'SHA512' || upper === 'SHA-512') {
    return 'SHA512';
  }
  throw new Error('Unsupported signature digest: ' + digestPart);
}

export class Sign {
  private readonly algorithm: string;
  private readonly keyAlgorithm: string;
  private privateKey: cryptoFramework.PriKey | null = null;
  private publicKey: cryptoFramework.PubKey | null = null;
  private privateKeyBits: number = 0;
  private publicKeyBits: number = 0;

  constructor(algorithm: string) {
    this.algorithm = algorithm;
    this.keyAlgorithm = deriveKeyAlgorithm(algorithm);
  }

  /** 上游 setPrivateKey(ByteArray|String) → 返回 this。 */
  setPrivateKey(key: Uint8Array | string): Sign {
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
  setPublicKey(key: Uint8Array | string): Sign {
    const bytes: Uint8Array = typeof key === 'string' ? utf8Encode(key as string) : (key as Uint8Array);
    const info: AsymmetricKeyInfo = parseAsymKey(this.keyAlgorithm, bytes, false);
    const keyBlob: cryptoFramework.DataBlob = { data: bytes };
    const pair: cryptoFramework.KeyPair = cryptoFramework.createAsyKeyGenerator(info.generatorName)
      .convertKeySync(keyBlob, null);
    this.publicKey = pair.pubKey;
    this.publicKeyBits = info.bits;
    return this;
  }

  /** JCA 签名算法名 → 鸿蒙 createSign/createVerify 规格串。 */
  private harmonySignAlgorithm(bits: number): string {
    const lower: string = this.algorithm.toLowerCase();
    const separator: number = lower.lastIndexOf('with');
    if (separator < 0) {
      throw new Error('Unsupported signature algorithm: ' + this.algorithm);
    }
    const digestPart: string = this.algorithm.substring(0, separator);
    const digest: string = normalizeSignatureDigest(digestPart);
    const keyAlg: string = this.keyAlgorithm.toUpperCase();
    if (keyAlg === 'RSA') {
      return 'RSA' + String(bits) + '|PKCS1|' + digest;
    }
    if (keyAlg === 'EC') {
      return 'ECC' + String(bits) + '|' + digest;
    }
    throw new Error('Unsupported key algorithm: ' + this.keyAlgorithm);
  }

  /** 上游 sign(data: ByteArray|String|InputStream)。 */
  sign(data: Uint8Array | string): Uint8Array {
    if (this.privateKey === null) {
      throw new Error('Private key is required for signing');
    }
    const bytes: Uint8Array = typeof data === 'string' ? utf8Encode(data as string) : (data as Uint8Array);
    const signer = cryptoFramework.createSign(this.harmonySignAlgorithm(this.privateKeyBits));
    signer.initSync(this.privateKey);
    const input: cryptoFramework.DataBlob = { data: bytes };
    const result: cryptoFramework.DataBlob = signer.signSync(input);
    return result.data;
  }

  /** 上游 signHex(data: ByteArray|String|InputStream)。 */
  signHex(data: Uint8Array | string): string {
    return toHexString(this.sign(data));
  }

  /** 上游 verify(data: ByteArray, signature: ByteArray): Boolean。 */
  verify(data: Uint8Array, signature: Uint8Array): boolean {
    if (this.publicKey === null) {
      throw new Error('Public key is required for verification');
    }
    const verifier = cryptoFramework.createVerify(this.harmonySignAlgorithm(this.publicKeyBits));
    verifier.initSync(this.publicKey);
    const dataBlob: cryptoFramework.DataBlob = { data: data };
    const signatureBlob: cryptoFramework.DataBlob = { data: signature };
    return verifier.verifySync(dataBlob, signatureBlob);
  }
}
