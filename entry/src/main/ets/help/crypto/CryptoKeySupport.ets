/**
 * CryptoKeySupport —— help/crypto 的平台替身支撑（**非上游文件**，本地 helper）。
 *
 * 为什么存在：上游 Sign / AsymmetricCrypto 用 `KeyFactory.getInstance(keyAlgorithm)` 直接解析
 * PKCS#8 私钥 / X.509 公钥；鸿蒙 cryptoFramework 的 `AsyKeyGenerator.convertKeySync(pub, pri)`
 * 需要先按密钥规格建生成器（如 'RSA2048' / 'ECC256'）。本文件从 DER 密钥材料读出 RSA 模数位数
 * 或 EC 曲线名，给出生成器名；同时提供两边共用的 keyAlgorithm 派生（逐字对齐上游）。
 *
 * 可证范围：RSA PKCS#8 私钥 / X.509 公钥，EC PKCS#8 私钥 / X.509 公钥（P-192/P-224/P-256/P-384/P-521、
 * secp256k1）。失效范围：DSA / Ed25519 / SM2 / brainpool 曲线、PKCS#1 裸 RSA 私钥、加密 PKCS#8、
 * PEM 文本（上游 PKCS8EncodedKeySpec / X509EncodedKeySpec 同样只收 DER）；畸形 DER 抛错。
 */

/** 解析结果：鸿蒙生成器名（RSA2048 等）+ 密钥位数（RSA 模数位数 / EC 曲线位数）。 */
export class AsymmetricKeyInfo {
  readonly generatorName: string;
  readonly bits: number;

  constructor(generatorName: string, bits: number) {
    this.generatorName = generatorName;
    this.bits = bits;
  }
}

interface DerTlv {
  tag: number;
  contentStart: number;
  contentEnd: number;
  next: number;
}

const RSA_OID: number[] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01];
const EC_OID: number[] = [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01];

class CurveSpec {
  readonly oid: number[];
  readonly generatorName: string;
  readonly bits: number;

  constructor(oid: number[], generatorName: string, bits: number) {
    this.oid = oid;
    this.generatorName = generatorName;
    this.bits = bits;
  }
}

/** 鸿蒙 ECC 生成器名与曲线 OID 的对应（依据 crypto-key-generation-conversion 的 ECC 规格表）。 */
const CURVES: CurveSpec[] = [
  new CurveSpec([0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x01], 'ECC192', 192),
  new CurveSpec([0x2b, 0x81, 0x04, 0x00, 0x21], 'ECC224', 224),
  new CurveSpec([0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07], 'ECC256', 256),
  new CurveSpec([0x2b, 0x81, 0x04, 0x00, 0x22], 'ECC384', 384),
  new CurveSpec([0x2b, 0x81, 0x04, 0x00, 0x23], 'ECC521', 521),
  new CurveSpec([0x2b, 0x81, 0x04, 0x00, 0x0a], 'ECC_Secp256k1', 256)
];

/** 上游 Sign / AsymmetricCrypto 的 keyAlgorithm 派生（逐字对齐：substringBefore('/') → 最后一个 with → ECDSA→EC）。 */
export function deriveKeyAlgorithm(algorithm: string): string {
  const slash: number = algorithm.indexOf('/');
  const name: string = slash >= 0 ? algorithm.substring(0, slash) : algorithm;
  const lower: string = name.toLowerCase();
  const separator: number = lower.lastIndexOf('with');
  const keyName: string = separator >= 0 ? name.substring(separator + 4) : name;
  if (keyName.toUpperCase() === 'ECDSA') {
    return 'EC';
  }
  return keyName;
}

export function isRsaKeyAlgorithm(keyAlgorithm: string): boolean {
  return keyAlgorithm.toUpperCase() === 'RSA';
}

/** 构造器缺省密钥对的生成器名：JDK 27 的 KeyPairGenerator 默认 RSA=3072、EC=P-384。 */
export function defaultAsyKeyGenerator(keyAlgorithm: string): AsymmetricKeyInfo {
  const upper: string = keyAlgorithm.toUpperCase();
  if (upper === 'RSA') {
    return new AsymmetricKeyInfo('RSA3072', 3072);
  }
  if (upper === 'EC') {
    return new AsymmetricKeyInfo('ECC384', 384);
  }
  throw new Error('Unsupported key algorithm: ' + keyAlgorithm);
}

function readDer(bytes: Uint8Array, offset: number): DerTlv {
  if (offset < 0 || offset + 1 >= bytes.length) {
    throw new Error('Invalid DER key encoding');
  }
  const tag: number = bytes[offset];
  const first: number = bytes[offset + 1];
  let pos: number = offset + 2;
  let length: number = 0;
  if (first < 0x80) {
    length = first;
  } else {
    const count: number = first & 0x7f;
    if (count === 0 || count > 4 || pos + count > bytes.length) {
      throw new Error('Invalid DER key encoding');
    }
    for (let i: number = 0; i < count; i++) {
      length = length * 256 + bytes[pos + i];
    }
    pos = pos + count;
  }
  const end: number = pos + length;
  if (end > bytes.length) {
    throw new Error('Invalid DER key encoding');
  }
  const tlv: DerTlv = { tag: tag, contentStart: pos, contentEnd: end, next: end };
  return tlv;
}

function oidEquals(bytes: Uint8Array, tlv: DerTlv, expected: number[]): boolean {
  if (tlv.tag !== 0x06) {
    return false;
  }
  if (tlv.contentEnd - tlv.contentStart !== expected.length) {
    return false;
  }
  for (let i: number = 0; i < expected.length; i++) {
    if (bytes[tlv.contentStart + i] !== expected[i]) {
      return false;
    }
  }
  return true;
}

function derIntegerBits(bytes: Uint8Array, tlv: DerTlv): number {
  if (tlv.tag !== 0x02) {
    throw new Error('Invalid DER integer');
  }
  let start: number = tlv.contentStart;
  while (start < tlv.contentEnd && bytes[start] === 0) {
    start++;
  }
  if (start >= tlv.contentEnd) {
    return 0;
  }
  let topBits: number = 0;
  let value: number = bytes[start];
  while (value > 0) {
    topBits++;
    value = value >> 1;
  }
  return (tlv.contentEnd - start - 1) * 8 + topBits;
}

/** 按 PKCS#8（私钥）/ X.509 SPKI（公钥）解析 DER 密钥材料，输出鸿蒙 AsyKeyGenerator 名。 */
export function parseAsymKey(keyAlgorithm: string, keyBytes: Uint8Array, isPrivate: boolean): AsymmetricKeyInfo {
  const upper: string = keyAlgorithm.toUpperCase();
  const root: DerTlv = readDer(keyBytes, 0);
  if (root.tag !== 0x30) {
    throw new Error('Invalid key encoding');
  }
  if (upper === 'RSA') {
    let algId: DerTlv;
    let bits: number = 0;
    if (isPrivate) {
      const version: DerTlv = readDer(keyBytes, root.contentStart);
      algId = readDer(keyBytes, version.next);
      const octet: DerTlv = readDer(keyBytes, algId.next);
      const rsaKey: DerTlv = readDer(keyBytes, octet.contentStart);
      const rsaVersion: DerTlv = readDer(keyBytes, rsaKey.contentStart);
      const modulus: DerTlv = readDer(keyBytes, rsaVersion.next);
      bits = derIntegerBits(keyBytes, modulus);
    } else {
      algId = readDer(keyBytes, root.contentStart);
      const bitString: DerTlv = readDer(keyBytes, algId.next);
      const rsaKey: DerTlv = readDer(keyBytes, bitString.contentStart + 1);
      const modulus: DerTlv = readDer(keyBytes, rsaKey.contentStart);
      bits = derIntegerBits(keyBytes, modulus);
    }
    const oid: DerTlv = readDer(keyBytes, algId.contentStart);
    if (!oidEquals(keyBytes, oid, RSA_OID)) {
      throw new Error('Unsupported RSA key encoding');
    }
    return new AsymmetricKeyInfo('RSA' + String(bits), bits);
  }
  if (upper === 'EC') {
    let algId: DerTlv;
    if (isPrivate) {
      const version: DerTlv = readDer(keyBytes, root.contentStart);
      algId = readDer(keyBytes, version.next);
    } else {
      algId = readDer(keyBytes, root.contentStart);
    }
    const keyOid: DerTlv = readDer(keyBytes, algId.contentStart);
    if (!oidEquals(keyBytes, keyOid, EC_OID)) {
      throw new Error('Unsupported EC key encoding');
    }
    const curveOid: DerTlv = readDer(keyBytes, keyOid.next);
    for (let i: number = 0; i < CURVES.length; i++) {
      if (oidEquals(keyBytes, curveOid, CURVES[i].oid)) {
        return new AsymmetricKeyInfo(CURVES[i].generatorName, CURVES[i].bits);
      }
    }
    throw new Error('Unsupported EC curve');
  }
  throw new Error('Unsupported key algorithm: ' + keyAlgorithm);
}
