// 上游用 ClassLoader.getResourceAsStream("tc/xxx.txt") 读词典资源；ArkTS 没有 classpath 资源，
// 这里用「资源名 → 文本」的注册表等价替代，文本由 tools/export-dict.mjs 程序化导出
// （ts/lib/quick/transfer/tc/*Dict.ts，分块存储，join("\n") 逐字节等于 jar 里的资源）。
//
// 完整性：每个资源带 UTF-16 长度与 FNV-1a 校验值，verify() 在重放/golden 前调用，避免
// 「资源缺失 → DictionaryFactory 吞异常 → 全部转换变恒等」这种静默失败。
import { S2T_CHUNKS, S2T_LENGTH, S2T_FNV } from "../tc/S2TDict";
import { T2S_CHUNKS, T2S_LENGTH, T2S_FNV } from "../tc/T2SDict";
import { T2TW_CHUNKS, T2TW_LENGTH, T2TW_FNV } from "../tc/T2TWDict";
import { T2HK_CHUNKS, T2HK_LENGTH, T2HK_FNV } from "../tc/T2HKDict";

export class DictResource {
  readonly name: string;
  readonly chunks: string[];
  readonly length: number;
  readonly fnv: number;

  constructor(name: string, chunks: string[], length: number, fnv: number) {
    this.name = name;
    this.chunks = chunks;
    this.length = length;
    this.fnv = fnv;
  }
}

function fnv1a(text: string): number {
  let hash: number = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    hash = hash ^ text.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash;
}

export class DictionaryResources {
  private static readonly REGISTRY: DictResource[] = [
    new DictResource("tc/s2t.txt", S2T_CHUNKS, S2T_LENGTH, S2T_FNV),
    new DictResource("tc/t2s.txt", T2S_CHUNKS, T2S_LENGTH, T2S_FNV),
    new DictResource("tc/t2tw.txt", T2TW_CHUNKS, T2TW_LENGTH, T2TW_FNV),
    new DictResource("tc/t2hk.txt", T2HK_CHUNKS, T2HK_LENGTH, T2HK_FNV),
  ];
  private static readonly cache: Map<string, string> = new Map<string, string>();

  /** 等价于 getResourceAsStream(name) 的文本结果；不存在返回 null（上游会 NPE，这里显式返回 null）。 */
  static text(name: string): string | null {
    const cached: string | undefined = DictionaryResources.cache.get(name);
    if (cached !== undefined) {
      return cached;
    }
    for (const resource of DictionaryResources.REGISTRY) {
      if (resource.name === name) {
        const text: string = resource.chunks.join("\n");
        DictionaryResources.cache.set(name, text);
        return text;
      }
    }
    return null;
  }

  /** 校验每个资源「逐块拼回的文本」长度与 FNV 与导出时一致；返回不一致项（空数组 = 通过）。 */
  static verify(): string[] {
    const failures: string[] = [];
    for (const resource of DictionaryResources.REGISTRY) {
      const text: string = resource.chunks.join("\n");
      if (text.length !== resource.length) {
        failures.push(resource.name + ": length " + text.length + " != " + resource.length);
      }
      const hash: number = fnv1a(text);
      if (hash !== resource.fnv) {
        failures.push(resource.name + ": fnv " + hash + " != " + resource.fnv);
      }
    }
    return failures;
  }
}
