// Kotlin 源: app/src/main/java/io/legado/app/data/entities/ReplaceRule.kt（抽取版）
export class ReplaceRule {
  name: string;
  pattern: string;
  replacement: string;
  isRegex: boolean;
  isEnabled: boolean;
  sortOrder: number;

  constructor(
    name: string = "",
    pattern: string = "",
    replacement: string = "",
    isRegex: boolean = false,
    isEnabled: boolean = true,
    sortOrder: number = 0,
  ) {
    this.name = name;
    this.pattern = pattern;
    this.replacement = replacement;
    this.isRegex = isRegex;
    this.isEnabled = isEnabled;
    this.sortOrder = sortOrder;
  }
}
