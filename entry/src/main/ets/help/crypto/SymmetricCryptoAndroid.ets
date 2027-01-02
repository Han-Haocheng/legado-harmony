/**
 * 上游 help/crypto/SymmetricCryptoAndroid.kt（109 行）1:1 落地：对称加解密（AES/DES/DESede/SM4）。
 *
 * 字段/方法逐项对齐：algorithm / transformation / keyAlgorithm / secretKey / iv；
 * setIv / encrypt / decrypt / encryptBase64 / decrypt / decryptStr / encryptHex / decryptHex /
 * decryptBase64 / encryptStr。
 *
 * 形态差异（ArkTS 无重载、无 InputStream、无 java.nio.charset.Charset）：
 *   - encrypt(ByteArray) / encrypt(String) / encrypt(InputStream) 合并为 encrypt(data: Uint8Array | string, charset?: string | null)
 *     （InputStream 由调用方先读成 Uint8Array；String 重载仍走默认 UTF-8，两参重载走 charset 名）。
 *   - encryptBase64(ByteArray|String|InputStream) 及两个 charset 重载合并为 encryptBase64(data, charset?)。
 *   - decrypt(ByteArray|String|InputStream) 合并为 decrypt(data)；decryptStr / encryptHex / encryptStr 同理。
 *   - Charset 对象 → charset 名字符串；支持 UTF-8 / US-ASCII / ISO-8859-1，其余抛不支持错误
 *     （上游 java.nio.charset.Charset 支持的 GBK/UTF-16 等不在本替身可证范围）。
 *
 * 平台替身（B 档，四档登记见 docs/known-deviations.md「help 批 H4 四档登记」）：
 *   - JCA Cipher / KeyGenerator / SecretKeySpec / IvParameterSpec → @kit.CryptoArchitectureKit 同步接口：
 *     createSymKeyGenerator(规格名).convertKeySync / generateSymKeySync + createCipher(鸿蒙规格串).initSync/doFinalSync。
 *   - JCA 规格串到鸿蒙规格串映射：算法名 + 密钥位数（AES128/AES192/AES256、DES64、3DES192、SM4_128）|
 *     ECB/CBC/CTR/OFB/CFB | PKCS5/PKCS7/NoPadding；GCM/CCM/XTS 与未知填充抛不支持错误（上游用
 *     IvParameterSpec，GCM/CCM 本来也需 GCMParameterSpec，不在本路径）。
 *   - 密钥规范化照抄上游：DES >8 字节截前 8，DESede >24 字节截前 24；key == null 时按 KeyGenerator
 *     默认规格随机生成（AES128 / DES64 / 3DES192 / SM4_128）。
 *   - byte[] → hex/base64 复用 help/crypto/CryptoUtils.ets；UTF-8 编解码复用 utils/Charsets.ets。
 *
 * 可证范围：AES/DES/DESede 的 ECB/CBC + PKCS5/PKCS7/NoPadding（含 CBC IV、setIv 返回 this、
 * 密钥截断、key==null 随机密钥往返、charset UTF-8/ISO-8859-1）；map 见 cases/help-h4-crypto 场景 symmetric。
 * 失效范围：GCM/CCM/XTS/CTR/OFB/CFB 未在 KAT 覆盖（映射保留但只按文档规格串拼装）；JGK/UTF-16
 * 等非 UTF-8 编码抛不支持；短于标准长度的 DES/DESede 密钥抛错而非 JCA 宽松处理；真实平台行为
 * 以 HarmonyOS cryptoFramework 规格为准（replay 用 Node crypto 同形界面对拍）。
 */
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { toHexString, hexToByteArray, toBase64, base64ToByteArray } from './CryptoUtils';
import { utf8Encode, forName } from '../../utils/Charsets';
import { isHex } from '../../utils/StringExtensions';

function keyAlgorithmOf(algorithm: string): string {
  const slash: number = algorithm.indexOf('/');
  return slash >= 0 ? algorithm.substring(0, slash) : algorithm;
}

/** 上游 normalizedKey：DES >8 截 8，DESede >24 截 24，其它原样。 */
function normalizedKey(keyAlgorithm: string, key: Uint8Array): Uint8Array {
  const upper: string = keyAlgorithm.toUpperCase();
  if (upper === 'DES' && key.length > 8) {
    return key.slice(0, 8);
  }
  if (upper === 'DESEDE' && key.length > 24) {
    return key.slice(0, 24);
  }
  return key;
}

function symKeyGeneratorName(keyAlgorithm: string, keyLength: number): string {
  const upper: string = keyAlgorithm.toUpperCase();
  if (upper === 'AES') {
    if (keyLength === 16) {
      return 'AES128';
    }
    if (keyLength === 24) {
      return 'AES192';
    }
    if (keyLength === 32) {
      return 'AES256';
    }
    throw new Error('Invalid AES key length: ' + String(keyLength));
  }
  if (upper === 'DES') {
    if (keyLength === 8) {
      return 'DES64';
    }
    throw new Error('Invalid DES key length: ' + String(keyLength));
  }
  if (upper === 'DESEDE') {
    if (keyLength === 24) {
      return '3DES192';
    }
    throw new Error('Invalid DESede key length: ' + String(keyLength));
  }
  if (upper === 'SM4') {
    if (keyLength === 16) {
      return 'SM4_128';
    }
    throw new Error('Invalid SM4 key length: ' + String(keyLength));
  }
  throw new Error('Unsupported symmetric key algorithm: ' + keyAlgorithm);
}

function defaultSymKeyGeneratorName(keyAlgorithm: string): string {
  const upper: string = keyAlgorithm.toUpperCase();
  if (upper === 'AES') {
    return 'AES128';
  }
  if (upper === 'DES') {
    return 'DES64';
  }
  if (upper === 'DESEDE') {
    return '3DES192';
  }
  if (upper === 'SM4') {
    return 'SM4_128';
  }
  throw new Error('Unsupported symmetric key algorithm: ' + keyAlgorithm);
}

function defaultSymKeyLength(keyAlgorithm: string): number {
  const upper: string = keyAlgorithm.toUpperCase();
  if (upper === 'AES') {
    return 16;
  }
  if (upper === 'DES') {
    return 8;
  }
  if (upper === 'DESEDE') {
    return 24;
  }
  if (upper === 'SM4') {
    return 16;
  }
  throw new Error('Unsupported symmetric key algorithm: ' + keyAlgorithm);
}

/** 上游 String.toByteArray(Charset? ?: UTF_8) 的最小实现（UTF-8 / US-ASCII / ISO-8859-1）。 */
function encodeText(text: string, charset: string | null): Uint8Array {
  if (charset === null) {
    return utf8Encode(text);
  }
  const name: string = charset.toUpperCase();
  if (name === 'UTF-8' || name === 'UTF8') {
    return utf8Encode(text);
  }
  if (name === 'US-ASCII' || name === 'ASCII') {
    const out: Uint8Array = new Uint8Array(text.length);
    for (let i: number = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      out[i] = code < 0x80 ? code : 0x3f;
    }
    return out;
  }
  if (name === 'ISO-8859-1' || name === 'ISO_8859_1' || name === 'LATIN1' || name === 'ISO8859-1') {
    const out: Uint8Array = new Uint8Array(text.length);
    for (let i: number = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      out[i] = code <= 0xff ? code : 0x3f;
    }
    return out;
  }
  throw new Error('Unsupported charset: ' + charset);
}

export class SymmetricCryptoAndroid {
  private readonly algorithm: string;
  private readonly transformation: string;
  private readonly keyAlgorithm: string;
  private readonly secretKey: cryptoFramework.SymKey;
  private readonly keyLength: number;
  private iv: Uint8Array | null = null;

  constructor(algorithm: string, key: Uint8Array | null) {
    this.algorithm = algorithm;
    this.transformation = algorithm.indexOf('/') >= 0 ? algorithm : algorithm + '/ECB/PKCS5Padding';
    this.keyAlgorithm = keyAlgorithmOf(algorithm);
    if (key === null) {
      const generator = cryptoFramework.createSymKeyGenerator(defaultSymKeyGeneratorName(this.keyAlgorithm));
      this.secretKey = generator.generateSymKeySync();
      this.keyLength = defaultSymKeyLength(this.keyAlgorithm);
    } else {
      const normalized: Uint8Array = normalizedKey(this.keyAlgorithm, key);
      const generator = cryptoFramework.createSymKeyGenerator(
        symKeyGeneratorName(this.keyAlgorithm, normalized.length));
      const keyBlob: cryptoFramework.DataBlob = { data: normalized };
      this.secretKey = generator.convertKeySync(keyBlob);
      this.keyLength = normalized.length;
    }
  }

  /** 上游 setIv(iv)：拷贝保存并返回 this。 */
  setIv(iv: Uint8Array): SymmetricCryptoAndroid {
    this.iv = iv.slice();
    return this;
  }

  private harmonyTransformation(): string {
    const parts: string[] = this.transformation.split('/');
    const algorithmName: string = parts[0].toUpperCase();
    const mode: string = parts.length > 1 ? parts[1].toUpperCase() : 'ECB';
    const padding: string = parts.length > 2 ? parts[2].toUpperCase() : 'PKCS5PADDING';
    let algPart: string;
    if (algorithmName === 'AES') {
      algPart = 'AES' + String(this.keyLength * 8);
    } else if (algorithmName === 'DES') {
      algPart = 'DES64';
    } else if (algorithmName === 'DESEDE') {
      algPart = '3DES192';
    } else if (algorithmName === 'SM4') {
      algPart = 'SM4_128';
    } else {
      throw new Error('Unsupported symmetric algorithm: ' + this.algorithm);
    }
    let padPart: string;
    if (padding === 'PKCS5PADDING' || padding === 'PKCS5') {
      padPart = 'PKCS5';
    } else if (padding === 'PKCS7PADDING' || padding === 'PKCS7') {
      padPart = 'PKCS7';
    } else if (padding === 'NOPADDING') {
      padPart = 'NoPadding';
    } else {
      throw new Error('Unsupported padding: ' + padding);
    }
    if (mode !== 'ECB' && mode !== 'CBC' && mode !== 'CTR' && mode !== 'OFB' && mode !== 'CFB') {
      throw new Error('Unsupported cipher mode: ' + mode);
    }
    return algPart + '|' + mode + '|' + padPart;
  }

  private cipherFor(mode: cryptoFramework.CryptoMode): cryptoFramework.Cipher {
    const cipher = cryptoFramework.createCipher(this.harmonyTransformation());
    const iv: Uint8Array | null = this.iv;
    if (iv === null || this.transformation.toUpperCase().indexOf('/ECB/') >= 0) {
      cipher.initSync(mode, this.secretKey, null);
    } else {
      const ivBlob: cryptoFramework.DataBlob = { data: iv };
      const params: cryptoFramework.IvParamsSpec = { algName: 'IvParamsSpec', iv: ivBlob };
      cipher.initSync(mode, this.secretKey, params);
    }
    return cipher;
  }

  private finalize(data: Uint8Array, mode: cryptoFramework.CryptoMode): Uint8Array {
    const cipher: cryptoFramework.Cipher = this.cipherFor(mode);
    const input: cryptoFramework.DataBlob = { data: data };
    const output: cryptoFramework.DataBlob = cipher.doFinalSync(input);
    return output.data;
  }

  private static encodeInput(data: Uint8Array | string, charset: string | null): Uint8Array {
    if (typeof data === 'string') {
      return encodeText(data as string, charset);
    }
    return data as Uint8Array;
  }

  /** 上游 encrypt(ByteArray|String|InputStream [, charset])。 */
  encrypt(data: Uint8Array | string, charset: string | null = null): Uint8Array {
    const bytes: Uint8Array = SymmetricCryptoAndroid.encodeInput(data, charset);
    return this.finalize(bytes, cryptoFramework.CryptoMode.ENCRYPT_MODE);
  }

  /** 上游 encryptBase64(ByteArray|String|InputStream [, charset])。 */
  encryptBase64(data: Uint8Array | string, charset: string | null = null): string {
    return toBase64(this.encrypt(data, charset));
  }

  /** 上游 decrypt(ByteArray|String|InputStream)：String 时偶数长度全 hex 走 hex，否则走 base64。 */
  decrypt(data: Uint8Array | string): Uint8Array {
    if (typeof data === 'string') {
      const text: string = data as string;
      const bytes: Uint8Array = (isHex(text) && text.length % 2 === 0)
        ? hexToByteArray(text) : base64ToByteArray(text);
      return this.finalize(bytes, cryptoFramework.CryptoMode.DECRYPT_MODE);
    }
    return this.finalize(data as Uint8Array, cryptoFramework.CryptoMode.DECRYPT_MODE);
  }

  /** 上游 decryptStr(ByteArray|String|InputStream)：解密后按 UTF-8 解码。 */
  decryptStr(data: Uint8Array | string): string {
    return forName('UTF-8').decode(this.decrypt(data));
  }

  /** 上游 encryptHex(ByteArray|String|InputStream)。 */
  encryptHex(data: Uint8Array | string): string {
    return toHexString(this.encrypt(data));
  }

  /** 上游 decryptHex(String)：按 hex 解码后解密。 */
  decryptHex(data: string): Uint8Array {
    return this.finalize(hexToByteArray(data), cryptoFramework.CryptoMode.DECRYPT_MODE);
  }

  /** 上游 decryptBase64(String)：按 base64 解码后解密。 */
  decryptBase64(data: string): Uint8Array {
    return this.finalize(base64ToByteArray(data), cryptoFramework.CryptoMode.DECRYPT_MODE);
  }

  /** 上游 encryptStr(ByteArray|String)：密文按 UTF-8 解码成字符串。 */
  encryptStr(data: Uint8Array | string): string {
    return forName('UTF-8').decode(this.encrypt(data));
  }
}
