/**
 * 上游：app/src/main/java/io/legado/app/help/config/CustomTipPlaceholder.kt（70 行）
 *
 * 内置自定义页眉/页脚模板占位符：12 个 token（带花括号）/ key（去括号）/ 本地化 label 资源；
 * extractPlaceholders 扫描 `{` 到其后第一个 `}` 之间的非空串，未闭合的 `{` 忽略；
 * isValid 要求提取出的 key 全部命中 validKeys（无占位符/空模板为 true）。
 *
 * 平台边界（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H3」）：
 *  - Kotlin `enum class` 带属性 → ArkTS enum 不支持成员属性，改类 + 静态常量实例 + 只读字段
 *    （同 H1 AppUpdateEndpoint 做法）；
 *  - `@StringRes labelRes: Int`（R.string.placeholder_*）→ `Resource`（$r('app.string.placeholder_*')，
 *    产品 resources/base/element/string.json 已有 12 条同名文案）；
 *  - 上游 `values()`（enum entries）→ 静态 `values()`（保持 12 个成员声明顺序）。
 */
export class CustomTipPlaceholder {
  static readonly BOOK_NAME: CustomTipPlaceholder =
    new CustomTipPlaceholder('{BookName}', 'BookName', $r('app.string.placeholder_book_name'));
  static readonly CHAPTER_TITLE: CustomTipPlaceholder =
    new CustomTipPlaceholder('{ChapterTitle}', 'ChapterTitle', $r('app.string.placeholder_chapter_title'));
  static readonly TIME: CustomTipPlaceholder =
    new CustomTipPlaceholder('{Time}', 'Time', $r('app.string.placeholder_time'));
  static readonly BATTERY_PERCENT: CustomTipPlaceholder =
    new CustomTipPlaceholder('{BatteryPercent}', 'BatteryPercent', $r('app.string.placeholder_battery_percent'));
  static readonly CHAPTER_INDEX: CustomTipPlaceholder =
    new CustomTipPlaceholder('{ChapterIndex}', 'ChapterIndex', $r('app.string.placeholder_chapter_index'));
  static readonly CHAPTER_SIZE: CustomTipPlaceholder =
    new CustomTipPlaceholder('{ChapterSize}', 'ChapterSize', $r('app.string.placeholder_chapter_size'));
  static readonly PAGE_INDEX: CustomTipPlaceholder =
    new CustomTipPlaceholder('{PageIndex}', 'PageIndex', $r('app.string.placeholder_page_index'));
  static readonly PAGE_SIZE: CustomTipPlaceholder =
    new CustomTipPlaceholder('{PageSize}', 'PageSize', $r('app.string.placeholder_page_size'));
  static readonly PAGE_REMAINING: CustomTipPlaceholder =
    new CustomTipPlaceholder('{PageRemaining}', 'PageRemaining', $r('app.string.placeholder_page_remaining'));
  static readonly READ_PROGRESS: CustomTipPlaceholder =
    new CustomTipPlaceholder('{ReadProgress}', 'ReadProgress', $r('app.string.placeholder_read_progress'));
  static readonly FULL_PAGE_INDEX: CustomTipPlaceholder =
    new CustomTipPlaceholder('{FullPageIndex}', 'FullPageIndex', $r('app.string.placeholder_full_page_index'));
  static readonly FULL_PAGE_SIZE: CustomTipPlaceholder =
    new CustomTipPlaceholder('{FullPageSize}', 'FullPageSize', $r('app.string.placeholder_full_page_size'));

  readonly token: string;
  readonly key: string;
  readonly labelRes: Resource;

  private constructor(token: string, key: string, labelRes: Resource) {
    this.token = token;
    this.key = key;
    this.labelRes = labelRes;
  }

  /** 上游 enum entries（声明顺序，12 个） */
  static values(): CustomTipPlaceholder[] {
    return [
      CustomTipPlaceholder.BOOK_NAME,
      CustomTipPlaceholder.CHAPTER_TITLE,
      CustomTipPlaceholder.TIME,
      CustomTipPlaceholder.BATTERY_PERCENT,
      CustomTipPlaceholder.CHAPTER_INDEX,
      CustomTipPlaceholder.CHAPTER_SIZE,
      CustomTipPlaceholder.PAGE_INDEX,
      CustomTipPlaceholder.PAGE_SIZE,
      CustomTipPlaceholder.PAGE_REMAINING,
      CustomTipPlaceholder.READ_PROGRESS,
      CustomTipPlaceholder.FULL_PAGE_INDEX,
      CustomTipPlaceholder.FULL_PAGE_SIZE
    ];
  }

  /** 上游 companion `private val validKeys: Set<String> = values().mapTo(hashSetOf()) { it.key }` */
  private static validKeysValue: Set<string> | null = null;

  private static validKeys(): Set<string> {
    let keys: Set<string> | null = CustomTipPlaceholder.validKeysValue;
    if (keys === null) {
      keys = new Set<string>();
      const entries: CustomTipPlaceholder[] = CustomTipPlaceholder.values();
      for (let i: number = 0; i < entries.length; i++) {
        keys.add(entries[i].key);
      }
      CustomTipPlaceholder.validKeysValue = keys;
    }
    return keys;
  }

  /** 上游 fun extractPlaceholders(template: String): List<String> */
  static extractPlaceholders(template: string): string[] {
    if (template.length === 0) {
      return [];
    }
    const result: string[] = [];
    let i: number = 0;
    while (i < template.length) {
      const open: number = template.indexOf('{', i);
      if (open < 0) {
        break;
      }
      const close: number = template.indexOf('}', open + 1);
      if (close < 0) {
        break;
      }
      const inside: string = template.substring(open + 1, close);
      if (inside.length > 0) {
        result.push(inside);
      }
      i = close + 1;
    }
    return result;
  }

  /** 上游 fun isValid(template: String): Boolean */
  static isValid(template: string): boolean {
    const keys: Set<string> = CustomTipPlaceholder.validKeys();
    const extracted: string[] = CustomTipPlaceholder.extractPlaceholders(template);
    for (let i: number = 0; i < extracted.length; i++) {
      if (!keys.has(extracted[i])) {
        return false;
      }
    }
    return true;
  }
}