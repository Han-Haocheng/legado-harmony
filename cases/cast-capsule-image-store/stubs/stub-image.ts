// 平台替身：@kit.ImageKit 的 image。只实现 createImageSource -> getImageInfoSync/createPixelMap/release。
// 「量边」用 imageState.dims 配置，「解码次数」用 imageState.decodeCalls 暴露；采样算术不在这里（在产品 capsuleSampleSide）。
export const imageState = {
  dims: new Map<string, { width: number; height: number }>(),
  decodeCalls: 0,
  reset(): void {
    imageState.dims.clear();
    imageState.decodeCalls = 0;
  },
};

export const image = {
  PixelMapFormat: { RGBA_8888: 3 },
  createImageSource(path: string) {
    return {
      getImageInfoSync(): { size: { width: number; height: number } } {
        const dims = imageState.dims.get(path);
        if (dims === undefined) {
          throw new Error('createImageSource: 桩里没有该路径的尺寸: ' + path);
        }
        return { size: { width: dims.width, height: dims.height } };
      },
      async createPixelMap(options: { desiredSize: { width: number; height: number } }): Promise<object> {
        imageState.decodeCalls += 1;
        const width = options.desiredSize.width;
        const height = options.desiredSize.height;
        return {
          getImageInfoSync(): { size: { width: number; height: number } } {
            return { size: { width, height } };
          },
        };
      },
      release(): void {},
    };
  },
};
