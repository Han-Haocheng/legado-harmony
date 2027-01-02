// 重放边界替身：@kit.ArkTS 的 util.TextEncoder / util.TextDecoder（Node 侧用 Buffer 承载 UTF-8）
export class TextEncoder {
  encodeInto(text: string): Uint8Array { return new Uint8Array(Buffer.from(text, 'utf8')); }
  encode(text: string): Uint8Array { return new Uint8Array(Buffer.from(text, 'utf8')); }
}
export class TextDecoder {
  private readonly encoding: string;
  constructor(encoding: string = 'utf-8') { this.encoding = encoding; }
  decodeToString(bytes: Uint8Array): string { return Buffer.from(bytes).toString('utf8'); }
  static create(name: string, _options?: Object): TextDecoder { return new TextDecoder(name); }
}
export const util = { TextEncoder, TextDecoder };
