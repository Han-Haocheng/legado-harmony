// UMD 解析链用的 zlib 平台实现：把 help/http/Zlib.ets 的 RFC1950 解压接到 UmdStore 的 Inflater 接口。
//
// 上游 UmdUtils.decompress 用 java.util.zip.Inflater（nowrap=false，即吃 zlib 头），
// 这里对应到 inflateZlib；UmdStore 只声明接口、不依赖宿主，所以注入点放在本文件。
//
// 补的一环是 Adler-32 校验。实测（Oracle.java）：把正文流第 10 个字节翻转后，
//   JDK Inflater    → DataFormatException: incorrect data check
//   只用 inflateZlib → 静默返回 3200 字节坏数据（firstDiff@7）
// 所以 inflateZlib 之上必须再校验 zlib 容器尾部的 4 字节 Adler-32（大端），
// 不匹配就抛 ZipFormatException（本端既有的失败形态），让坏流 fail-closed。
//
// 取值前提：UMD 正文块的「块长度」字段就是压缩块长度（上游 writeChaptersChunks 写的是
// chunk.length + 9），所以传进来的字节数组恰好是「2 字节头 + DEFLATE + 4 字节 Adler-32」，
// trailer 严格等于末 4 字节。真实样本缺失的情况下这是唯一可依赖的不变量，已记进 case README。

import { inflateZlib, ZipFormatException } from '../../help/http/Zlib';
import { Inflater } from './UmdStore';

const ADLER_MOD: number = 65521;

/** Adler-32（RFC 1950 §9）：与 JDK Inflater 尾部校验同一算法 */
export function adler32(data: number[]): number {
  let a: number = 1;
  let b: number = 0;
  for (let i = 0; i < data.length; i++) {
    a = (a + (data[i] & 0xff)) % ADLER_MOD;
    b = (b + a) % ADLER_MOD;
  }
  return ((b << 16) | a) >>> 0;
}

export class UmdZlibInflater implements Inflater {
  inflate(compress: number[]): number[] {
    const input: Uint8Array = new Uint8Array(compress.length);
    for (let i = 0; i < compress.length; i++) {
      input[i] = compress[i] & 0xff;
    }
    const inflated: Uint8Array = inflateZlib(input);
    const result: number[] = [];
    for (let i = 0; i < inflated.length; i++) {
      result.push(inflated[i]);
    }
    UmdZlibInflater.verifyAdler(compress, result);
    return result;
  }

  /** zlib trailer = 末 4 字节大端 Adler-32；不匹配抛 ZipFormatException（fail-closed） */
  private static verifyAdler(compress: number[], inflated: number[]): void {
    if (compress.length < 6) {
      throw new ZipFormatException('zlib stream too short for adler32');
    }
    const base: number = compress.length - 4;
    const expected: number = ((compress[base] << 24) | (compress[base + 1] << 16)
      | (compress[base + 2] << 8) | compress[base + 3]) >>> 0;
    const actual: number = adler32(inflated);
    if (expected !== actual) {
      throw new ZipFormatException('zlib adler32 mismatch');
    }
  }
}
