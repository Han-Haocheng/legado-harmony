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
}
