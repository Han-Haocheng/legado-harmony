// Node 重放边界替身：@kit.CryptoArchitectureKit 的同步 API 面（help/crypto 产品代码唯一用到的子集）。
// 实现用 node:crypto；只用于确认「产品 .ets 的重放树逐项同值」，不是 HarmonyOS 运行时等价证据。
// 已知不建模：OAEP 的 md 与 MGF1 摘要分别指定（Node 仅单 oaepHash）；真实平台错误码/密钥对象生命周期。
import crypto from 'node:crypto';

function nodeHash(name) {
  const map = {
    MD5: 'md5', SHA1: 'sha1', SHA224: 'sha224', SHA256: 'sha256', SHA384: 'sha384', SHA512: 'sha512',
    'SHA3-256': 'sha3-256', 'SHA3-384': 'sha3-384', 'SHA3-512': 'sha3-512'
  };
  const got = map[String(name).toUpperCase()];
  if (!got) throw new Error('unsupported digest: ' + name);
  return got;
}

function symKeyGenSize(name) {
  const sizes = { AES128: 16, AES192: 24, AES256: 32, DES64: 8, '3DES192': 24, SM4_128: 16 };
  return sizes[String(name).toUpperCase()];
}

function makeCipher(transformation) {
  const parts = String(transformation).split('|');
  let opMode = 0;
  let key = null;
  let params = null;
  return {
    initSync(mode, initKey, initParams) {
      opMode = mode;
      key = initKey;
      params = initParams;
    },
    doFinalSync(blob) {
      const data = Buffer.from(blob.data);
      if (parts[0].indexOf('RSA') === 0) {
        const keyNode = key.__nodeKey;
        let opts;
        if (parts[1] === 'PKCS1') {
          opts = { key: keyNode, padding: crypto.constants.RSA_PKCS1_PADDING };
        } else if (parts[1] === 'NoPadding') {
          opts = { key: keyNode, padding: crypto.constants.RSA_NO_PADDING };
        } else if (parts[1] === 'PKCS1_OAEP') {
          const mdMap = { SHA1: 'sha1', SHA224: 'sha224', SHA256: 'sha256', SHA384: 'sha384', SHA512: 'sha512', MD5: 'md5' };
          const hash = mdMap[parts[2] || 'SHA1'];
          if (!hash) throw new Error('unsupported OAEP digest: ' + parts[2]);
          opts = { key: keyNode, padding: crypto.constants.RSA_PKCS1_OAEP_PADDING, oaepHash: hash };
        } else {
          throw new Error('unsupported RSA padding: ' + parts[1]);
        }
        let out;
        if (opMode === 0) {
          out = key.__kind === 'pub' ? crypto.publicEncrypt(opts, data) : crypto.privateEncrypt(opts, data);
        } else {
          out = key.__kind === 'pri' ? crypto.privateDecrypt(opts, data) : crypto.publicDecrypt(opts, data);
        }
        return { data: new Uint8Array(out) };
      }
      const algName = String(parts[0]).toUpperCase();
      const baseMap = { AES128: 'aes-128', AES192: 'aes-192', AES256: 'aes-256', DES64: 'des', '3DES192': 'des-ede3', SM4_128: 'sm4' };
      const base = baseMap[algName];
      if (!base) throw new Error('unsupported symmetric algorithm: ' + parts[0]);
      const nodeAlg = base + '-' + String(parts[1] || 'ECB').toLowerCase();
      const keyBytes = key.bytes ? Buffer.from(key.bytes) : Buffer.from(key.__nodeKey);
      const iv = params && params.iv && params.iv.data ? Buffer.from(params.iv.data) : null;
      let cipher;
      try {
        cipher = opMode === 0 ? crypto.createCipheriv(nodeAlg, keyBytes, iv) : crypto.createDecipheriv(nodeAlg, keyBytes, iv);
      } catch (e) {
        throw e;
      }
      if (parts[2] === 'NoPadding') cipher.setAutoPadding(false);
      const out = Buffer.concat([cipher.update(data), cipher.final()]);
      return { data: new Uint8Array(out) };
    },
  };
}

export const cryptoFramework = {
  CryptoMode: { ENCRYPT_MODE: 0, DECRYPT_MODE: 1 },
  createMd(algName) {
    const chunks = [];
    return {
      updateSync(input) {
        if (input && input.data && input.data.length > 0) chunks.push(Buffer.from(input.data));
      },
      digestSync() {
        const h = crypto.createHash(nodeHash(algName));
        for (const c of chunks) h.update(c);
        return { data: new Uint8Array(h.digest()) };
      },
    };
  },
  createMac(algName) {
    let keyBytes = null;
    const chunks = [];
    return {
      initSync(symKey) { keyBytes = symKey.bytes; },
      updateSync(input) {
        if (input && input.data && input.data.length > 0) chunks.push(Buffer.from(input.data));
      },
      doFinalSync() {
        const mac = crypto.createHmac(nodeHash(algName), Buffer.from(keyBytes));
        for (const c of chunks) mac.update(c);
        return { data: new Uint8Array(mac.digest()) };
      },
    };
  },
  createSymKeyGenerator(algName) {
    const name = String(algName).toUpperCase();
    return {
      convertKeySync(blob) {
        const bytes = new Uint8Array(blob.data);
        if (name !== 'HMAC') {
          const size = symKeyGenSize(name);
          if (size === undefined) throw new Error('unsupported sym key generator: ' + name);
          if (bytes.length !== size) throw new Error('invalid key length for ' + name + ': ' + bytes.length);
        } else if (bytes.length < 1 || bytes.length > 4096) {
          throw new Error('invalid HMAC key length: ' + bytes.length);
        }
        return { __sym: true, algName: name, bytes: bytes };
      },
      generateSymKeySync() {
        const size = symKeyGenSize(name);
        if (size === undefined) throw new Error('unsupported generateSymKeySync: ' + name);
        return { __sym: true, algName: name, bytes: new Uint8Array(crypto.randomBytes(size)) };
      },
    };
  },
  createAsyKeyGenerator(algName) {
    const name = String(algName);
    return {
      convertKeySync(pubBlob, priBlob) {
        const out = { pubKey: null, priKey: null };
        if (pubBlob && pubBlob.data) {
          out.pubKey = { __kind: 'pub', __nodeKey: crypto.createPublicKey({ key: Buffer.from(pubBlob.data), format: 'der', type: 'spki' }) };
        }
        if (priBlob && priBlob.data) {
          out.priKey = { __kind: 'pri', __nodeKey: crypto.createPrivateKey({ key: Buffer.from(priBlob.data), format: 'der', type: 'pkcs8' }) };
        }
        return out;
      },
      generateKeyPairSync() {
        if (/^RSA[0-9]+$/.test(name)) {
          const kp = crypto.generateKeyPairSync('rsa', { modulusLength: Number(name.slice(3)) });
          return { pubKey: { __kind: 'pub', __nodeKey: kp.publicKey }, priKey: { __kind: 'pri', __nodeKey: kp.privateKey } };
        }
        if (/^ECC/.test(name)) {
          const curves = { ECC192: 'prime192v1', ECC224: 'secp224r1', ECC256: 'prime256v1', ECC384: 'secp384r1', ECC521: 'secp521r1', ECC_Secp256k1: 'secp256k1' };
          const curve = curves[name];
          if (!curve) throw new Error('unsupported EC curve: ' + name);
          const kp = crypto.generateKeyPairSync('ec', { namedCurve: curve });
          return { pubKey: { __kind: 'pub', __nodeKey: kp.publicKey }, priKey: { __kind: 'pri', __nodeKey: kp.privateKey } };
        }
        throw new Error('unsupported AsyKeyGenerator: ' + name);
      },
    };
  },
  createCipher(transformation) {
    return makeCipher(transformation);
  },
  createSign(algName) {
    const parts = String(algName).split('|');
    const hash = nodeHash(parts[parts.length - 1]);
    let key = null;
    const chunks = [];
    return {
      initSync(priKey) { key = priKey; },
      updateSync(input) {
        if (input && input.data) chunks.push(Buffer.from(input.data));
      },
      signSync(input) {
        if (!key) throw new Error('sign: key not initialized');
        const signer = crypto.createSign(hash);
        for (const c of chunks) signer.update(c);
        if (input && input.data && input.data.length > 0) signer.update(Buffer.from(input.data));
        return { data: new Uint8Array(signer.sign(key.__nodeKey)) };
      },
    };
  },
  createVerify(algName) {
    const parts = String(algName).split('|');
    const hash = nodeHash(parts[parts.length - 1]);
    let key = null;
    const chunks = [];
    return {
      initSync(pubKey) { key = pubKey; },
      updateSync(input) {
        if (input && input.data) chunks.push(Buffer.from(input.data));
      },
      verifySync(input, sigBlob) {
        if (!key) throw new Error('verify: key not initialized');
        const verifier = crypto.createVerify(hash);
        for (const c of chunks) verifier.update(c);
        if (input && input.data && input.data.length > 0) verifier.update(Buffer.from(input.data));
        try {
          return verifier.verify(key.__nodeKey, Buffer.from(sigBlob.data));
        } catch (e) {
          return false;
        }
      },
    };
  },
};
