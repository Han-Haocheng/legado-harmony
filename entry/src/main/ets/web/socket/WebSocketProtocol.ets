/**
 * RFC 6455 WebSocket 协议帧/握手（B 档平台替身：Ktor WebSockets 插件 → 本文件纯逻辑实现）。
 *
 * 上游 web/KtorServer.kt 的 `install(WebSockets)` + 三个 webSocket 路由由 Ktor 完成握手与帧编解码；
 * 本端 HttpServer 基于 TCPSocketServer 自实现 HTTP/1.1，不含 WebSocket 升级层，故在本文件补齐：
 *  - websocketAcceptKey(clientKey)：Sec-WebSocket-Accept = base64(SHA-1(key + GUID))（RFC 6455 §4.2.2）
 *  - buildUpgradeResponse(acceptKey)：101 Switching Protocols 响应报文（RFC 6455 §4.2.2）
 *  - encodeWebSocketFrame / decodeWebSocketFrames：帧编解码（RFC 6455 §5.2，含 7/16/64 位长度、掩码、分片标志）
 *  - encodeClosePayload：关闭帧负载（2 字节大端状态码 + UTF-8 原因）
 *
 * 平台边界与可证范围：
 *  - SHA-1 用纯 TS 实现（FIPS 180-4），base64 复用 utils/EncoderUtils.ets（唯一实现，不另写）；
 *  - golden：上游 Kotlin harness 用 java.security.MessageDigest/Base64 独立实现同一 RFC 参考，
 *    对拍 accept key 与帧字节（case s12）；另有 RFC 6455 §1.3/§5.7 官方样例向量。
 *  - 失效范围：TLS(wss)、permessage-deflate 扩展、UTF-8 非法序列的 1007 关闭校验、客户端帧发送。
 */
import { utf8Encode } from '../../utils/Charsets';
import { EncoderUtils } from '../../utils/EncoderUtils';

export class WebSocketOpcode {
  static readonly CONTINUATION: number = 0x0;
  static readonly TEXT: number = 0x1;
  static readonly BINARY: number = 0x2;
  static readonly CLOSE: number = 0x8;
  static readonly PING: number = 0x9;
  static readonly PONG: number = 0xa;
}

/** RFC 6455 §1.3 的固定 GUID */
const WS_GUID: string = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

/** 解析出的一帧（RFC 6455 §5.2） */
export class WebSocketFrameData {
  fin: boolean = true;
  opcode: number = 0;
  masked: boolean = false;
  payload: Uint8Array = new Uint8Array(0);
}

export class WebSocketDecodeResult {
  frames: WebSocketFrameData[] = [];
  consumed: number = 0;
  error: boolean = false;
}

function rotl32(value: number, bits: number): number {
  return ((value << bits) | (value >>> (32 - bits))) >>> 0;
}

/** SHA-1（FIPS 180-4）：输入字节，输出 20 字节摘要 */
export function sha1(data: Uint8Array): Uint8Array {
  const bitLength: number = data.length * 8;
  const paddedLength: number = (((data.length + 8) >> 6) + 1) << 6;
  const padded: Uint8Array = new Uint8Array(paddedLength);
  padded.set(data, 0);
  padded[data.length] = 0x80;
  const highBits: number = Math.floor(bitLength / 0x100000000);
  const lowBits: number = bitLength >>> 0;
  padded[paddedLength - 8] = (highBits >>> 24) & 0xff;
  padded[paddedLength - 7] = (highBits >>> 16) & 0xff;
  padded[paddedLength - 6] = (highBits >>> 8) & 0xff;
  padded[paddedLength - 5] = highBits & 0xff;
  padded[paddedLength - 4] = (lowBits >>> 24) & 0xff;
  padded[paddedLength - 3] = (lowBits >>> 16) & 0xff;
  padded[paddedLength - 2] = (lowBits >>> 8) & 0xff;
  padded[paddedLength - 1] = lowBits & 0xff;
  let h0: number = 0x67452301;
  let h1: number = 0xefcdab89;
  let h2: number = 0x98badcfe;
  let h3: number = 0x10325476;
  let h4: number = 0xc3d2e1f0;
  const words: Uint32Array = new Uint32Array(80);
  for (let offset: number = 0; offset < paddedLength; offset += 64) {
    for (let i: number = 0; i < 16; i++) {
      const j: number = offset + i * 4;
      words[i] = (((padded[j] << 24) | (padded[j + 1] << 16) | (padded[j + 2] << 8) | padded[j + 3]) >>> 0);
    }
    for (let i: number = 16; i < 80; i++) {
      words[i] = rotl32(words[i - 3] ^ words[i - 8] ^ words[i - 14] ^ words[i - 16], 1);
    }
    let a: number = h0;
    let b: number = h1;
    let c: number = h2;
    let d: number = h3;
    let e: number = h4;
    for (let i: number = 0; i < 80; i++) {
      let f: number;
      let k: number;
      if (i < 20) {
        f = (b & c) | ((~b) & d);
        k = 0x5a827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ed9eba1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8f1bbcdc;
      } else {
        f = b ^ c ^ d;
        k = 0xca62c1d6;
      }
      const temp: number = (rotl32(a, 5) + (f >>> 0) + e + k + words[i]) >>> 0;
      e = d;
      d = c;
      c = rotl32(b, 30);
      b = a;
      a = temp;
    }
    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
  }
  const out: Uint8Array = new Uint8Array(20);
  const hash: number[] = [h0, h1, h2, h3, h4];
  for (let i: number = 0; i < 5; i++) {
    out[i * 4] = (hash[i] >>> 24) & 0xff;
    out[i * 4 + 1] = (hash[i] >>> 16) & 0xff;
    out[i * 4 + 2] = (hash[i] >>> 8) & 0xff;
    out[i * 4 + 3] = hash[i] & 0xff;
  }
  return out;
}

/** Sec-WebSocket-Accept = base64(SHA-1(clientKey + GUID)) */
export function websocketAcceptKey(clientKey: string): string {
  return EncoderUtils.base64Encode(sha1(utf8Encode(clientKey + WS_GUID)));
}

/** 101 升级响应报文（RFC 6455 §4.2.2） */
export function buildUpgradeResponse(acceptKey: string): string {
  return 'HTTP/1.1 101 Switching Protocols\r\n'
    + 'Upgrade: websocket\r\n'
    + 'Connection: Upgrade\r\n'
    + 'Sec-WebSocket-Accept: ' + acceptKey + '\r\n\r\n';
}

/** 编码一帧（FIN=1）；masked=true 时用 maskKey（缺省 4 字节 0）逐字节异或 */
export function encodeWebSocketFrame(opcode: number, payload: Uint8Array, masked: boolean,
  maskKey: Uint8Array | null = null): Uint8Array {
  const length: number = payload.length;
  const header: number[] = [];
  header.push(0x80 | (opcode & 0x0f));
  const maskBit: number = masked ? 0x80 : 0;
  if (length <= 125) {
    header.push(maskBit | length);
  } else if (length <= 0xffff) {
    header.push(maskBit | 126);
    header.push((length >>> 8) & 0xff);
    header.push(length & 0xff);
  } else {
    header.push(maskBit | 127);
    const high: number = Math.floor(length / 0x100000000);
    const low: number = length >>> 0;
    header.push((high >>> 24) & 0xff);
    header.push((high >>> 16) & 0xff);
    header.push((high >>> 8) & 0xff);
    header.push(high & 0xff);
    header.push((low >>> 24) & 0xff);
    header.push((low >>> 16) & 0xff);
    header.push((low >>> 8) & 0xff);
    header.push(low & 0xff);
  }
  let mask: Uint8Array = new Uint8Array(4);
  if (masked) {
    if (maskKey !== null && maskKey.length === 4) {
      mask = maskKey;
    }
    for (let i: number = 0; i < 4; i++) {
      header.push(mask[i]);
    }
  }
  const out: Uint8Array = new Uint8Array(header.length + length);
  for (let i: number = 0; i < header.length; i++) {
    out[i] = header[i];
  }
  for (let i: number = 0; i < length; i++) {
    out[header.length + i] = masked ? ((payload[i] ^ mask[i % 4]) & 0xff) : payload[i];
  }
  return out;
}

/** 关闭帧负载：2 字节大端状态码 + UTF-8 原因（原因为空时只发 2 字节） */
export function encodeClosePayload(code: number, reason: string): Uint8Array {
  const reasonBytes: Uint8Array = utf8Encode(reason);
  const out: Uint8Array = new Uint8Array(2 + reasonBytes.length);
  out[0] = (code >>> 8) & 0xff;
  out[1] = code & 0xff;
  out.set(reasonBytes, 2);
  return out;
}

/**
 * 解码缓冲里的完整帧：数据不足时停在完整帧边界并返回已消费字节数（consumed）。
 * expectMasked=true 时客户端帧必须带掩码（RFC 6455 §5.1），否则 error=true。
 */
export function decodeWebSocketFrames(buffer: Uint8Array, expectMasked: boolean = true): WebSocketDecodeResult {
  const result: WebSocketDecodeResult = new WebSocketDecodeResult();
  let offset: number = 0;
  while (true) {
    if (buffer.length - offset < 2) {
      break;
    }
    const b0: number = buffer[offset];
    const b1: number = buffer[offset + 1];
    const fin: boolean = (b0 & 0x80) !== 0;
    const opcode: number = b0 & 0x0f;
    const masked: boolean = (b1 & 0x80) !== 0;
    let length: number = b1 & 0x7f;
    let pos: number = offset + 2;
    if (length === 126) {
      if (buffer.length - pos < 2) {
        break;
      }
      length = (buffer[pos] << 8) | buffer[pos + 1];
      pos += 2;
    } else if (length === 127) {
      if (buffer.length - pos < 8) {
        break;
      }
      let high: number = 0;
      for (let i: number = 0; i < 4; i++) {
        high = high * 256 + buffer[pos + i];
      }
      const low: number = ((buffer[pos + 4] << 24) | (buffer[pos + 5] << 16) | (buffer[pos + 6] << 8)
        | buffer[pos + 7]) >>> 0;
      if (high > 0x1fffff) {
        result.error = true;
        return result;
      }
      length = high * 0x100000000 + low;
      pos += 8;
    }
    if (expectMasked && !masked) {
      result.error = true;
      return result;
    }
    let mask: Uint8Array = new Uint8Array(4);
    if (masked) {
      if (buffer.length - pos < 4) {
        break;
      }
      mask = buffer.slice(pos, pos + 4);
      pos += 4;
    }
    if (buffer.length - pos < length) {
      break;
    }
    const payload: Uint8Array = new Uint8Array(length);
    for (let i: number = 0; i < length; i++) {
      payload[i] = masked ? ((buffer[pos + i] ^ mask[i % 4]) & 0xff) : buffer[pos + i];
    }
    pos += length;
    const frame: WebSocketFrameData = new WebSocketFrameData();
    frame.fin = fin;
    frame.opcode = opcode;
    frame.masked = masked;
    frame.payload = payload;
    result.frames.push(frame);
    offset = pos;
  }
  result.consumed = offset;
  return result;
}
