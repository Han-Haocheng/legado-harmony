// case 替身：@kit.ArkGraphics2D effectKit 的最小面（createEffect(...).blur(r).getEffectPixelMap()）
interface StubPixelMap { desc: string }

export const effectKit = {
  createEffect(pixelMap: StubPixelMap): Object {
    let radius: number = 0;
    const filter = {
      blur(r: number): Object { radius = r; return filter; },
      getEffectPixelMap(): Promise<StubPixelMap> {
        return Promise.resolve({ desc: 'blur:' + pixelMap.desc + ':' + radius });
      }
    };
    return filter;
  }
};