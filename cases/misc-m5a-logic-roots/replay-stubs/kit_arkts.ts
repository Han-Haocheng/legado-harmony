// 边界替身：@kit.ArkTS 的 util（Charsets.ets 只在 forName 用到，重放不触发）。
export const util = {
  TextDecoder: {
    create(name: string, options: any): any {
      return {
        decodeToString(bytes: Uint8Array): string {
          return new TextDecoder('utf-8').decode(bytes);
        },
      };
    },
  },
  TextEncoder: class {
    encodeInto(text: string): Uint8Array {
      return new TextEncoder().encode(text);
    }
  },
};
