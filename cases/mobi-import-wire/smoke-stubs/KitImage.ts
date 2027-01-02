// case 替身：@kit.ImageKit image → 封面编码路径未重放（直接抛错，由产品 encodeCoverJpeg 的 catch 归一到 null）。
// 可证：MobiFile 封面编码入口被调用且失败不抛；失效：ImageSource/PixelMap/ImagePacker 真实编解码。
export const image = {
  createImageSource(_buffer: ArrayBuffer): never {
    throw new Error('imagekit stub: createImageSource not replayed');
  },
  createImagePacker(): never {
    throw new Error('imagekit stub: createImagePacker not replayed');
  },
};
