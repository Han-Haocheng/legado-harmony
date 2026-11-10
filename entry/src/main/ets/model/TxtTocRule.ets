/**
 * TXT 分章规则。与上游 data/entities/TxtTocRule.kt 对齐：
 * 上游还有 example/volumeRule/regexMode 等字段，鸿蒙端只保留解析必需的。
 */
export class TxtTocRule {
  id: number = 0;
  name: string = '';
  /** 章节标题正则（Java 方言，编译时走 RegexCompat） */
  rule: string = '';
  enable: boolean = true;
  /** 越小越优先；上游默认 -1 表示用户规则优先于内置 */
  serialNumber: number = -1;

  static copyOf(other: TxtTocRule): TxtTocRule {
    const r = new TxtTocRule();
    r.id = other.id;
    r.name = other.name;
    r.rule = other.rule;
    r.enable = other.enable;
    r.serialNumber = other.serialNumber;
    return r;
  }
}
