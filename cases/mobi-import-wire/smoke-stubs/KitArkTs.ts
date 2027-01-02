// case 替身：@kit.ArkTS util.TextDecoder → Node 全局 TextDecoder（ICU 全量）。
// 可证：UTF-8 / windows-1252 解码在 Node ICU 下与 JVM Charset 同值（本 case 固定语料）。
// 失效：OHOS util.TextDecoder 运行时行为不在 Node 重放面上（设备另测）。
export const util = {
  TextDecoder: {
    create(encoding: string, options?: { ignoreBOM?: boolean }): { decodeToString(bytes: Uint8Array): string } {
      const decoder: TextDecoder = new TextDecoder(encoding, { ignoreBOM: options?.ignoreBOM === true });
      return {
        decodeToString(bytes: Uint8Array): string {
          return decoder.decode(bytes);
        },
      };
    },
  },
};
