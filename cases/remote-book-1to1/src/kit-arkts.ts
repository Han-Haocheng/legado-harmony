// cases/remote-book-1to1/src/kit-arkts.ts —— @kit.ArkTS 边界替身（Authorization Base64 / Charsets UTF-8 解码）。
export const util = {
  Base64Helper: class {
    encodeToStringSync(bytes: Uint8Array): string {
      return Buffer.from(bytes).toString('base64');
    }
  },
  TextDecoder: {
    create(_name: string, _options: unknown): { decodeToString(bytes: Uint8Array): string } {
      return {
        decodeToString(bytes: Uint8Array): string {
          return new TextDecoder('utf-8').decode(bytes);
        },
      };
    }
  },
};
