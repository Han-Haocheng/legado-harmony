// [case-glue] 边界替身：ImageUtils.skipDecode / decodeBytes（由场景夹具控制）。
export const __imgState: {
  skipDecode: boolean;
  decode: (src: string, bytes: Uint8Array, isCover: boolean, bookSource: any, book: any) => Uint8Array | null;
} = {
  skipDecode: false,
  decode: (_src: string, bytes: Uint8Array): Uint8Array | null => bytes,
};

export class ImageUtils {
  static skipDecode(_bookSource: any, _isCover: boolean): boolean {
    return __imgState.skipDecode;
  }

  static decodeBytes(src: string, bytes: Uint8Array, isCover: boolean, bookSource: any, book: any): Uint8Array | null {
    return __imgState.decode(src, bytes, isCover, bookSource, book);
  }
}
