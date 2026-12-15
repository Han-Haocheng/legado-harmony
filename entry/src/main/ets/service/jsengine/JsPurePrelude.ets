/**
 * L3-a：JS 侧 prelude（P 纯计算为主）。
 *
 * 逐行对齐上游（行号见注释）：
 *  - app/src/main/java/io/legado/app/help/JsExtensions.kt（strToBytes/base64Decode/hexEncode/
 *    timeFormat/timeFormatUTC/encodeURI/htmlFormat/t2s/s2t/toNumChapter/toURL/randomUUID）
 *  - app/src/main/java/io/legado/app/help/JsEncodeUtils.kt（md5Encode/md5Encode16/
 *    createSymmetricCrypto/digestHex/HMacHex/…）
 *  - app/src/main/java/io/legado/app/help/crypto/SymmetricCryptoAndroid.kt（加解密语义）
 *  - app/src/main/java/io/legado/app/utils/EncoderUtils.kt（base64 flags）
 *  - app/src/main/java/io/legado/app/utils/JsURL.kt（host/origin/pathname/searchParams）
 *
 * 为什么不是"全部在 JS 里写"：
 *  - 纯字节/编码（md5/base64/hex/UTF-8/URLEncoder/时间格式/toURL）留 JS：这些是规则里最频繁
 *    的一类调用（md5 759 次 / base64 249 次），留在 JS 可以省掉每次一次 NAPI 往返；
 *  - 已经有 ArkTS 唯一真源的（t2s/s2t/htmlFormat/toNumChapter/randomUUID）走宿主桥，
 *    避免同一张表在 JS 与 ArkTS 各存一份然后漂移；
 *  - 引擎回调（getString/put/…）与加密（CryptoArchitectureKit）必须走宿主桥。
 *
 * QuickJS 没有 TextEncoder/TextDecoder/btoa/atob，也没有 WHATWG URL，所以 UTF-8、base64、
 * URL 解析都在这里手写，语义按 JVM 侧对齐。
 *
 * 字节的 JS 形态：上游 ByteArray 在 Rhino 里是 NativeJavaArray，元素是**有符号** byte
 * （-128..127）。这里保持一致，规则里 s[0] < 0 之类的判断才不会变。
 *
 * 宿主协议：__hostCall(method, argsJson) -> '{"ok":true,"v":...}' | '{"ok":false,"e":{n,m,s}}'
 * 失败信封在 JS 侧还原成同名异常（上游 java.* 抛的就是这些异常）。
 */

/** createRuntime 时传入的 prelude；替换 JsEngineProtocol.JS_L3_PRELUDE 里的 java 桩。 */
export const JS_PURE_PRELUDE: string = `
(function () {
  'use strict';

  var __host = globalThis.__hostCall;
  var __hostStats = globalThis.__hostStats;

  function __noHost(method) {
    throw new Error('L3 host bridge is not bound (setHostObject was not called): java.' + method);
  }

  /* 宿主调用：method + JSON 参数数组 -> 宿主信封 {"ok":true,"v":...} 或 {"ok":false,"e":{n,m,s}} */
  function __call(method, args) {
    if (typeof __host !== 'function') {
      __noHost(method);
    }
    var raw = __host(method, JSON.stringify(args));
    if (raw === undefined || raw === null || raw === '') {
      return undefined;
    }
    var env;
    try {
      env = JSON.parse(raw);
    } catch (e) {
      throw new Error('host(' + method + ') returned malformed JSON');
    }
    if (env === null || env === undefined || env.ok !== true) {
      var info = (env && env.e) ? env.e : {};
      var err = new Error(info.m === undefined ? ('host ' + method + ' failed') : String(info.m));
      err.name = info.n === undefined ? 'Error' : String(info.n);
      if (info.s !== undefined) {
        err.stack = String(info.s);
      }
      throw err;
    }
    return env.v;
  }

  /* java String.getBytes(UTF_8) 口径：未配对代理项写成 '?'(0x3F)。 */
  function __utf8Encode(str) {
    var s = (str === null || str === undefined) ? '' : String(str);
    var out = [];
    for (var i = 0; i < s.length; i++) {
      var c = s.charCodeAt(i);
      if (c >= 0xD800 && c <= 0xDBFF) {
        var c2 = (i + 1 < s.length) ? s.charCodeAt(i + 1) : -1;
        if (c2 >= 0xDC00 && c2 <= 0xDFFF) {
          var cp = 0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00);
          out.push(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3F),
            0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
          i++;
        } else {
          out.push(0x3F);
        }
      } else if (c >= 0xDC00 && c <= 0xDFFF) {
        out.push(0x3F);
      } else if (c < 0x80) {
        out.push(c);
      } else if (c < 0x800) {
        out.push(0xC0 | (c >> 6), 0x80 | (c & 0x3F));
      } else {
        out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
      }
    }
    return out;
  }

  /* new String(bytes, UTF_8) 口径：非法序列用 U+FFFD 替换，按字节推进。 */
  function __utf8Decode(bytes) {
    if (bytes === null || bytes === undefined) {
      return '';
    }
    var n = bytes.length;
    var out = '';
    var i = 0;
    while (i < n) {
      var b = bytes[i] & 0xFF;
      var need = 0;
      var cp = 0;
      if (b < 0x80) {
        out += String.fromCharCode(b);
        i++;
        continue;
      } else if (b >= 0xC2 && b <= 0xDF) {
        need = 1;
        cp = b & 0x1F;
      } else if (b >= 0xE0 && b <= 0xEF) {
        need = 2;
        cp = b & 0x0F;
      } else if (b >= 0xF0 && b <= 0xF4) {
        need = 3;
        cp = b & 0x07;
      } else {
        out += '\\uFFFD';
        i++;
        continue;
      }
      var ok = true;
      var k;
      for (k = 1; k <= need; k++) {
        if (i + k >= n) {
          ok = false;
          break;
        }
        var c = bytes[i + k] & 0xFF;
        if (c < 0x80 || c > 0xBF) {
          ok = false;
          break;
        }
        cp = (cp << 6) | (c & 0x3F);
      }
      if (ok) {
        if (need === 1 && cp < 0x80) { ok = false; }
        if (need === 2 && cp < 0x800) { ok = false; }
        if (need === 3 && cp < 0x10000) { ok = false; }
        if (cp > 0x10FFFF) { ok = false; }
        if (cp >= 0xD800 && cp <= 0xDFFF) { ok = false; }
      }
      if (!ok) {
        out += '\\uFFFD';
        i++;
        continue;
      }
      i += need + 1;
      if (cp < 0x10000) {
        out += String.fromCharCode(cp);
      } else {
        var v = cp - 0x10000;
        out += String.fromCharCode(0xD800 + (v >> 10), 0xDC00 + (v & 0x3FF));
      }
    }
    return out;
  }

  /* Rhino 里 ByteArray 是有符号 byte（0xFF -> -1），保持一致。 */
  function __toSigned(arr) {
    var out = [];
    for (var i = 0; i < arr.length; i++) {
      var v = arr[i] & 0xFF;
      out.push(v > 127 ? v - 256 : v);
    }
    return out;
  }

  function __bytesOf(v) {
    if (v === null || v === undefined) {
      return [];
    }
    if (typeof v === 'string') {
      return __utf8Encode(v);
    }
    if (typeof v === 'object' && typeof v.length === 'number') {
      var out = [];
      for (var i = 0; i < v.length; i++) {
        out.push(v[i] & 0xFF);
      }
      return out;
    }
    return [];
  }

  var __MD5_S = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21];
  var __MD5_K = (function () {
    var k = [];
    for (var i = 0; i < 64; i++) {
      k.push(Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) | 0);
    }
    return k;
  })();

  function __md5Bytes(bytes) {
    var msg = bytes.slice(0);
    var bitLen = msg.length * 8;
    msg.push(0x80);
    while (msg.length % 64 !== 56) {
      msg.push(0);
    }
    var lo = bitLen >>> 0;
    var hi = Math.floor(bitLen / 4294967296) >>> 0;
    msg.push(lo & 0xFF, (lo >>> 8) & 0xFF, (lo >>> 16) & 0xFF, (lo >>> 24) & 0xFF);
    msg.push(hi & 0xFF, (hi >>> 8) & 0xFF, (hi >>> 16) & 0xFF, (hi >>> 24) & 0xFF);
    var a0 = 0x67452301 | 0;
    var b0 = 0xefcdab89 | 0;
    var c0 = 0x98badcfe | 0;
    var d0 = 0x10325476 | 0;
    var m = [];
    for (var off = 0; off < msg.length; off += 64) {
      var j;
      for (j = 0; j < 16; j++) {
        m[j] = (msg[off + j * 4] & 0xFF) |
          ((msg[off + j * 4 + 1] & 0xFF) << 8) |
          ((msg[off + j * 4 + 2] & 0xFF) << 16) |
          ((msg[off + j * 4 + 3] & 0xFF) << 24);
      }
      var A = a0;
      var B = b0;
      var C = c0;
      var D = d0;
      for (j = 0; j < 64; j++) {
        var F;
        var g;
        if (j < 16) {
          F = (B & C) | (~B & D);
          g = j;
        } else if (j < 32) {
          F = (D & B) | (~D & C);
          g = (5 * j + 1) % 16;
        } else if (j < 48) {
          F = B ^ C ^ D;
          g = (3 * j + 5) % 16;
        } else {
          F = C ^ (B | ~D);
          g = (7 * j) % 16;
        }
        var tmp = D;
        D = C;
        C = B;
        var sum = (A + F + __MD5_K[j] + m[g]) | 0;
        var sh = __MD5_S[j];
        B = (B + (((sum << sh) | (sum >>> (32 - sh))) | 0)) | 0;
        A = tmp;
      }
      a0 = (a0 + A) | 0;
      b0 = (b0 + B) | 0;
      c0 = (c0 + C) | 0;
      d0 = (d0 + D) | 0;
    }
    var out = [];
    var words = [a0, b0, c0, d0];
    for (var w = 0; w < 4; w++) {
      out.push(words[w] & 0xFF, (words[w] >>> 8) & 0xFF,
        (words[w] >>> 16) & 0xFF, (words[w] >>> 24) & 0xFF);
    }
    return out;
  }

  function __hexOf(bytes) {
    var HEX = '0123456789abcdef';
    var out = '';
    for (var i = 0; i < bytes.length; i++) {
      var v = bytes[i] & 0xFF;
      out += HEX.charAt(v >>> 4) + HEX.charAt(v & 0x0F);
    }
    return out;
  }

  function __hexToBytes(hex) {
    var s = (hex === null || hex === undefined) ? '' : String(hex);
    if (s.length % 2 !== 0) {
      throw new Error('Hex input must contain an even number of characters');
    }
    var out = [];
    for (var i = 0; i < s.length; i += 2) {
      var pair = s.substring(i, i + 2);
      if (!/^[0-9a-fA-F]{2}$/.test(pair)) {
        throw new Error('Invalid hex character: ' + pair);
      }
      var v = parseInt(pair, 16);
      out.push(v > 127 ? v - 256 : v);
    }
    return out;
  }

  /* android.util.Base64 flags: DEFAULT=0(76列折行+末尾\\n) NO_PADDING=1 NO_WRAP=2 CRLF=4 URL_SAFE=8 */
  var __B64_STD = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  var __B64_URL = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

  function __base64EncodeBytes(bytes, flags) {
    var f = (flags === null || flags === undefined) ? 0 : (flags | 0);
    var alphabet = (f & 8) !== 0 ? __B64_URL : __B64_STD;
    var raw = '';
    var i;
    for (i = 0; i + 2 < bytes.length; i += 3) {
      var b0 = bytes[i] & 0xFF;
      var b1 = bytes[i + 1] & 0xFF;
      var b2 = bytes[i + 2] & 0xFF;
      raw += alphabet.charAt(b0 >> 2);
      raw += alphabet.charAt(((b0 & 0x03) << 4) | (b1 >> 4));
      raw += alphabet.charAt(((b1 & 0x0F) << 2) | (b2 >> 6));
      raw += alphabet.charAt(b2 & 0x3F);
    }
    var rest = bytes.length - i;
    if (rest === 1) {
      var x0 = bytes[i] & 0xFF;
      raw += alphabet.charAt(x0 >> 2);
      raw += alphabet.charAt((x0 & 0x03) << 4);
      if ((f & 1) === 0) {
        raw += '==';
      }
    } else if (rest === 2) {
      var y0 = bytes[i] & 0xFF;
      var y1 = bytes[i + 1] & 0xFF;
      raw += alphabet.charAt(y0 >> 2);
      raw += alphabet.charAt(((y0 & 0x03) << 4) | (y1 >> 4));
      raw += alphabet.charAt((y1 & 0x0F) << 2);
      if ((f & 1) === 0) {
        raw += '=';
      }
    }
    if ((f & 2) !== 0 || raw.length === 0) {
      return raw;
    }
    var eol = (f & 4) !== 0 ? '\\r\\n' : '\\n';
    var out = '';
    for (i = 0; i < raw.length; i += 76) {
      out += raw.substring(i, i + 76) + eol;
    }
    return out;
  }

  /* 宽松解码：吃掉空白、缺省 '=' 填充、url-safe 的 -_（对齐 Hutool Base64.decode）。 */
  function __base64DecodeToBytes(str) {
    var s = (str === null || str === undefined) ? '' : String(str);
    var clean = '';
    var i;
    for (i = 0; i < s.length; i++) {
      var ch = s.charAt(i);
      if (ch === ' ' || ch === '\\n' || ch === '\\r' || ch === '\\t' || ch === '\\f') {
        continue;
      }
      if (ch === '=') {
        break;
      }
      if (ch === '-') {
        clean += '+';
      } else if (ch === '_') {
        clean += '/';
      } else if (__B64_STD.indexOf(ch) >= 0) {
        clean += ch;
      }
    }
    var pad = clean.length % 4;
    if (pad === 1) {
      clean = clean.substring(0, clean.length - 1);
      pad = 0;
    } else if (pad === 2) {
      clean += '==';
    } else if (pad === 3) {
      clean += '=';
    }
    var out = [];
    for (i = 0; i < clean.length; i += 4) {
      var c0 = __B64_STD.indexOf(clean.charAt(i));
      var c1 = __B64_STD.indexOf(clean.charAt(i + 1));
      var has2 = clean.charAt(i + 2) !== '=';
      var has3 = clean.charAt(i + 3) !== '=';
      var c2 = has2 ? __B64_STD.indexOf(clean.charAt(i + 2)) : 0;
      var c3 = has3 ? __B64_STD.indexOf(clean.charAt(i + 3)) : 0;
      if (c0 < 0) { c0 = 0; }
      if (c1 < 0) { c1 = 0; }
      if (c2 < 0) { c2 = 0; }
      if (c3 < 0) { c3 = 0; }
      out.push((c0 << 2) | (c1 >> 4));
      if (has2) {
        out.push(((c1 & 0x0F) << 4) | (c2 >> 2));
      }
      if (has2 && has3) {
        out.push(((c2 & 0x03) << 6) | c3);
      }
    }
    return __toSigned(out);
  }

  /* java.net.URLEncoder.encode(String, "UTF-8")：空格 -> '+'，保留 [A-Za-z0-9.-*_] */
  function __urlEncode(str) {
    var bytes = __utf8Encode(str);
    var out = '';
    for (var i = 0; i < bytes.length; i++) {
      var b = bytes[i] & 0xFF;
      if ((b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) ||
        b === 0x2E || b === 0x2D || b === 0x2A || b === 0x5F) {
        out += String.fromCharCode(b);
      } else if (b === 0x20) {
        out += '+';
      } else {
        out += '%' + (b < 16 ? '0' : '') + b.toString(16).toUpperCase();
      }
    }
    return out;
  }

  var __WEEK = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  var __WEEK_FULL = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

  /* SimpleDateFormat 常用模式；offsetMs=null 走本地时区，数字走固定偏移（SimpleTimeZone(rawOffset)）。 */
  function __formatDate(timeMs, pattern, offsetMs) {
    var t = (typeof timeMs === 'number') ? timeMs : Number(timeMs);
    if (isNaN(t)) {
      return null;
    }
    var d = new Date(t);
    var fixed = (offsetMs !== null && offsetMs !== undefined);
    var shifted = fixed ? new Date(t + offsetMs) : d;
    var year = fixed ? shifted.getUTCFullYear() : d.getFullYear();
    var month = (fixed ? shifted.getUTCMonth() : d.getMonth()) + 1;
    var day = fixed ? shifted.getUTCDate() : d.getDate();
    var hour = fixed ? shifted.getUTCHours() : d.getHours();
    var minute = fixed ? shifted.getUTCMinutes() : d.getMinutes();
    var second = fixed ? shifted.getUTCSeconds() : d.getSeconds();
    var ms = fixed ? shifted.getUTCMilliseconds() : d.getMilliseconds();
    var week = fixed ? shifted.getUTCDay() : d.getDay();
    var p2 = function (v) { return (v < 10 ? '0' : '') + v; };
    var p3 = function (v) { return (v < 10 ? '00' : (v < 100 ? '0' : '')) + v; };
    var out = '';
    var i = 0;
    var pat = String(pattern);
    while (i < pat.length) {
      var ch = pat.charAt(i);
      if (ch === "'") {
        i++;
        while (i < pat.length && pat.charAt(i) !== "'") {
          out += pat.charAt(i);
          i++;
        }
        i++;
        continue;
      }
      var run = 1;
      while (i + run < pat.length && pat.charAt(i + run) === ch) {
        run++;
      }
      if (ch === 'y') {
        out += (run === 2) ? p2(year % 100) : String(year);
      } else if (ch === 'M') {
        out += (run >= 2) ? p2(month) : String(month);
      } else if (ch === 'd') {
        out += (run >= 2) ? p2(day) : String(day);
      } else if (ch === 'H') {
        out += (run >= 2) ? p2(hour) : String(hour);
      } else if (ch === 'm') {
        out += (run >= 2) ? p2(minute) : String(minute);
      } else if (ch === 's') {
        out += (run >= 2) ? p2(second) : String(second);
      } else if (ch === 'S') {
        out += p3(ms);
      } else if (ch === 'a') {
        out += (hour < 12) ? 'AM' : 'PM';
      } else if (ch === 'E') {
        out += (run >= 4) ? __WEEK_FULL[week] : __WEEK[week];
      } else {
        for (var k = 0; k < run; k++) {
          out += ch;
        }
      }
      i += run;
    }
    return out;
  }

  function __urlDecode(s) {
    var str = String(s).replace(/\\+/g, ' ');
    var bytes = [];
    var i = 0;
    while (i < str.length) {
      var ch = str.charAt(i);
      if (ch === '%') {
        var hex = str.substring(i + 1, i + 3);
        if (/^[0-9a-fA-F]{2}$/.test(hex)) {
          bytes.push(parseInt(hex, 16));
          i += 3;
          continue;
        }
      }
      var enc = __utf8Encode(ch);
      for (var k = 0; k < enc.length; k++) {
        bytes.push(enc[k]);
      }
      i++;
    }
    return __utf8Decode(bytes);
  }

  /* java.net.URL 的最小实现 + 上游 JsURL 字段口径（含 origin 那个 bug，JsURL.kt:24-28）。 */
  function __parseUrl(urlStr) {
    var input = String(urlStr);
    var m = /^([a-zA-Z][a-zA-Z0-9+.-]*):\\/\\/([^\\/?#]*)([^?#]*)(?:\\?([^#]*))?(?:#(.*))?$/.exec(input);
    if (m === null) {
      throw new Error('MalformedURLException: no protocol: ' + input);
    }
    var protocol = m[1].toLowerCase();
    var authority = m[2];
    var path = m[3];
    var query = (m[4] === undefined) ? null : m[4];
    var hostPart = authority;
    var at = authority.lastIndexOf('@');
    if (at >= 0) {
      hostPart = authority.substring(at + 1);
    }
    var host = '';
    var port = -1;
    if (hostPart.charAt(0) === '[') {
      var close = hostPart.indexOf(']');
      host = hostPart.substring(1, close);
      if (close + 1 < hostPart.length && hostPart.charAt(close + 1) === ':') {
        port = parseInt(hostPart.substring(close + 2), 10);
      }
    } else {
      var portIdx = hostPart.lastIndexOf(':');
      if (portIdx >= 0) {
        host = hostPart.substring(0, portIdx);
        var pt = hostPart.substring(portIdx + 1);
        port = (pt === '') ? -1 : parseInt(pt, 10);
        if (isNaN(port)) {
          throw new Error('MalformedURLException: invalid port: ' + input);
        }
      } else {
        host = hostPart;
      }
    }
    var origin;
    if (port > 0) {
      origin = protocol + '://' + host + ':' + input + ':' + port;
    } else {
      origin = protocol + '://' + host + ':' + input;
    }
    var searchParams = null;
    if (query !== null) {
      searchParams = {};
      var parts = String(query).split('&');
      for (var i = 0; i < parts.length; i++) {
        var kv = parts[i].split('=');
        if (kv.length < 2) {
          throw new Error('ArrayIndexOutOfBoundsException: ' + parts[i]);
        }
        searchParams[kv[0]] = __urlDecode(kv.slice(1).join('='));
      }
    }
    return {
      protocol: protocol,
      host: host,
      port: port,
      origin: origin,
      pathname: path,
      query: query,
      searchParams: searchParams
    };
  }

  function __resolveUrl(relative, baseUrl) {
    var rel = String(relative);
    var base = __parseUrl(baseUrl);
    if (/^[a-zA-Z][a-zA-Z0-9+.-]*:\\/\\//.test(rel)) {
      return __parseUrl(rel);
    }
    var authority = base.host + (base.port > 0 ? ':' + base.port : '');
    var basePath = (base.pathname === '') ? '/' : base.pathname;
    if (rel.charAt(0) === '/') {
      return __parseUrl(base.protocol + '://' + authority + rel);
    }
    if (rel.charAt(0) === '?') {
      return __parseUrl(base.protocol + '://' + authority + basePath + rel);
    }
    var dir = basePath.substring(0, basePath.lastIndexOf('/') + 1);
    return __parseUrl(base.protocol + '://' + authority + dir + rel);
  }

  function __jsUrl(urlStr, baseUrl) {
    var u = (baseUrl === null || baseUrl === undefined || baseUrl === '')
      ? __parseUrl(urlStr) : __resolveUrl(urlStr, baseUrl);
    return {
      host: u.host,
      origin: u.origin,
      pathname: u.pathname,
      searchParams: u.searchParams
    };
  }

  function __bytesArg(v) {
    if (v === null || v === undefined) {
      return null;
    }
    if (typeof v === 'string') {
      return __utf8Encode(v);
    }
    return __bytesOf(v);
  }

  function __strArg(v) {
    return (v === null || v === undefined) ? null : String(v);
  }

  // ------------------------------------------------------- SHA-1 / SHA-256 ---
  // java.security.MessageDigest 的同步等价实现（ArkTS cryptoFramework 是 async-only，
  // 同步的 JS 回调里没法 await，所以摘要这一层必须在 JS 里算完整）。
  function __sha256Bytes(bytes) {
    var K = [0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
      0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
      0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
      0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
      0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
      0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2];
    var msg = bytes.slice(0);
    var bitLenHi = Math.floor((bytes.length * 8) / 4294967296);
    var bitLenLo = (bytes.length * 8) >>> 0;
    msg.push(0x80);
    while (msg.length % 64 !== 56) {
      msg.push(0);
    }
    msg.push((bitLenHi >>> 24) & 0xFF, (bitLenHi >>> 16) & 0xFF, (bitLenHi >>> 8) & 0xFF, bitLenHi & 0xFF);
    msg.push((bitLenLo >>> 24) & 0xFF, (bitLenLo >>> 16) & 0xFF, (bitLenLo >>> 8) & 0xFF, bitLenLo & 0xFF);
    var h = [0x6a09e667 | 0, 0xbb67ae85 | 0, 0x3c6ef372 | 0, 0xa54ff53a | 0,
      0x510e527f | 0, 0x9b05688c | 0, 0x1f83d9ab | 0, 0x5be0cd19 | 0];
    var w = new Array(64);
    for (var off = 0; off < msg.length; off += 64) {
      var t;
      for (t = 0; t < 16; t++) {
        w[t] = ((msg[off + t * 4] & 0xFF) << 24) | ((msg[off + t * 4 + 1] & 0xFF) << 16) |
          ((msg[off + t * 4 + 2] & 0xFF) << 8) | (msg[off + t * 4 + 3] & 0xFF);
      }
      for (t = 16; t < 64; t++) {
        var x = w[t - 15];
        var y = w[t - 2];
        var s0 = ((x >>> 7) | (x << 25)) ^ ((x >>> 18) | (x << 14)) ^ (x >>> 3);
        var s1 = ((y >>> 17) | (y << 15)) ^ ((y >>> 19) | (y << 13)) ^ (y >>> 10);
        w[t] = (w[t - 16] + s0 + w[t - 7] + s1) | 0;
      }
      var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
      for (t = 0; t < 64; t++) {
        var S1 = ((e >>> 6) | (e << 26)) ^ ((e >>> 11) | (e << 21)) ^ ((e >>> 25) | (e << 7));
        var ch = (e & f) ^ (~e & g);
        var temp1 = (hh + S1 + ch + K[t] + w[t]) | 0;
        var S0 = ((a >>> 2) | (a << 30)) ^ ((a >>> 13) | (a << 19)) ^ ((a >>> 22) | (a << 10));
        var maj = (a & b) ^ (a & c) ^ (b & c);
        var temp2 = (S0 + maj) | 0;
        hh = g; g = f; f = e;
        e = (d + temp1) | 0;
        d = c; c = b; b = a;
        a = (temp1 + temp2) | 0;
      }
      h[0] = (h[0] + a) | 0; h[1] = (h[1] + b) | 0;
      h[2] = (h[2] + c) | 0; h[3] = (h[3] + d) | 0;
      h[4] = (h[4] + e) | 0; h[5] = (h[5] + f) | 0;
      h[6] = (h[6] + g) | 0; h[7] = (h[7] + hh) | 0;
    }
    var out = [];
    for (var i = 0; i < 8; i++) {
      out.push((h[i] >>> 24) & 0xFF, (h[i] >>> 16) & 0xFF, (h[i] >>> 8) & 0xFF, h[i] & 0xFF);
    }
    return out;
  }

  function __sha1Bytes(bytes) {
    var msg = bytes.slice(0);
    var bitLenHi = Math.floor((bytes.length * 8) / 4294967296);
    var bitLenLo = (bytes.length * 8) >>> 0;
    msg.push(0x80);
    while (msg.length % 64 !== 56) {
      msg.push(0);
    }
    msg.push((bitLenHi >>> 24) & 0xFF, (bitLenHi >>> 16) & 0xFF, (bitLenHi >>> 8) & 0xFF, bitLenHi & 0xFF);
    msg.push((bitLenLo >>> 24) & 0xFF, (bitLenLo >>> 16) & 0xFF, (bitLenLo >>> 8) & 0xFF, bitLenLo & 0xFF);
    var h0 = 0x67452301 | 0, h1 = 0xEFCDAB89 | 0, h2 = 0x98BADCFE | 0, h3 = 0x10325476 | 0, h4 = 0xC3D2E1F0 | 0;
    var w = new Array(80);
    for (var off = 0; off < msg.length; off += 64) {
      var t;
      for (t = 0; t < 16; t++) {
        w[t] = ((msg[off + t * 4] & 0xFF) << 24) | ((msg[off + t * 4 + 1] & 0xFF) << 16) |
          ((msg[off + t * 4 + 2] & 0xFF) << 8) | (msg[off + t * 4 + 3] & 0xFF);
      }
      for (t = 16; t < 80; t++) {
        var x = w[t - 3] ^ w[t - 8] ^ w[t - 14] ^ w[t - 16];
        w[t] = (x << 1) | (x >>> 31);
      }
      var a = h0, b = h1, c = h2, d = h3, e = h4;
      for (t = 0; t < 80; t++) {
        var f;
        var k;
        if (t < 20) { f = (b & c) | (~b & d); k = 0x5A827999; }
        else if (t < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1; }
        else if (t < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDC; }
        else { f = b ^ c ^ d; k = 0xCA62C1D6; }
        var temp = ((((a << 5) | (a >>> 27)) + f + e + k + w[t]) | 0);
        e = d; d = c; c = (b << 30) | (b >>> 2); b = a; a = temp;
      }
      h0 = (h0 + a) | 0; h1 = (h1 + b) | 0; h2 = (h2 + c) | 0;
      h3 = (h3 + d) | 0; h4 = (h4 + e) | 0;
    }
    var out = [];
    var hs = [h0, h1, h2, h3, h4];
    for (var i = 0; i < 5; i++) {
      out.push((hs[i] >>> 24) & 0xFF, (hs[i] >>> 16) & 0xFF, (hs[i] >>> 8) & 0xFF, hs[i] & 0xFF);
    }
    return out;
  }

  /* MessageDigest 算法名 -> 实现（大小写与连字符两种写法都吃） */
  function __digestBytes(bytes, algorithm) {
    var a = String(algorithm === null || algorithm === undefined ? '' : algorithm)
      .toUpperCase().replace(/-/g, '');
    if (a === 'MD5') { return __toSigned(__md5Bytes(bytes)); }
    if (a === 'SHA1') { return __toSigned(__sha1Bytes(bytes)); }
    if (a === 'SHA256') { return __toSigned(__sha256Bytes(bytes)); }
    var err = new Error('Unsupported digest algorithm: ' + algorithm);
    err.name = 'NoSuchAlgorithmException';
    throw err;
  }

  /* Mac.getInstance 算法名：HmacMD5 / HmacSHA1 / HmacSHA256 */
  function __hmacBytes(key, data, algorithm) {
    var a = String(algorithm === null || algorithm === undefined ? '' : algorithm)
      .toUpperCase().replace(/-/g, '');
    var inner = a.replace(/^HMAC/, '');
    var block = 64;
    var k = __bytesOf(key);
    if (k.length === 0) {
      // javax.crypto.spec.SecretKeySpec 拒绝空 key：IllegalArgumentException("Empty key")
      var emptyErr = new Error('Empty key');
      emptyErr.name = 'IllegalArgumentException';
      throw emptyErr;
    }
    if (k.length > block) {
      k = __digestBytes(k, inner);
      for (var z = 0; z < k.length; z++) {
        k[z] = k[z] & 0xFF;
      }
    }
    while (k.length < block) {
      k.push(0);
    }
    var ipad = [];
    var opad = [];
    for (var i = 0; i < block; i++) {
      ipad.push((k[i] & 0xFF) ^ 0x36);
      opad.push((k[i] & 0xFF) ^ 0x5C);
    }
    var d = __bytesOf(data);
    var innerBytes = __digestBytes(ipad.concat(d), inner);
    return __digestBytes(opad.concat(innerBytes), inner);
  }

  /* SymmetricCryptoAndroid 的 JS 面：真正的加解密走原生 OH_Crypto*（同步 C 接口），
   * 因为 ArkTS 的 cryptoFramework 全是 async，同步回调里没法 await。 */
  function __isHexStr(s) {
    return s.length === 0 || /^[0-9a-fA-F]+$/.test(s);
  }

  /* 上游 decrypt(data: String)：偶数长度且全是 hex 字符时按 hex 解，否则按 base64 解。 */
  function __symInputBytes(data) {
    if (typeof data === 'string') {
      if (__isHexStr(data) && data.length % 2 === 0) {
        return __hexToBytes(data);
      }
      return __base64DecodeToBytes(data);
    }
    var bytes = __bytesArg(data);
    return bytes === null ? [] : bytes;
  }

  function __symPlainBytes(data) {
    if (typeof data === 'string') {
      return __utf8Encode(data);
    }
    var bytes = __bytesArg(data);
    return bytes === null ? [] : bytes;
  }

  function __symmetricCrypto(transformation, key, iv) {
    if (typeof globalThis.__cipherCreate !== 'function') {
      var missing = new Error('native crypto not available (__cipherCreate missing)');
      missing.name = 'CryptoUnavailableError';
      throw missing;
    }
    var keyBytes = __bytesArg(key);
    if (keyBytes === null) {
      // 上游 key 为 null 时用 KeyGenerator 生成随机密钥；随机密钥解不出任何东西，
      // 这里按"不可支持"显式报错（见 L3-HOST-BRIDGE.md 已知差异）。
      var keyErr = new Error('random key (key == null) is not supported');
      keyErr.name = 'IllegalArgumentException';
      throw keyErr;
    }
    var ivBytes = __bytesArg(iv);
    if (ivBytes === null) {
      ivBytes = [];
    }
    var id = globalThis.__cipherCreate(String(transformation), keyBytes, ivBytes);
    var self = {};
    self.setIv = function (nextIv) {
      globalThis.__cipherSetIv(id, __bytesArg(nextIv) === null ? [] : __bytesArg(nextIv));
      return self;
    };
    self.encrypt = function (data) {
      return globalThis.__cipherDo(id, 0, __symPlainBytes(data));
    };
    self.decrypt = function (data) {
      return globalThis.__cipherDo(id, 1, __symInputBytes(data));
    };
    self.decryptHex = function (data) {
      return globalThis.__cipherDo(id, 1, __hexToBytes(String(data)));
    };
    self.decryptBase64 = function (data) {
      return globalThis.__cipherDo(id, 1, __base64DecodeToBytes(String(data)));
    };
    self.encryptBase64 = function (data) {
      return __base64EncodeBytes(__bytesOf(self.encrypt(data)), 2);
    };
    self.encryptHex = function (data) {
      return __hexOf(__bytesOf(self.encrypt(data)));
    };
    self.encryptStr = function (data) {
      return __utf8Decode(__bytesOf(self.encrypt(data)));
    };
    self.decryptStr = function (data) {
      return __utf8Decode(__bytesOf(self.decrypt(data)));
    };
    self.decryptBase64Str = function (data) {
      return __utf8Decode(__bytesOf(self.decryptBase64(data)));
    };
    return self;
  }

  /* A2（#380）：java.sleep 的同步忙等上限（毫秒）。宿主侧主线程阻塞预算见 JsEngineProtocol
   * 的 JS_WAIT_MARGIN_MS / JS_MAX_BLOCK_MS；这里取 1s 留足余量，截断行为登记在
   * docs/known-deviations.md 的 #380 节。 */
  var JS_HOST_SLEEP_MAX_MS = 1000;

  var java = {};

  java.md5Encode = function (str) {
    return __hexOf(__md5Bytes(__utf8Encode(__strArg(str) === null ? '' : String(str))));
  };
  java.md5Encode16 = function (str) {
    return java.md5Encode(str).substring(8, 24);
  };
  java.base64Encode = function (str, flags) {
    if (str === null || str === undefined) {
      return null;
    }
    var f = (flags === undefined) ? 2 : flags;
    return __base64EncodeBytes(__utf8Encode(String(str)), f);
  };
  java.base64Decode = function (str, second) {
    if (str === null || str === undefined) {
      return '';
    }
    return __utf8Decode(__base64DecodeToBytes(String(str)));
  };
  java.base64DecodeToByteArray = function (str) {
    if (str === null || str === undefined) {
      return null;
    }
    if (String(str).replace(/\\s+/g, '') === '') {
      return null;
    }
    return __base64DecodeToBytes(String(str));
  };
  java.hexEncodeToString = function (utf8) {
    return __hexOf(__utf8Encode(__strArg(utf8) === null ? '' : String(utf8)));
  };
  java.hexDecodeToString = function (hex) {
    return __utf8Decode(__hexToBytes(hex));
  };
  java.hexDecodeToByteArray = function (hex) {
    return __hexToBytes(hex);
  };
  java.encodeURI = function (str, enc) {
    if (str === null || str === undefined) {
      return '';
    }
    if (enc !== undefined && enc !== null) {
      var name = String(enc).toUpperCase();
      if (name !== 'UTF-8' && name !== 'UTF8') {
        return '';
      }
    }
    return __urlEncode(String(str));
  };
  java.strToBytes = function (str, charset) {
    return __toSigned(__utf8Encode(__strArg(str) === null ? '' : String(str)));
  };
  java.bytesToStr = function (bytes, charset) {
    return __utf8Decode(__bytesOf(bytes));
  };
  java.timeFormat = function (time) {
    return __formatDate(time, 'yyyy/MM/dd HH:mm', null);
  };
  java.timeFormatUTC = function (time, format, sh) {
    return __formatDate(time, format, (typeof sh === 'number') ? sh : 0);
  };
  java.toURL = function (url, baseUrl) {
    return __jsUrl(url, baseUrl);
  };

  java.toNumChapter = function (s) {
    if (s === null || s === undefined) {
      return null;
    }
    return __call('toNumChapter', [String(s)]);
  };
  java.randomUUID = function () {
    return __call('randomUUID', []);
  };
  java.htmlFormat = function (str) {
    return __call('htmlFormat', [__strArg(str)]);
  };
  java.t2s = function (text) {
    return __call('t2s', [__strArg(text)]);
  };
  java.s2t = function (text) {
    return __call('s2t', [__strArg(text)]);
  };
  // 摘要在 JS 里算（ArkTS cryptoFramework 是 async-only，同步回调里没法 await）
  java.digestHex = function (data, algorithm) {
    return __hexOf(__digestBytes(__utf8Encode(__strArg(data) === null ? '' : String(data)), algorithm));
  };
  java.digestBase64Str = function (data, algorithm) {
    return __base64EncodeBytes(__bytesOf(__digestBytes(
      __utf8Encode(__strArg(data) === null ? '' : String(data)), algorithm)), 2);
  };
  java.HMacHex = function (data, algorithm, key) {
    return __hexOf(__hmacBytes(__utf8Encode(__strArg(key) === null ? '' : String(key)),
      __utf8Encode(__strArg(data) === null ? '' : String(data)), algorithm));
  };
  java.HMacBase64 = function (data, algorithm, key) {
    return __base64EncodeBytes(__bytesOf(__hmacBytes(__utf8Encode(__strArg(key) === null ? '' : String(key)),
      __utf8Encode(__strArg(data) === null ? '' : String(data)), algorithm)), 2);
  };

  java.getString = function (rule) {
    return __call('getString', [__strArg(rule)]);
  };
  java.getStringList = function (rule) {
    return __call('getStringList', [__strArg(rule)]);
  };
  java.getElement = function (rule) {
    return __call('getElement', [__strArg(rule)]);
  };
  java.getElements = function (rule) {
    return __call('getElements', [__strArg(rule)]);
  };
  java.setContent = function (content) {
    return __call('setContent', [__strArg(content)]);
  };
  java.put = function (key, value) {
    return __call('put', [__strArg(key), (value === undefined ? null : value)]);
  };
  java.get = function (key) {
    return __call('get', [__strArg(key)]);
  };
  java.evalJS = function (jsStr, result) {
    return __call('evalJS', [__strArg(jsStr), (result === undefined ? null : String(result))]);
  };
  java.getSource = function () {
    return __call('getSource', []);
  };
  java.getTag = function () {
    return __call('getTag', []);
  };

  java.createSymmetricCrypto = function (transformation, key, iv) {
    return __symmetricCrypto(transformation, key, iv);
  };
  java.createAsymmetricCrypto = function (transformation) {
    return __call('asym.create', [__strArg(transformation)]);
  };
  java.createSign = function (algorithm) {
    return __call('sign.create', [__strArg(algorithm)]);
  };

  /* 18 个 @Deprecated 包装，签名与 body 逐条照抄 JsEncodeUtils.kt（含上游的 bug：
   * aesEncodeToString 实际调的是 decryptStr）。 */
  java.aesDecodeToByteArray = function (str, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).decrypt(str);
  };
  java.aesDecodeToString = function (str, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).decryptStr(str);
  };
  java.aesDecodeArgsBase64Str = function (data, key, mode, padding, iv) {
    return __symmetricCrypto('AES/' + mode + '/' + padding,
      __base64DecodeToBytes(String(key)), __base64DecodeToBytes(String(iv))).decryptStr(data);
  };
  java.aesBase64DecodeToByteArray = function (str, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).decrypt(str);
  };
  java.aesBase64DecodeToString = function (str, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).decryptStr(str);
  };
  java.aesEncodeToByteArray = function (data, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).encrypt(data);
  };
  java.aesEncodeToString = function (data, key, transformation, iv) {
    // 上游 bug 照抄：名字是 encode，body 调的是 decryptStr（JsEncodeUtils.kt:232-248）
    return __symmetricCrypto(transformation, key, iv).decryptStr(data);
  };
  java.aesEncodeToBase64ByteArray = function (data, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).encryptBase64(data);
  };
  java.aesEncodeToBase64String = function (data, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).encryptBase64(data);
  };
  java.aesEncodeArgsBase64Str = function (data, key, mode, padding, iv) {
    // 注意：Args 版这里 key/iv 是原始字符串（不做 base64 解码），与 DecodeArgs 相反
    return __symmetricCrypto('AES/' + mode + '/' + padding, key, iv).encryptBase64(data);
  };
  java.desDecodeToString = function (data, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).decryptStr(data);
  };
  java.desBase64DecodeToString = function (data, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).decryptStr(data);
  };
  java.desEncodeToString = function (data, key, transformation, iv) {
    // 上游：String(encrypt(data))——密文按 UTF-8 解码，可能出替换字符
    return __utf8Decode(__bytesOf(__symmetricCrypto(transformation, key, iv).encrypt(data)));
  };
  java.desEncodeToBase64String = function (data, key, transformation, iv) {
    return __symmetricCrypto(transformation, key, iv).encryptBase64(data);
  };
  java.tripleDESDecodeStr = function (data, key, mode, padding, iv) {
    return __symmetricCrypto('DESede/' + mode + '/' + padding, key, iv).decryptStr(data);
  };
  java.tripleDESDecodeArgsBase64Str = function (data, key, mode, padding, iv) {
    return __symmetricCrypto('DESede/' + mode + '/' + padding,
      __base64DecodeToBytes(String(key)), __utf8Encode(String(iv))).decryptStr(data);
  };
  java.tripleDESEncodeBase64Str = function (data, key, mode, padding, iv) {
    return __symmetricCrypto('DESede/' + mode + '/' + padding, key, iv).encryptBase64(data);
  };
  java.tripleDESEncodeArgsBase64Str = function (data, key, mode, padding, iv) {
    return __symmetricCrypto('DESede/' + mode + '/' + padding,
      __base64DecodeToBytes(String(key)), __utf8Encode(String(iv))).encryptBase64(data);
  };

  /* A2-F3（Goal #183）：上游 log(msg)=Debug.log+AppLog.putDebug+返回 msg（JsExtensions.kt L1128-1138）。
   * 宿主桥未绑定时兜底 console——上游 log 不抛、必返回 msg。 */
  java.log = function (msg) {
    try {
      var r = __call('log', [msg]);
      if (r === undefined) {
        return msg;
      }
      return r;
    } catch (e) {
      try { console.log(String(msg)); } catch (e2) {}
      return msg;
    }
  };
  /* 上游 logType(any)：void（无返回）；null→log("null")，否则 log(javaClass.name)。
   * QuickJS 无 Java 类系统 → typeof 替身（C 类缺口，README §3 登记）。 */
  java.logType = function (any) {
    if (any === null || any === undefined) {
      java.log('null');
      return undefined;
    }
    java.log(typeof any);
    return undefined;
  };
  /* A2-F4（Goal #183）：上游网络面（JsExtensions.kt L107-135/L180-218/L504-586）。
   * ajax 失败返回错误文本（上游 stackTraceStr 位）；connect/get/post/head 返回 {url, body, status}。
   * 依赖 List 重载的上游形态：ajax(url 为数组时取首个) 在 JS 侧以 Array.isArray 收敛。 */
  java.ajax = function (url, callTimeout) {
    var urlStr = Array.isArray(url) ? String(url[0]) : String(url);
    return __call('ajax', [urlStr, callTimeout === undefined ? null : callTimeout]);
  };
  java.connect = function (urlStr, header, callTimeout) {
    return __call('connect', [String(urlStr),
      header === undefined ? null : (typeof header === 'string' ? header : JSON.stringify(header)),
      callTimeout === undefined ? null : callTimeout]);
  };
  java.get = function (urlStr, headers, timeout) {
    return __call('get', [String(urlStr), headers === undefined ? null : headers, timeout === undefined ? null : timeout]);
  };
  java.post = function (urlStr, body, headers, timeout) {
    return __call('post', [String(urlStr), body === undefined ? null : body,
      headers === undefined ? null : headers, timeout === undefined ? null : timeout]);
  };
  java.head = function (urlStr, headers, timeout) {
    return __call('head', [String(urlStr), headers === undefined ? null : headers, timeout === undefined ? null : timeout]);
  };
  /* A2（#380）：上游 RequestObject.Java.fetch = ajax（RequestObject.java:88-90/:105-107），
   * 两个重载逐字转发，不另写一套请求语义。 */
  java.fetch = function (urlStr, options) {
    if (options === undefined || options === null) {
      return java.ajax(urlStr);
    }
    return java.ajax(urlStr, options);
  };
  /* A2（#380）：上游 RequestObject.Java.sleep(long) = SystemClock.sleep（RequestObject.java:101-103）。
   * 本端在 Worker 线程内同步忙等（宿主侧同样只能忙等，走 __call 只会多一次跨线程往返、语义不变）；
   * 上限 clamp 到 JS_HOST_SLEEP_MAX_MS：sleep(10000) 会顶穿 3s 级 AppFreeze 预算，
   * 截断行为登记在 docs/known-deviations.md 的 #380 节。 */
  java.sleep = function (ms) {
    var n = Number(ms);
    if (isFinite(n) && n > 0) {
      if (n > JS_HOST_SLEEP_MAX_MS) {
        n = JS_HOST_SLEEP_MAX_MS;
      }
      var end = Date.now() + n;
      while (Date.now() < end) {
      }
    }
    return undefined;
  };
  /* 上游存在但本批未接线的网络族：显式路由到宿主 notWired（规则报错可读），不静默。 */
  java.ajaxAll = function (urlList, skipRateLimit) {
    return __call('ajaxAll', [urlList, skipRateLimit === undefined ? null : skipRateLimit]);
  };
  java.webView = function (html, url, js, cacheFirst) {
    return __call('webView', [html === undefined ? null : html, url === undefined ? null : url,
      js === undefined ? null : js, cacheFirst === undefined ? null : cacheFirst]);
  };
  java.getVerificationCode = function (imageUrl) {
    return __call('getVerificationCode', [String(imageUrl)]);
  };
  java.downloadFile = function (a, b) {
    return __call('downloadFile', [a === undefined ? null : a, b === undefined ? null : b]);
  };
  java.cacheFile = function (urlStr, saveTime) {
    return __call('cacheFile', [String(urlStr), saveTime === undefined ? 0 : saveTime]);
  };

  java.getCookie = function (tag, key) {
    if (key === undefined || key === null) {
      return __call('getCookie', [tag]);
    }
    return __call('getCookie', [tag, key]);
  };

  java.toast = function (msg) {
    return __call('toast', [String(msg)]);
  };
  java.longToast = function (msg) {
    return __call('longToast', [String(msg)]);
  };

  /* cache.*：上游 bindings["cache"] = CacheManager（JS 侧方法名与上游对象逐字一致）。 */
  var cache = {};
  cache.put = function (key, value, saveTime) {
    return __call('cache.put', [key, value, saveTime === undefined ? 0 : saveTime]);
  };
  cache.putMemory = function (key, value) {
    return __call('cache.putMemory', [key, value]);
  };
  cache.getFromMemory = function (key) {
    return __call('cache.getFromMemory', [key]);
  };
  cache.deleteMemory = function (key) {
    return __call('cache.deleteMemory', [key]);
  };
  cache.get = function (key, onlyDisk) {
    return __call('cache.get', [key, onlyDisk === undefined ? false : onlyDisk]);
  };
  cache.getInt = function (key) {
    return __call('cache.getInt', [key]);
  };
  cache.getLong = function (key) {
    return __call('cache.getLong', [key]);
  };
  cache.getDouble = function (key) {
    return __call('cache.getDouble', [key]);
  };
  cache.getFloat = function (key) {
    return __call('cache.getFloat', [key]);
  };
  cache.getByteArray = function (key) {
    return __call('cache.getByteArray', [key]);
  };
  cache.putFile = function (key, value, saveTime) {
    return __call('cache.putFile', [key, value, saveTime === undefined ? 0 : saveTime]);
  };
  cache.getFile = function (key) {
    return __call('cache.getFile', [key]);
  };
  cache.delete = function (key) {
    return __call('cache.delete', [key]);
  };

  /* source 上下文（#276）：bindings.sourceCtx = {name, sourceUrl, variable}。上游
     bindings["source"] = BaseSource 实体（BaseSource.kt:333-343）；本端宿主面经 JsHostBridge
     的 Worker 侧静态上下文承载（Worker 主线程每次 EVAL 前从 bindings 装载）。getVariable/getTag
     走真读；setVariable/getLoginInfoMap/getHeaderMap 等宿主桥显式 notWired（known-deviations）。 */
  var source = {};
  source.getTag = function () {
    return __call('source.getTag', []);
  };
  source.getVariable = function () {
    return __call('source.getVariable', []);
  };
  source.setVariable = function (variable) {
    return __call('source.setVariable', [variable === undefined || variable === null ? null : String(variable)]);
  };
  source.putVariable = function (variable) {
    return __call('source.setVariable', [variable === undefined || variable === null ? null : String(variable)]);
  };
  source.getLoginInfoMap = function () {
    return __call('source.getLoginInfoMap', []);
  };
  source.getLoginHeaderMap = function () {
    return __call('source.getLoginHeaderMap', []);
  };
  source.getHeaderMap = function (form, encode) {
    return __call('source.getHeaderMap', [form === undefined ? null : form, encode === undefined ? null : encode]);
  };
  source.exploreKind = function (sortUrl, title) {
    return __call('source.exploreKind', [sortUrl === undefined ? null : String(sortUrl), title === undefined ? null : String(title)]);
  };
  source.exploreKindScreen = function (sortUrl, title) {
    return __call('source.exploreKindScreen', [sortUrl === undefined ? null : String(sortUrl), title === undefined ? null : String(title)]);
  };

  /* cookie.*（#276）：上游 bindings["cookie"] = CookieStore（CookieStore.kt:25/54/72/79）。
     getCookie/getKey/getCookieMap 走既有宿主同步面（内存图）；setCookie/removeCookie
     需要异步 DB 写（Worker 同步回调不可达）→ 宿主显式 notWired，不静默丢弃。 */
  var cookie = {};
  cookie.getCookie = function (url) {
    return __call('getCookie', [String(url)]);
  };
  cookie.getKey = function (url, key) {
    return __call('getCookie', [String(url), String(key)]);
  };
  cookie.getCookieMap = function (url) {
    return __call('cookie.getCookieMap', [String(url)]);
  };
  cookie.setCookie = function (url, value) {
    return __call('cookie.setCookie', [String(url), value === undefined || value === null ? null : String(value)]);
  };
  cookie.removeCookie = function (url) {
    return __call('cookie.removeCookie', [String(url)]);
  };

  globalThis.cache = cache;
  globalThis.java = java;
  globalThis.source = source;
  globalThis.cookie = cookie;
  globalThis.__javaBridgeStats = function () {
    return (typeof __hostStats === 'function') ? __hostStats() : null;
  };
})();
`;
