// [case-glue] 边界替身：@kit.ImageKit image（位图探测规则：文件字节以文本 `BMP:<w>x<h>` 前缀即视为位图）。
import * as nodefs from 'node:fs';

export const image = {
  createImageSource(file: string): any {
    return {
      getImageInfoSync(): { size: { width: number; height: number } } {
        const text: string = nodefs.readFileSync(file, 'utf8');
        const m: RegExpExecArray | null = /^BMP:(\d+)x(\d+)/.exec(text);
        if (m === null) {
          throw new Error('not a bitmap');
        }
        return { size: { width: parseInt(m[1], 10), height: parseInt(m[2], 10) } };
      },
      release(): Promise<void> { return Promise.resolve(); },
    };
  },
};
