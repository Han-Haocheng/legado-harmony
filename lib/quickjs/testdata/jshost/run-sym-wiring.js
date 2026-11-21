/* 离线校验 18 个 @Deprecated 加密包装的参数接线（不需要 OH 原生库）：
 * 用桩替换 __cipherCreate/__cipherSetIv/__cipherDo，检查每个包装到底传了什么
 * （transformation 字符串、key/iv 是原始字节还是 base64 解码后的字节、加/解密方向）。
 * 这些正是抄写时最容易错的地方，且与 AES 具体实现无关。
 */
import * as std from 'std';

var log = [];
function hex(bytes) {
  if (bytes === null || bytes === undefined) return '';
  var out = '';
  for (var i = 0; i < bytes.length; i++) {
    var v = bytes[i] & 0xFF;
    out += (v < 16 ? '0' : '') + v.toString(16);
  }
  return out;
}
globalThis.__hostCall = function (m, a) { return JSON.stringify({ ok: false, e: { n: 'Error', m: 'host not available' } }); };
globalThis.__hostStats = function () { return {}; };
globalThis.__cipherCreate = function (t, key, iv) {
  log.push({ op: 'create', t: String(t), key: hex(key), iv: hex(iv) });
  return log.length;
};
globalThis.__cipherSetIv = function (id, iv) { log.push({ op: 'setIv', iv: hex(iv) }); };
globalThis.__cipherDo = function (id, mode, data) {
  log.push({ op: 'do', mode: mode, data: hex(data) });
  return [65, 66];
};

var prelude = std.loadFile(scriptArgs[1]);
(0, eval)(prelude);

var pass = 0, fail = 0, failures = [];
function ok(name, cond, got) {
  if (cond) { pass++; } else { fail++; failures.push(name + ' :: ' + JSON.stringify(got)); }
}
function lastCreate() {
  for (var i = log.length - 1; i >= 0; i--) {
    if (log[i].op === 'create') return log[i];
  }
  return null;
}
function lastDo() {
  for (var i = log.length - 1; i >= 0; i--) {
    if (log[i].op === 'do') return log[i];
  }
  return null;
}
function utf8hex(s) {
  var out = '';
  for (var i = 0; i < s.length; i++) {
    var c = s.charCodeAt(i);
    if (c < 0x80) { out += (c < 16 ? '0' : '') + c.toString(16); }
  }
  return out;
}

// 1) aesEncodeToString 实际调 decryptStr（上游 bug 照抄）
log = [];
var r1 = java.aesEncodeToString('cipher', 'k', 'AES/CBC/PKCS5Padding', 'iv');
var c1 = lastCreate(), d1 = lastDo();
ok('wiring/aesEncodeToString-transformation', c1 !== null && c1.t === 'AES/CBC/PKCS5Padding', c1);
ok('wiring/aesEncodeToString-key-raw', c1 !== null && c1.key === '6b', c1);
ok('wiring/aesEncodeToString-iv-raw', c1 !== null && c1.iv === '6976', c1);
ok('wiring/aesEncodeToString-decrypts(bug)', d1 !== null && d1.mode === 1, d1);

// 2) aesEncodeToBase64String -> encrypt + base64
log = [];
var r2 = java.aesEncodeToBase64String('data', 'k', 'AES/CBC/PKCS5Padding', 'iv');
var d2 = lastDo();
ok('wiring/aesEncodeToBase64-encrypt', d2 !== null && d2.mode === 0 && d2.data === '64617461', d2);
ok('wiring/aesEncodeToBase64-result', r2 === 'QUI=', r2);

// 3) aesEncodeArgsBase64Str：key/iv 是原始字符串（不解 base64）
log = [];
java.aesEncodeArgsBase64Str('data', 'KEYB64', 'CBC', 'PKCS5Padding', 'ivraw');
var c3 = lastCreate();
ok('wiring/aesEncodeArgs-transformation', c3 !== null && c3.t === 'AES/CBC/PKCS5Padding', c3);
ok('wiring/aesEncodeArgs-key-raw', c3 !== null && c3.key === utf8hex('KEYB64'), c3);
ok('wiring/aesEncodeArgs-iv-raw', c3 !== null && c3.iv === utf8hex('ivraw'), c3);

// 4) aesDecodeArgsBase64Str：key/iv 都 base64 解码
log = [];
var keyB64 = java.base64Encode('0123456789abcdef');
var ivB64 = java.base64Encode('abcdefghijklmnop');
java.aesDecodeArgsBase64Str('cipher', keyB64, 'CBC', 'PKCS5Padding', ivB64);
var c4 = lastCreate();
ok('wiring/aesDecodeArgs-key-decoded', c4 !== null && c4.key === '30313233343536373839616263646566', c4);
ok('wiring/aesDecodeArgs-iv-decoded', c4 !== null && c4.iv === '6162636465666768696a6b6c6d6e6f70', c4);

// 5) tripleDESDecodeArgsBase64Str：key 解码，iv 是原始字节
log = [];
var k3 = java.base64Encode('123456789012345678901234');
java.tripleDESDecodeArgsBase64Str('cipher', k3, 'CBC', 'PKCS5Padding', 'abcdefgh');
var c5 = lastCreate();
ok('wiring/tripleDESDecodeArgs-t', c5 !== null && c5.t === 'DESede/CBC/PKCS5Padding', c5);
ok('wiring/tripleDESDecodeArgs-iv-raw', c5 !== null && c5.iv === utf8hex('abcdefgh'), c5);
ok('wiring/tripleDESDecodeArgs-key-len', c5 !== null && c5.key.length === 48, c5);

// 6) tripleDESDecodeStr：key/iv 都是原始字符串
log = [];
java.tripleDESDecodeStr('cipher', '123456789012345678901234', 'CBC', 'PKCS5Padding', 'iv');
var c6 = lastCreate();
ok('wiring/tripleDESDecodeStr-t', c6 !== null && c6.t === 'DESede/CBC/PKCS5Padding', c6);
ok('wiring/tripleDESDecodeStr-key-raw', c6 !== null && c6.key === utf8hex('123456789012345678901234'), c6);

// 7) desDecodeToString：transformation 原样传，输入按 hex/base64 sniff
log = [];
java.desDecodeToString(java.hexEncodeToString('X'), 'k', 'DES/CBC/PKCS5Padding', 'iv');
var c7 = lastCreate(), d7 = lastDo();
ok('wiring/des-t', c7 !== null && c7.t === 'DES/CBC/PKCS5Padding', c7);
ok('wiring/des-decrypt-hex-input', d7 !== null && d7.mode === 1 && d7.data === '58', d7);

// 8) setIv 走 __cipherSetIv
log = [];
var cipher = java.createSymmetricCrypto('AES/CBC/PKCS5Padding', 'k', 'iv1');
cipher.setIv('iv2');
ok('wiring/setIv', log.length > 0 && log[log.length - 1].op === 'setIv' &&
  log[log.length - 1].iv === utf8hex('iv2'), log);

// 9) 解密方向：decryptBase64 / decryptHex
log = [];
java.createSymmetricCrypto('AES/CBC/PKCS5Padding', 'k', 'iv').decryptBase64('QUJD');
var d9 = lastDo();
ok('wiring/decryptBase64', d9 !== null && d9.mode === 1 && d9.data === '414243', d9);
log = [];
java.createSymmetricCrypto('AES/CBC/PKCS5Padding', 'k', 'iv').decryptHex('414243');
var d10 = lastDo();
ok('wiring/decryptHex', d10 !== null && d10.mode === 1 && d10.data === '414243', d10);

// 10) 随机密钥（key == null）显式报错
var keyErr = null;
try { java.createSymmetricCrypto('AES/CBC/PKCS5Padding', null, null); } catch (e) { keyErr = e; }
ok('wiring/null-key-throws', keyErr !== null && keyErr.name === 'IllegalArgumentException',
  keyErr === null ? 'no throw' : keyErr.name);

for (var f = 0; f < failures.length; f++) console.log('FAIL ' + failures[f]);
console.log('SYM-WIRING pass=' + pass + ' fail=' + fail);
std.exit(fail === 0 ? 0 : 1);
