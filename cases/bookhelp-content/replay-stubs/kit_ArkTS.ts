// [case-glue] 边界替身：@kit.ArkTS util（TextDecoder -> node TextDecoder）。
export class TextDecoder {
  private readonly inner: any;

  private constructor(name: string) {
    const G: any = globalThis as any;
    this.inner = new G.TextDecoder(name, { ignoreBOM: true, fatal: false });
  }

  static create(name: string, _options?: any): TextDecoder {
    return new TextDecoder(name);
  }

  decodeToString(bytes: Uint8Array): string {
    return this.inner.decode(bytes);
  }
}

export const util = { TextDecoder: TextDecoder };
