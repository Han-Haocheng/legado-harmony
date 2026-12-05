import { PackageResourcePolicy } from './PackageResource';

/**
 * 上游：app/src/main/java/io/legado/app/help/config/BubbleSvgPolicy.kt（63 行，internal object）
 *
 * 1:1：对象名/方法名/参数逐字；正则逐字（含 IGNORE_CASE / DOT_MATCHES_ALL）；
 * require 的消息文本逐字保留。
 * 允许不同的部分：java.util.Locale.ROOT 的 lowercase → toLowerCase()（无 locale 的 ArkTS 语义），
 * Kotlin 的 Regex 选项 → JS 正则 flags。
 */
export class BubbleSvgPolicy {
  static escapeText(value: string): string {
    return value.replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&apos;');
  }

  private static readonly EVENT_HANDLER_PATTERN: RegExp = /\son[a-z]+\s*=/gi;

  private static readonly HREF_PATTERN: RegExp = /(?:href|xlink:href)\s*=\s*(["'])(.*?)\1/gis;

  private static readonly URL_PATTERN: RegExp = /url\s*\((.*?)\)/gis;

  static validate(svg: string): void {
    const lower: string = svg.toLowerCase();
    if (lower.indexOf('<svg') < 0) throw new Error('bubble template is not SVG');
    if (lower.indexOf('<!doctype') >= 0 || lower.indexOf('<!entity') >= 0) {
      throw new Error('bubble SVG contains XML entities');
    }
    if (lower.indexOf('<?xml-stylesheet') >= 0) {
      throw new Error('bubble SVG contains an external stylesheet');
    }
    if (lower.indexOf('<script') >= 0 || lower.indexOf('<foreignobject') >= 0) {
      throw new Error('bubble SVG contains active content');
    }
    if (BubbleSvgPolicy.EVENT_HANDLER_PATTERN.test(svg)) {
      throw new Error('bubble SVG contains event handlers');
    }
    BubbleSvgPolicy.HREF_PATTERN.lastIndex = 0;
    let match: RegExpExecArray | null = BubbleSvgPolicy.HREF_PATTERN.exec(svg);
    while (match !== null) {
      BubbleSvgPolicy.requireSafeReference(match[2].trim(), 'external reference');
      match = BubbleSvgPolicy.HREF_PATTERN.exec(svg);
    }
    BubbleSvgPolicy.URL_PATTERN.lastIndex = 0;
    match = BubbleSvgPolicy.URL_PATTERN.exec(svg);
    while (match !== null) {
      BubbleSvgPolicy.requireSafeReference(match[1].trim().replace(/^["']+|["']+$/g, ''), 'external URL');
      match = BubbleSvgPolicy.URL_PATTERN.exec(svg);
    }
  }

  static packageReferences(svg: string): Set<string> {
    const result: Set<string> = new Set<string>();
    BubbleSvgPolicy.HREF_PATTERN.lastIndex = 0;
    let match: RegExpExecArray | null = BubbleSvgPolicy.HREF_PATTERN.exec(svg);
    while (match !== null) {
      const value: string = match[2].trim();
      if (BubbleSvgPolicy.isPackageReference(value)) result.add(value);
      match = BubbleSvgPolicy.HREF_PATTERN.exec(svg);
    }
    BubbleSvgPolicy.URL_PATTERN.lastIndex = 0;
    match = BubbleSvgPolicy.URL_PATTERN.exec(svg);
    while (match !== null) {
      const value: string = match[1].trim().replace(/^["']+|["']+$/g, '');
      if (BubbleSvgPolicy.isPackageReference(value)) result.add(value);
      match = BubbleSvgPolicy.URL_PATTERN.exec(svg);
    }
    return result;
  }

  private static requireSafeReference(value: string, description: string): void {
    if (value.startsWith('#') || value.toLowerCase().startsWith('data:image/')
      || PackageResourcePolicy.isSafeReference(value)) {
      return;
    }
    throw new Error('bubble SVG contains an ' + description);
  }

  private static isPackageReference(value: string): boolean {
    return !value.startsWith('#') && !value.toLowerCase().startsWith('data:image/')
      && PackageResourcePolicy.isSafeReference(value);
  }
}
