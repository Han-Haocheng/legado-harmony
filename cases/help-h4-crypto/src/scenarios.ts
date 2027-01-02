// cases/help-h4-crypto/src/scenarios.ts —— 重放（help 批 H4：加解密 5 件）。
// 驱动逻辑与 harness/Main.kt 逐场景逐行同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

async function load(abs: string): Promise<any> {
  return import(pathToFileURL(abs).href);
}

const CU = await load(join(ETS, 'help/crypto/CryptoUtils.ts'));
const SYM = await load(join(ETS, 'help/crypto/SymmetricCryptoAndroid.ts'));
const ASYM = await load(join(ETS, 'help/crypto/AsymmetricCrypto.ts'));
const SIGN = await load(join(ETS, 'help/crypto/Sign.ts'));
const BA = await load(join(ETS, 'help/storage/BackupAES.ts'));
const LC = await load(join(ETS, 'help/config/LocalConfig.ts'));
const UCRYPTO = await load(join(ETS, 'utils/Crypto.ts'));
const CHARSETS = await load(join(ETS, 'utils/Charsets.ts'));

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
const current = new Map<string, string[]>();
function rec(name: string, text: string): void {
  const rows = current.get(name);
  if (rows === undefined) { current.set(name, [text]); } else { rows.push(text); }
}
function flush(): void {
  current.forEach((rows: string[], name: string): void => {
    scenarios.push({ scenario: name, pages: rows.map((text: string): { text: string } => ({ text })) });
  });
  current.clear();
}

function utf8(s: string): Uint8Array {
  return new Uint8Array(Buffer.from(s, 'utf8'));
}
function bytesOf(...v: number[]): Uint8Array {
  return new Uint8Array(v);
}
function errText(f: () => void): string {
  try {
    f();
    return 'ok';
  } catch (e) {
    const msg = e && e.message !== undefined ? String(e.message) : String(e);
    return 'ERR:' + msg;
  }
}
function threw(f: () => void): boolean {
  try {
    f();
    return false;
  } catch (e) {
    return true;
  }
}

const KEY16 = '0123456789abcdef';
const KEY8 = '01234567';
const KEY24 = '0123456789abcdef01234567';
const IV16 = bytesOf(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15);
const IV8 = bytesOf(0, 1, 2, 3, 4, 5, 6, 7);

const RSA2048_PUB = new Uint8Array(Buffer.from("MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAm7Sd42ESfIoF9tPrco6y0YlwxVuqOmQj4zK7mqd+/CmQl6oEJZQSMSsiFCWNubQNCWIlzVlwyFGO00rBnzA7FLYd190MtLNTGqDOtfC50MWKgXRsm82ZgrcNXJyKYiquUOCRdqqA7mLhmpxBE2e8W9Jq8G+DPjxVzL0BSLO61jbRNAIFvMhbWOqm6m4tu+mtXNsHLa8FYEiWtF5rQFR0sTIMjcQwlxhHCQgWe8KjDYRNUFFb4NWClkpSLNwM/7mHMq6Lm5f+Dm1zO8TThMxs3+Kgudnzg5E5toDuaLtps9MvX+pOE24A1vASXBpDrrNYdG3eWj8h6kUC1Ab+ajxKWQIDAQAB", 'base64'));
const RSA2048_PRI = new Uint8Array(Buffer.from("MIIEvgIBADANBgkqhkiG9w0BAQEFAASCBKgwggSkAgEAAoIBAQCbtJ3jYRJ8igX20+tyjrLRiXDFW6o6ZCPjMruap378KZCXqgQllBIxKyIUJY25tA0JYiXNWXDIUY7TSsGfMDsUth3X3Qy0s1MaoM618LnQxYqBdGybzZmCtw1cnIpiKq5Q4JF2qoDuYuGanEETZ7xb0mrwb4M+PFXMvQFIs7rWNtE0AgW8yFtY6qbqbi276a1c2wctrwVgSJa0XmtAVHSxMgyNxDCXGEcJCBZ7wqMNhE1QUVvg1YKWSlIs3Az/uYcyroubl/4ObXM7xNOEzGzf4qC52fODkTm2gO5ou2mz0y9f6k4TbgDW8BJcGkOus1h0bd5aPyHqRQLUBv5qPEpZAgMBAAECggEABk+5cKyQI8UyfbFUY2XeYLj5/b379fb2L3DwgtHUR2Nl7YfiOCW64QxXCssE5iiiuKUmVB8Sf8QyjmUC2TGKy4mgRw46RB7auQMYre5OkeRX+2xdNKmOVeqWm5Dq2RTS0QtxSgaaSE9wxqQbzS4QyAYM+KcEgmLOtYhZw3kpkyJAcpUcdZoljiQgxWqx4rZOd3f/teQ6Hjbusw6FuWa7fonfk5xj1Inp0DaZDwNfK35vE+PDw8H4IH0bpPzhxI3cXW66Os60RMkeBPK9f+TS0VTovwAggqIciPLScWJMuLMolXqweaOWq5YrJgczej1EgYrU+B4T60euwOmJ5lPZ6QKBgQDa3wej37ZLgTxDXs7GoqJ9Dof6kJn+7cWL7uopkcRVCS2WNDYMsl/jbqPk0LGNSqi2sX5XfhGna6uOgSvZhQXI5bKWwk9npeRGj81XOeapTbpe9soe6HBw5egDsxG79T43wAhuvZOwAjuY+iM26Wxy2p/hxXAFldhxmYDYztuVLQKBgQC2HnoEUYU0rOBdIfWGqwPoMlU/mj7MrkE7PsJiKkE1dRmaleJrTv1zWNJpgJ+klzF+NVEyA3u8ej7FArSb/vQ4kAwIvsn0FBSvY0fcZ/gmVSKD+Z42WHpwJqrNruTKOJg3aA8rYsKICFND1OXMsSkk1gzE1m5CBexMjsTmc3UdXQKBgQCKuCq+eW6vokRQqslBahi0TD5w169SvN6k1xMAr8uQ3dVPyt2q5G8T1a74ujCeTYBq8koSJ+wGgZ5lHodtQPsuni63kIYFOkZZVpEdxKvmCEakI6RtPILveze3CIqn50K80PBHR85QEso1JeylxAIhNWF6FcnvME7TiSf5wfm4LQKBgFNJHr3o1gUf5j9RL2qVvOSsWAYNMRkDu7svWU/xSP78fWgPkYtHhWsBvMAY3Wk056JzGZ3IsAai1R/du+D3OJLBdW9uaQchQ9Btk8h9F6PYHT/DoRHzZpLxa/1CNUkxlpMIGJ/bu2DghcuoiisQ/eLlrNM7yRKSiNz+EZfeRznVAoGBAJvLRcR/4k4IJUrnITQA29RPW+qvH9XBuZ3clR59VdgMPxAMpZbs6anHRbgXK8COJkVLpj/Q//TpLc3+Xrlm5REkYtT4Hs3lw8aFv8qG8PGo5zGE5ua899q188hyjmsDaz5ySvtyEN8Dnkr+9Qpt9kJu/CQzXItQFB8riHEFiEWS", 'base64'));
const RSA1024_PUB = new Uint8Array(Buffer.from("MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCv+d4cF+2cUlyNft/XjQBuZC7LdSizDappA20cT+EedqEQgAjyNZSXx9HJGlTIgEv2/JfDxAcBF4Y+yMwjDfwu21jsHelol3RIuHeB5HcB5syrm8IQcT0pYbJVKQPPgkyS4ezMydQAN8Gg3WI1/T66SdBxlaPjEOJ5rO6UQREnQwIDAQAB", 'base64'));
const RSA1024_PRI = new Uint8Array(Buffer.from("MIICdgIBADANBgkqhkiG9w0BAQEFAASCAmAwggJcAgEAAoGBAK/53hwX7ZxSXI1+39eNAG5kLst1KLMNqmkDbRxP4R52oRCACPI1lJfH0ckaVMiAS/b8l8PEBwEXhj7IzCMN/C7bWOwd6WiXdEi4d4HkdwHmzKubwhBxPSlhslUpA8+CTJLh7MzJ1AA3waDdYjX9PrpJ0HGVo+MQ4nms7pRBESdDAgMBAAECgYB3qyy+4ArGjj/APTJNa+aKK3ijBUYrFTT4esr9QNjvFW8MQHVU+NjWqpzf7BcRziVajYVLLIgy1uOE2JnxkLYXqnmBkNss515fJ/9WZB2y41/n6uHGPdJgH6DQpwWbRNUZHwLRln6IwI0sybjabusBRPXHr7krgKbj4tsCi8nlcQJBANhrs1jvfOnkNnQtBeVu2NArDR9ZSeKpoR0ksWCYxzkG0owQNNe3TV7KSxRP3Vih8zImnIoxRaoPNmWbQKoYXcsCQQDQKKUVwgOa4w3hwLbUv6P0oIghg/TONOFdjV5BqhKm44DigIdHt3TVRG/gQdUUgBoOOD/MC2QX26blMtdLAi1pAkEAhvQqA0RbzXHcrvdAXQCRPMYLyceg9jG24Ph3j3fVi28ArgyRFw8btQdKaCEhMtrSTyyaouX0vgX8csGsQiUtnwJACC6QzpohqiTils0MYrBlsWfd8fNN3A0YDqVP3yTgNs8accy7hIYhgYB/JUFxLq0aWRS87ThFZuqrVLb632fmgQJAA10TsPrOHEtZPakDyhkbpFkBn59OXdmnNwZTMxepsxw7I637L6qrBnnWIvURXrzgYsFyKVsUxpX3JfhBrAELEw==", 'base64'));
const EC256_PUB = new Uint8Array(Buffer.from("MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAElJx84NVQFvcoqsCUu+pf/PE25hoi85XVHPKIceknHQcaAYtmq5ZtKRv8njpKzUDLfls21++qMY88l7KA85F5jQ==", 'base64'));
const EC256_PRI = new Uint8Array(Buffer.from("MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQglV9gp8Hz0IHp//zsRWcwJ0jdDM47AKfvmShT5bNFGvChRANCAASUnHzg1VAW9yiqwJS76l/88TbmGiLzldUc8ohx6ScdBxoBi2arlm0pG/yeOkrNQMt+WzbX76oxjzyXsoDzkXmN", 'base64'));
const EC384_PUB = new Uint8Array(Buffer.from("MHYwEAYHKoZIzj0CAQYFK4EEACIDYgAE4Cm3zFGnMUwg8iZwlmpJGOl+kn3W0mk43MiQ1P5d8xB1lF5vO5w79YjbHklUpyMXoqBpByD4nYSII5q8qEy7bYWe6SFXQK9ehOOe1789MsZR9xTbxfaMh5u5TPkYq7dq", 'base64'));
const EC384_PRI = new Uint8Array(Buffer.from("MIG2AgEAMBAGByqGSM49AgEGBSuBBAAiBIGeMIGbAgEBBDDK3eNHxq+dmgMunGZmsmtllisM7mzAugD4I3GSJjKnKxXupPVG5F1T9vKNFNHTyTuhZANiAATgKbfMUacxTCDyJnCWakkY6X6SfdbSaTjcyJDU/l3zEHWUXm87nDv1iNseSVSnIxeioGkHIPidhIgjmryoTLtthZ7pIVdAr16E457Xvz0yxlH3FNvF9oyHm7lM+Rirt2o=", 'base64'));

async function main(): Promise<void> {
  // ---------------- cryptoUtils ----------------
  rec('cryptoUtils', 'c01 toHex empty=' + CU.toHexString(new Uint8Array(0)));
  rec('cryptoUtils', 'c02 toHex bin=' + CU.toHexString(bytesOf(0, 1, 15, 16, 127, 128, 255)));
  rec('cryptoUtils', 'c03 hexToBytes lower=' + CU.toHexString(CU.hexToByteArray('00ff10ab')));
  rec('cryptoUtils', 'c04 hexToBytes upper=' + CU.toHexString(CU.hexToByteArray('00FF')));
  rec('cryptoUtils', 'c05 hexToBytes empty len=' + CU.hexToByteArray('').length);
  rec('cryptoUtils', 'c06 hexToBytes odd threw=' + threw(() => CU.hexToByteArray('abc')));
  rec('cryptoUtils', 'c07 hexToBytes odd msg=' + errText(() => CU.hexToByteArray('abc')));
  rec('cryptoUtils', 'c08 hexToBytes bad threw=' + threw(() => CU.hexToByteArray('zz')));
  rec('cryptoUtils', 'c09 base64 f=' + CU.toBase64(bytesOf(0x66)));
  rec('cryptoUtils', 'c10 base64 fo=' + CU.toBase64(bytesOf(0x66, 0x6f)));
  rec('cryptoUtils', 'c11 base64 foobar=' + CU.toBase64(utf8('foobar')));
  rec('cryptoUtils', 'c12 base64 empty=' + CU.toBase64(new Uint8Array(0)));
  rec('cryptoUtils', 'c13 base64 bin=' + CU.toBase64(bytesOf(0, 255, 16)));
  rec('cryptoUtils', 'c14 base64ToBytes std=' + CU.toHexString(CU.base64ToByteArray('Zm9vYmFy')));
  rec('cryptoUtils', 'c15 base64ToBytes nopad1=' + CU.toHexString(CU.base64ToByteArray('Zg')));
  rec('cryptoUtils', 'c16 base64ToBytes nopad2=' + CU.toHexString(CU.base64ToByteArray('Zm8')));
  rec('cryptoUtils', 'c17 base64ToBytes urlsafe=' + CU.toHexString(CU.base64ToByteArray('-_-_')));
  rec('cryptoUtils', 'c18 base64ToBytes ws=' + CU.toHexString(CU.base64ToByteArray(' Z m 9 v \nYmFy ')));
  rec('cryptoUtils', 'c19 base64ToBytes empty len=' + CU.base64ToByteArray('').length);
  rec('cryptoUtils', 'c20 digest MD5 abc=' + CU.toHexString(CU.digest('MD5', utf8('abc'))));
  rec('cryptoUtils', 'c21 digest SHA-1 abc=' + CU.toHexString(CU.digest('SHA-1', utf8('abc'))));
  rec('cryptoUtils', 'c22 digest SHA-256 abc=' + CU.toHexString(CU.digest('SHA-256', utf8('abc'))));
  rec('cryptoUtils', 'c23 digest SHA256 abc=' + CU.toHexString(CU.digest('SHA256', utf8('abc'))));
  rec('cryptoUtils', 'c24 digest SHA-512 abc=' + CU.toHexString(CU.digest('SHA-512', utf8('abc'))));
  rec('cryptoUtils', 'c25 digest SHA-256 empty=' + CU.toHexString(CU.digest('SHA-256', new Uint8Array(0))));
  rec('cryptoUtils', 'c26 digest SHA-256 bin=' + CU.toHexString(CU.digest('SHA-256', bytesOf(0, 255, 16, 128))));
  rec('cryptoUtils', 'c27 digest SHA-256 stream=' + CU.toHexString(CU.digest('SHA-256', utf8('abc'))));
  rec('cryptoUtils', 'c28 hmac SHA256 jefe=' + CU.toHexString(CU.hmac('HmacSHA256', utf8('Jefe'), utf8('what do ya want for nothing?'))));
  rec('cryptoUtils', 'c29 hmac SHA1 jefe=' + CU.toHexString(CU.hmac('HmacSHA1', utf8('Jefe'), utf8('what do ya want for nothing?'))));
  rec('cryptoUtils', 'c30 hmac MD5 jefe=' + CU.toHexString(CU.hmac('HmacMD5', utf8('Jefe'), utf8('what do ya want for nothing?'))));
  rec('cryptoUtils', 'c31 hmac SHA512 jefe=' + CU.toHexString(CU.hmac('HmacSHA512', utf8('Jefe'), utf8('what do ya want for nothing?'))));
  rec('cryptoUtils', 'c32 hmac SHA384 jefe=' + CU.toHexString(CU.hmac('HmacSHA384', utf8('Jefe'), utf8('what do ya want for nothing?'))));
  const longKey = new Uint8Array(131);
  longKey.fill(0xaa);
  rec('cryptoUtils', 'c33 hmac SHA256 longkey=' + CU.toHexString(CU.hmac('HmacSHA256', longKey, utf8('Test Using Larger Than Block-Size Key - Hash Key First'))));
  rec('cryptoUtils', 'c34 hmac SHA256 emptydata=' + CU.toHexString(CU.hmac('HmacSHA256', utf8('Jefe'), new Uint8Array(0))));
  rec('cryptoUtils', 'c35 hmac emptykey threw=' + threw(() => CU.hmac('HmacSHA256', new Uint8Array(0), utf8('data'))));
  rec('cryptoUtils', 'c36 hmac emptykey msg=' + errText(() => CU.hmac('HmacSHA256', new Uint8Array(0), utf8('data'))));
  rec('cryptoUtils', 'c37 helper sha256 legado=' + UCRYPTO.sha256('legado'));
  rec('cryptoUtils', 'c38 helper sha256 empty=' + UCRYPTO.sha256(''));
  rec('cryptoUtils', 'c39 helper sha256 unicode=' + UCRYPTO.sha256('中文🔒'));
  rec('cryptoUtils', 'c40 helper sha256Bytes abc=' + CU.toHexString(UCRYPTO.sha256Bytes('abc')));
  flush();

  // ---------------- symmetric ----------------
  function newSym(algorithm: string, key: Uint8Array | null): any {
    return new SYM.SymmetricCryptoAndroid(algorithm, key);
  }
  function aesEcb(): any { return newSym('AES/ECB/PKCS5Padding', utf8(KEY16)); }
  function aesCbc(): any { return newSym('AES/CBC/PKCS5Padding', utf8(KEY16)).setIv(IV16); }
  rec('symmetric', 'c01 aes ecb hex=' + aesEcb().encryptHex('hello world'));
  rec('symmetric', 'c02 aes default hex=' + newSym('AES', utf8(KEY16)).encryptHex('hello world'));
  rec('symmetric', 'c03 aes ecb roundtrip=' + aesEcb().decryptStr(aesEcb().encrypt('hello world')));
  rec('symmetric', 'c04 aes ecb decryptStr hex=' + aesEcb().decryptStr(aesEcb().encryptHex('hello world')));
  rec('symmetric', 'c05 aes ecb decryptStr base64=' + aesEcb().decryptStr(aesEcb().encryptBase64('hello world')));
  rec('symmetric', 'c06 aes ecb decryptHex=' + CU.toHexString(aesEcb().decryptHex(aesEcb().encryptHex('hello world'))));
  rec('symmetric', 'c07 aes ecb decryptBase64=' + CU.toHexString(aesEcb().decryptBase64(aesEcb().encryptBase64('hello world'))));
  rec('symmetric', 'c08 aes ecb bytes=' + aesEcb().encryptHex(utf8('hello world')));
  rec('symmetric', 'c09 aes ecb stream=' + CU.toHexString(aesEcb().encrypt(utf8('hello world'))));
  { const a = newSym('AES/CBC/PKCS5Padding', utf8(KEY16)); rec('symmetric', 'c10 aes cbc setSelf=' + (a.setIv(IV16) === a).toString()); }
  rec('symmetric', 'c11 aes cbc hex=' + aesCbc().encryptHex('hello world'));
  rec('symmetric', 'c12 aes cbc roundtrip=' + aesCbc().decryptStr(aesCbc().encrypt('hello world')));
  rec('symmetric', 'c13 aes cbc b64=' + aesCbc().encryptBase64('hello world'));
  rec('symmetric', 'c14 aes nopad hex=' + newSym('AES/ECB/NoPadding', utf8(KEY16)).encryptHex('0123456789abcdef'));
  rec('symmetric', 'c15 aes nopad roundtrip=' + newSym('AES/ECB/NoPadding', utf8(KEY16)).decryptStr(newSym('AES/ECB/NoPadding', utf8(KEY16)).encryptHex('0123456789abcdef')));
  rec('symmetric', 'c16 aes nopad badlen threw=' + threw(() => newSym('AES/ECB/NoPadding', utf8(KEY16)).encrypt('12345')));
  rec('symmetric', 'c17 aes utf8 charset b64=' + aesEcb().encryptBase64('café', 'UTF-8'));
  rec('symmetric', 'c18 aes iso charset hex=' + CU.toHexString(aesEcb().encrypt('café', 'ISO-8859-1')));
  rec('symmetric', 'c19 aes iso charset b64=' + aesEcb().encryptBase64('café', 'ISO-8859-1'));
  { const a = newSym('AES/ECB/PKCS5Padding', null); rec('symmetric', 'c20 aes random key roundtrip=' + a.decryptStr(a.encrypt('random key'))); }
  rec('symmetric', 'c21 3des ecb hex=' + newSym('DESede/ECB/PKCS5Padding', utf8(KEY24)).encryptHex('legado crypto'));
  { const a = newSym('DESede/ECB/PKCS5Padding', utf8(KEY24)); rec('symmetric', 'c22 3des ecb roundtrip=' + a.decryptStr(a.encrypt('legado crypto'))); }
  rec('symmetric', 'c23 3des cbc hex=' + newSym('DESede/CBC/PKCS5Padding', utf8(KEY24)).setIv(IV8).encryptHex('legado crypto'));
  rec('symmetric', 'c24 3des trunc hex=' + newSym('DESede/ECB/PKCS5Padding', utf8(KEY24 + '01234567')).encryptHex('legado crypto'));
  rec('symmetric', 'c25 aes cbc base64 decrypt=' + aesCbc().decryptStr(aesCbc().encryptBase64('hello world')));
  flush();

  // ---------------- backupAes ----------------
  LC.LocalConfig.password = 'test-password';
  const c1 = new BA.BackupAES().encryptHex('backup payload');
  rec('backupAes', 'c01 password=test-password hex=' + c1);
  rec('backupAes', 'c02 roundtrip=' + new BA.BackupAES().decryptStr(c1));
  LC.LocalConfig.password = null;
  const c3 = new BA.BackupAES().encryptHex('backup payload');
  rec('backupAes', 'c03 null pwd hex=' + c3);
  LC.LocalConfig.password = '';
  rec('backupAes', 'c04 empty pwd equals null=' + (new BA.BackupAES().encryptHex('backup payload') === c3));
  LC.LocalConfig.password = 'second-password';
  rec('backupAes', 'c05 second pwd hex=' + new BA.BackupAES().encryptHex('backup payload'));
  flush();

  // ---------------- asymmetric ----------------
  function rsa2048Cipher(algorithm: string): any {
    return new ASYM.AsymmetricCrypto(algorithm).setPublicKey(RSA2048_PUB).setPrivateKey(RSA2048_PRI);
  }
  function rsa1024Cipher(algorithm: string): any {
    return new ASYM.AsymmetricCrypto(algorithm).setPublicKey(RSA1024_PUB).setPrivateKey(RSA1024_PRI);
  }
  {
    const c = new ASYM.AsymmetricCrypto('RSA/ECB/PKCS1Padding');
    rec('asymmetric', 'c01 pkcs1 setSelf=' + (c.setPublicKey(RSA2048_PUB) === c && c.setPrivateKey(RSA2048_PRI) === c).toString());
  }
  rec('asymmetric', 'c02 pkcs1 roundtrip=' + rsa2048Cipher('RSA/ECB/PKCS1Padding').decryptStr(rsa2048Cipher('RSA/ECB/PKCS1Padding').encrypt('hello rsa'), false));
  rec('asymmetric', 'c03 pkcs1 cipherLen=' + rsa2048Cipher('RSA/ECB/PKCS1Padding').encrypt('hello rsa').length);
  rec('asymmetric', 'c04 pkcs1 multi cipherLen=' + rsa2048Cipher('RSA/ECB/PKCS1Padding').encrypt(bytes600()).length);
  rec('asymmetric', 'c05 pkcs1 multi roundtrip=' + (CU.toHexString(rsa2048Cipher('RSA/ECB/PKCS1Padding').decrypt(rsa2048Cipher('RSA/ECB/PKCS1Padding').encrypt(bytes600()), false)) === CU.toHexString(bytes600())));
  rec('asymmetric', 'c06 pkcs1 hex roundtrip=' + rsa2048Cipher('RSA/ECB/PKCS1Padding').decryptStr(rsa2048Cipher('RSA/ECB/PKCS1Padding').encryptHex('hello rsa'), false));
  rec('asymmetric', 'c07 pkcs1 b64 roundtrip=' + rsa2048Cipher('RSA/ECB/PKCS1Padding').decryptStr(rsa2048Cipher('RSA/ECB/PKCS1Padding').encryptBase64('hello rsa'), false));
  rec('asymmetric', 'c08 pkcs1 decryptHex=' + CHARSETS.forName('UTF-8').decode(rsa2048Cipher('RSA/ECB/PKCS1Padding').decryptHex(rsa2048Cipher('RSA/ECB/PKCS1Padding').encryptHex('hello rsa'), false)));
  rec('asymmetric', 'c09 pkcs1 decryptBase64=' + CHARSETS.forName('UTF-8').decode(rsa2048Cipher('RSA/ECB/PKCS1Padding').decryptBase64(rsa2048Cipher('RSA/ECB/PKCS1Padding').encryptBase64('hello rsa'), false)));
  rec('asymmetric', 'c10 pkcs1 private encrypt roundtrip=' + rsa2048Cipher('RSA/ECB/PKCS1Padding').decryptStr(rsa2048Cipher('RSA/ECB/PKCS1Padding').encrypt('hello rsa', false), true));
  rec('asymmetric', 'c11 pkcs1 unicode roundtrip=' + rsa2048Cipher('RSA/ECB/PKCS1Padding').decryptStr(rsa2048Cipher('RSA/ECB/PKCS1Padding').encrypt('鸿蒙加密🔒'), false));
  rec('asymmetric', 'c12 rsa1024 cipherLen=' + rsa1024Cipher('RSA/ECB/PKCS1Padding').encrypt('hello rsa').length);
  rec('asymmetric', 'c13 rsa1024 roundtrip=' + rsa1024Cipher('RSA/ECB/PKCS1Padding').decryptStr(rsa1024Cipher('RSA/ECB/PKCS1Padding').encrypt('hello rsa'), false));
  rec('asymmetric', 'c14 nopad hex=' + rsa2048Cipher('RSA/ECB/NoPadding').encryptHex(bytes256()));
  rec('asymmetric', 'c15 nopad decrypt roundtrip=' + (CU.toHexString(rsa2048Cipher('RSA/ECB/NoPadding').decryptHex(rsa2048Cipher('RSA/ECB/NoPadding').encryptHex(bytes256()), false)) === CU.toHexString(bytes256())));
  rec('asymmetric', 'c16 oaep roundtrip=' + rsa2048Cipher('RSA/ECB/OAEPWithSHA-256AndMGF1Padding').decryptStr(rsa2048Cipher('RSA/ECB/OAEPWithSHA-256AndMGF1Padding').encrypt('oaep text'), false));
  rec('asymmetric', 'c17 oaep cipherLen=' + rsa2048Cipher('RSA/ECB/OAEPWithSHA-256AndMGF1Padding').encrypt('oaep text').length);
  rec('asymmetric', 'c18 oaep multi cipherLen=' + rsa2048Cipher('RSA/ECB/OAEPWithSHA-256AndMGF1Padding').encrypt(bytes400()).length);
  rec('asymmetric', 'c19 oaep multi roundtrip=' + (CU.toHexString(rsa2048Cipher('RSA/ECB/OAEPWithSHA-256AndMGF1Padding').decrypt(rsa2048Cipher('RSA/ECB/OAEPWithSHA-256AndMGF1Padding').encrypt(bytes400()), false)) === CU.toHexString(bytes400())));
  rec('asymmetric', 'c20 bad string key threw=' + threw(() => new ASYM.AsymmetricCrypto('RSA/ECB/PKCS1Padding').setPublicKey('not-a-key')));
  rec('asymmetric', 'c21 ctor created=' + (new ASYM.AsymmetricCrypto('RSA/ECB/PKCS1Padding') !== null).toString());
  flush();

  // ---------------- sign ----------------
  rec('sign', 'c01 noPrivate msg=' + errText(() => new SIGN.Sign('SHA256withRSA').sign('x')));
  rec('sign', 'c02 noPublic msg=' + errText(() => new SIGN.Sign('SHA256withRSA').verify(new Uint8Array(0), new Uint8Array(0))));
  { const s = new SIGN.Sign('SHA256withRSA'); const a = s.setPublicKey(RSA2048_PUB) === s; const b = s.setPrivateKey(RSA2048_PRI) === s; rec('sign', 'c03 setSelf=' + a.toString() + ',' + b.toString()); }
  rec('sign', 'c04 sha256withrsa signHex=' + new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA2048_PRI).signHex('legado sign test'));
  { const s = new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA2048_PRI).setPublicKey(RSA2048_PUB); rec('sign', 'c05 sha256withrsa verify=' + s.verify(utf8('legado sign test'), s.sign('legado sign test'))); }
  { const s = new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA2048_PRI).setPublicKey(RSA2048_PUB); rec('sign', 'c06 sha256withrsa tamperedData=' + s.verify(utf8('legado sign tesT'), s.sign('legado sign test'))); }
  { const s = new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA2048_PRI).setPublicKey(RSA2048_PUB); const sig = s.sign('legado sign test'); const bad = new Uint8Array(sig); bad[bad.length - 1] = bad[bad.length - 1] ^ 0x01; rec('sign', 'c07 sha256withrsa tamperedSig=' + s.verify(utf8('legado sign test'), bad)); }
  rec('sign', 'c08 sha1withrsa signHex=' + new SIGN.Sign('SHA1withRSA').setPrivateKey(RSA2048_PRI).signHex('legado sign test'));
  rec('sign', 'c09 sha384withrsa signHex=' + new SIGN.Sign('SHA384withRSA').setPrivateKey(RSA2048_PRI).signHex('legado sign test'));
  rec('sign', 'c10 sha512withrsa signHex=' + new SIGN.Sign('SHA512withRSA').setPrivateKey(RSA2048_PRI).signHex('legado sign test'));
  rec('sign', 'c11 md5withrsa signHex=' + new SIGN.Sign('MD5withRSA').setPrivateKey(RSA2048_PRI).signHex('legado sign test'));
  rec('sign', 'c12 sha256 signBytes=' + CU.toHexString(new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA2048_PRI).sign(utf8('legado sign test'))));
  rec('sign', 'c13 sha256 signStream=' + CU.toHexString(new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA2048_PRI).sign(utf8('legado sign test'))));
  rec('sign', 'c14 rsa1024 signHex=' + new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA1024_PRI).signHex('legado sign test'));
  { const s = new SIGN.Sign('SHA256withRSA').setPrivateKey(RSA1024_PRI).setPublicKey(RSA1024_PUB); rec('sign', 'c15 rsa1024 verify=' + s.verify(utf8('legado sign test'), s.sign('legado sign test'))); }
  { const s = new SIGN.Sign('SHA256withECDSA').setPrivateKey(EC256_PRI).setPublicKey(EC256_PUB); rec('sign', 'c16 ecdsa256 verify=' + s.verify(utf8('legado sign test'), s.sign('legado sign test'))); }
  { const s = new SIGN.Sign('SHA256withECDSA').setPrivateKey(EC256_PRI).setPublicKey(EC256_PUB); rec('sign', 'c17 ecdsa256 tamperedData=' + s.verify(utf8('legado sign tesT'), s.sign('legado sign test'))); }
  rec('sign', 'c18 ecdsa256 sigNonEmpty=' + (new SIGN.Sign('SHA256withECDSA').setPrivateKey(EC256_PRI).sign('legado sign test').length > 0));
  { const s = new SIGN.Sign('SHA384withECDSA').setPrivateKey(EC384_PRI).setPublicKey(EC384_PUB); rec('sign', 'c19 ecdsa384 verify=' + s.verify(utf8('legado sign test'), s.sign('legado sign test'))); }
  { const s = new SIGN.Sign('SHA384withECDSA').setPrivateKey(EC384_PRI).setPublicKey(EC384_PUB); rec('sign', 'c20 ecdsa384 tamperedData=' + s.verify(utf8('legado sign tesT'), s.sign('legado sign test'))); }
  flush();

  const target = join(REPO, 'out', 'case', 'help-h4-crypto', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: Object[] }): number => n + s.pages.length, 0), target }) + '\n');
}

function bytes600(): Uint8Array { const b = new Uint8Array(600); for (let i = 0; i < 600; i++) b[i] = i % 251; return b; }
function bytes400(): Uint8Array { const b = new Uint8Array(400); for (let i = 0; i < 400; i++) b[i] = i % 251; return b; }
function bytes256(): Uint8Array { const b = new Uint8Array(256); for (let i = 0; i < 256; i++) b[i] = i; return b; }

await main();
