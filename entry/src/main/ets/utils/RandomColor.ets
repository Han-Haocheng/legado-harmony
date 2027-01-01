/**
 * 上游 utils/RandomColor.kt（60 行）1:1 落地：随机颜色生成（alpha/lower/upper 三通道）。
 *
 *   class RandomColor(alpha: Int, lower: Int, upper: Int)
 *       constructor() : this(255, 80, 200)
 *   require(upper > lower) { "must be lower < upper" }（对原始入参判定，先于 clamp）
 *   build() = Color.argb(alpha, lower + nextInt(upper - lower + 1), ... 同样三次 ...)
 *   setAlpha: >255→255, <0→0；setLower: <0→0（不封顶）；setUpper: >255→255（不封底）
 *
 * 平台边界（档 4 替身）：
 *  - android.graphics.Color.argb(a,r,g,b) → (a<<24)|(r<<16)|(g<<8)|b 的 32 位有符号整数（Kotlin Int 口径）；
 *  - java.util.Random().nextInt(bound) → Math.floor(Math.random()*bound)，bound<=0 抛 IllegalArgumentException；
 *    随机源不可注入（上游每次 build 都 new Random()），故 golden 只断言确定性面：alpha 字节、通道范围、
 *    非法入参抛错；具体 RGB 字节不在对拍矩阵内（由随机源决定）。
 * ArkTS 无次构造器重载：构造函数默认参数 (255, 80, 200) 等价于上游无参构造器。
 */

export class RandomColor {
  private alpha: number = 0;
  private lower: number = 0;
  private upper: number = 0;

  constructor(alpha: number = 255, lower: number = 80, upper: number = 200) {
    if (!(upper > lower)) {
      throw new Error('IllegalArgumentException: must be lower < upper');
    }
    this.setAlpha(alpha);
    this.setLower(lower);
    this.setUpper(upper);
  }

  /** 随机数是前闭后开。 */
  build(): number {
    const red: number = this.getLower() + nextInt(this.getUpper() - this.getLower() + 1);
    const green: number = this.getLower() + nextInt(this.getUpper() - this.getLower() + 1);
    const blue: number = this.getLower() + nextInt(this.getUpper() - this.getLower() + 1);
    return ((this.getAlpha() << 24) | (red << 16) | (green << 8) | blue) | 0;
  }

  private getAlpha(): number {
    return this.alpha;
  }

  private setAlpha(alpha: number): void {
    let alpha1: number = alpha;
    if (alpha1 > 255) {
      alpha1 = 255;
    }
    if (alpha1 < 0) {
      alpha1 = 0;
    }
    this.alpha = alpha1;
  }

  private getLower(): number {
    return this.lower;
  }

  private setLower(lower: number): void {
    let lower1: number = lower;
    if (lower1 < 0) {
      lower1 = 0;
    }
    this.lower = lower1;
  }

  private getUpper(): number {
    return this.upper;
  }

  private setUpper(upper: number): void {
    let upper1: number = upper;
    if (upper1 > 255) {
      upper1 = 255;
    }
    this.upper = upper1;
  }
}

/** java.util.Random.nextInt(bound) 的等价：前闭后开 [0, bound)，bound <= 0 抛 IllegalArgumentException。 */
function nextInt(bound: number): number {
  if (bound <= 0) {
    throw new Error('IllegalArgumentException: bound must be positive');
  }
  return Math.floor(Math.random() * bound);
}
