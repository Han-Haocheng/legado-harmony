/**
 * TXT 分章规则。字段与上游 data/entities/TxtTocRule.kt 逐项对齐：
 *   id / name / chapterRule / volumeRule / example / serialNumber / enable
 * 上游 @PrimaryKey 是 id，默认值为 System.currentTimeMillis()，这里保持一致。
 */
export class TxtTocRule {
  id: number = 0;
  name: string = '';
  /** 章节标题正则（Java 方言，编译时走 JavaRegexCompat） */
  chapterRule: string = '';
  /** 卷名正则，鸿蒙端暂未使用，保留字段与上游一致 */
  volumeRule: string = '';
  /** 规则示例文本 */
  example: string | null = null;
  /** 越小越优先；-1 表示用户规则优先于内置 */
  serialNumber: number = -1;
  enable: boolean = true;

  /** 主构造参数顺序与上游 data class 一致（批 4 自 service/localBook/Models.ets 并回） */
  constructor(
    id: number = 0,
    name: string = '',
    chapterRule: string = '',
    volumeRule: string = '',
    example: string | null = null,
    serialNumber: number = -1,
    enable: boolean = true,
  ) {
    this.id = id;
    this.name = name;
    this.chapterRule = chapterRule;
    this.volumeRule = volumeRule;
    this.example = example;
    this.serialNumber = serialNumber;
    this.enable = enable;
  }

  static copyOf(other: TxtTocRule): TxtTocRule {
    const r = new TxtTocRule();
    r.id = other.id;
    r.name = other.name;
    r.chapterRule = other.chapterRule;
    r.volumeRule = other.volumeRule;
    r.example = other.example;
    r.serialNumber = other.serialNumber;
    r.enable = other.enable;
    return r;
  }

  /**
   * 上游 TxtTocRule.kt:21-23 hashCode() = id.hashCode()。
   * Kotlin Long.hashCode() = (int)(v xor (v ushr 32))；JS 位运算只有 32 位，
   * 故先拆出 64 位无符号高低半字（负数按补码），再由 `^` 的 ToInt32 截断成有符号 32 位。
   */
  hashCode(): number {
    const value: number = Math.trunc(this.id);
    const abs: number = Math.abs(value);
    let hi: number = Math.floor(abs / 4294967296) % 4294967296;
    let lo: number = Math.floor(abs % 4294967296);
    if (value < 0) {
      if (lo === 0) {
        hi = (4294967296 - hi) % 4294967296;
      } else {
        lo = 4294967296 - lo;
        hi = 4294967295 - hi;
      }
    }
    return lo ^ hi;
  }

  /** 上游 TxtTocRule.kt:25-30 equals(other: Any?)：按主键 id 判定，非 TxtTocRule 一律 false */
  equals(other: TxtTocRule | null): boolean {
    if (other === null || other === undefined) {
      return false;
    }
    return other.id === this.id;
  }
}
