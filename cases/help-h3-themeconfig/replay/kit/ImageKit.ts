// case 替身：@kit.ImageKit 的最小面（createImageSource(path).createPixelMapSync(options)）
import * as nodefs from 'node:fs';

interface StubPixelMap { desc: string }

export const image = {
  createImageSource(path: string): { createPixelMapSync: (options: { desiredSize?: { width: number; height: number } }) => StubPixelMap | null } {
    return {
      createPixelMapSync(options: { desiredSize?: { width: number; height: number } }): StubPixelMap | null {
        try {
          const text = nodefs.readFileSync(path, 'utf8').trim();
          if (!text.startsWith('img:')) { return null; }
          const w: number = options.desiredSize ? options.desiredSize.width : 0;
          const h: number = options.desiredSize ? options.desiredSize.height : 0;
          return { desc: 'decoded:' + text + ':' + w + 'x' + h };
        } catch (err) {
          return null;
        }
      }
    };
  }
};