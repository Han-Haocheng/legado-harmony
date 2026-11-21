/**
 * 漫画图片色彩矩阵 —— 上游 ui/book/manga/MangaReaderScreen.kt:2448 mangaColorMatrix 的逐行移植。
 *
 * 上游语义：
 *  - 灰度 = 饱和度 0（enableGray 且非墨水屏）；
 *  - 红/绿/蓝/透明度 = (255 - 值)/255 作为对应行的缩放；
 *  - 亮度 filterLight 不参与矩阵（上游矩阵只乘 RGB/Alpha 四行）——照抄，不额外补；
 *  - 没有任何滤镜时返回 null（不设置 ColorFilter）。
 *
 * 本端返回 4x5 行主序的 20 元数组，交给 drawing.ColorFilter.createMatrixColorFilter；
 * 无滤镜时返回恒等矩阵而不是 null（ArkUI 属性链里条件挂载 ColorFilter 需要分支，恒等矩阵更简单且等价）。
 */
import { MangaReaderSettings } from './MangaReaderContract';

/** Android ColorMatrix.setToSaturation(0) 的系数（与 Android 一致，不用 BT.709） */
const LUM_R: number = 0.213;
const LUM_G: number = 0.715;
const LUM_B: number = 0.072;

export function hasColorMatrix(settings: MangaReaderSettings): boolean {
  const grayscale: boolean = settings.enableGray && !settings.enableEInk;
  return grayscale || settings.filterRed !== 0 || settings.filterGreen !== 0 ||
    settings.filterBlue !== 0 || settings.filterAlpha !== 0;
}

/** 4x5 行主序矩阵；无滤镜返回恒等矩阵 */
export function mangaColorMatrix(settings: MangaReaderSettings): number[] {
  const grayscale: boolean = settings.enableGray && !settings.enableEInk;
  const matrix: number[] = [
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0
  ];
  if (grayscale) {
    const rows: number[][] = [
      [LUM_R, LUM_G, LUM_B, 0, 0],
      [LUM_R, LUM_G, LUM_B, 0, 0],
      [LUM_R, LUM_G, LUM_B, 0, 0],
      [0, 0, 0, 1, 0]
    ];
    for (let row = 0; row < 4; row++) {
      for (let column = 0; column < 5; column++) {
        matrix[row * 5 + column] = rows[row][column];
      }
    }
  }
  const scales: number[] = [
    (255 - settings.filterRed) / 255,
    (255 - settings.filterGreen) / 255,
    (255 - settings.filterBlue) / 255,
    (255 - settings.filterAlpha) / 255
  ];
  for (let row = 0; row < 4; row++) {
    for (let column = 0; column < 5; column++) {
      matrix[row * 5 + column] = matrix[row * 5 + column] * scales[row];
    }
  }
  return matrix;
}
