// Node 重放边界替身：@kit.ArkTS 的 util.TextDecoder（ArkTS 侧为系统模块；utils/Charsets.ets 只用到这个面）。
class TextDecoderStub {
  constructor(name, options) {
    this.dec = new globalThis.TextDecoder(name, options);
  }
  decodeToString(bytes) {
    return this.dec.decode(bytes);
  }
}
export const util = {
  TextDecoder: {
    create(name, options) {
      return new TextDecoderStub(name, options);
    },
  },
};
