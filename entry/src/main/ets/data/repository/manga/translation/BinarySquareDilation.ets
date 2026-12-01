/**
 * BinarySquareDilation —— 上游 BinarySquareDilation.kt（50 行）逐项复刻（来自 ciddwd/overlay-translator 64a7aa2，Apache-2.0）。
 * 线性时间方形结构元膨胀：先横向再纵向两趟滑动窗口，结果等价于朴素半径扫描。
 * 形态差异：internal object -> 全静态类；BooleanArray -> boolean[]；copyOf() -> slice()。
 */

export class BinarySquareDilation {
  static dilate(input: boolean[], width: number, height: number, radius: number): boolean[] {
    if (!(width > 0 && height > 0)) {
      throw new Error('Invalid dilation dimensions');
    }
    if (!(input.length === width * height)) {
      throw new Error('Input size does not match dimensions');
    }
    if (!(radius >= 0)) {
      throw new Error('Dilation radius must be >= 0');
    }
    if (radius === 0) {
      return input.slice();
    }
    const horizontal: boolean[] = new Array<boolean>(input.length).fill(false);
    for (let y = 0; y < height; y++) {
      const rowOffset = y * width;
      let active = 0;
      const firstLimit = Math.min(radius, width - 1);
      for (let x = 0; x <= firstLimit; x++) {
        if (input[rowOffset + x]) {
          active++;
        }
      }
      for (let x = 0; x < width; x++) {
        horizontal[rowOffset + x] = active > 0;
        const leavingX = x - radius;
        if (leavingX >= 0 && input[rowOffset + leavingX]) {
          active--;
        }
        const enteringX = x + radius + 1;
        if (enteringX < width && input[rowOffset + enteringX]) {
          active++;
        }
      }
    }
    const output: boolean[] = new Array<boolean>(input.length).fill(false);
    for (let x = 0; x < width; x++) {
      let active = 0;
      const firstLimit = Math.min(radius, height - 1);
      for (let y = 0; y <= firstLimit; y++) {
        if (horizontal[y * width + x]) {
          active++;
        }
      }
      for (let y = 0; y < height; y++) {
        output[y * width + x] = active > 0;
        const leavingY = y - radius;
        if (leavingY >= 0 && horizontal[leavingY * width + x]) {
          active--;
        }
        const enteringY = y + radius + 1;
        if (enteringY < height && horizontal[enteringY * width + x]) {
          active++;
        }
      }
    }
    return output;
  }
}
