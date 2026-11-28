// UMD 解析链用的 zlib 平台实现：把 help/http/Zlib.ets 的 RFC1950 解压接到 UmdStore 的 Inflater 接口。
//
// 上游 UmdUtils.decompress 用 java.util.zip.Inflater（nowrap=false，即吃 zlib 头），
// 这里对应到 inflateZlib；UmdStore 只声明接口、不依赖宿主，所以注入点放在本文件。

import { inflateZlib } from '../../help/http/Zlib';
import { Inflater } from './UmdStore';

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
    return result;
  }
}
