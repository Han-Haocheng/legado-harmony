/**
 * RSS 分类地址解析 —— 上游 help/source/RssSourceExtensions.kt（57 行）逐行翻译。
 *
 * 文件位置的平台说明：上游这个扩展函数在 help/source/，本批任务的写入域只有 model/rss/** 与 ui/rss/**，
 * 放在这里（import 不到 help/source 的新文件，也不改别人的目录），逻辑与上游一一对应。
 *
 * 行为：
 *  1. sortUrl 是普通串 → 按 "(&&|\n)+" 切成 "名称::地址" 多条；
 *  2. sortUrl 以 <js> / @js: 开头 → 用 JS 求值得到多条（上游结果进 ACache，键 = md5(sourceUrl + sortUrl)）；
 *  3. 切完为空 → 退回单条 ("", sourceUrl)。
 *
 * 平台边界：
 *  - ACache（磁盘缓存）→ 进程内 Map（键仍是 md5(sourceUrl + sortUrl)），重启失效；
 *  - kotlin.runCatching 包住整段：JS 抛错时不抛给调用方，最终按「切完为空」退回 sourceUrl（与上游一致）；
 *  - evalJS 在本端是 JsRuleEval（L2 纯 JS；java/Packages/cookie/cache 会抛 L3 未实现，被 runCatching 吞掉）。
 */
import { RssSource } from '../../data/entities/RssSource';
import { JsRuleEval } from '../../service/jsengine/JsRuleEval';
import { md5Encode } from '../../utils/MD5Utils';

/** 上游 List<Pair<String, String>> 的元素形态：分类名 + 分类地址 */
export class RssSortUrl {
  name: string = '';
  url: string = '';

  constructor(name: string = '', url: string = '') {
    this.name = name;
    this.url = url;
  }
}

/** 上游 private val aCache by lazy { ACache.get("rssSortUrl") } 的替身（见文件头） */
const sortUrlCache: Map<string, string> = new Map<string, string>();

/** 上游 getSortUrlsKey()：md5Encode(sourceUrl + sortUrl) */
function getSortUrlsKey(source: RssSource): string {
  const sortUrl: string = source.sortUrl === null ? '' : source.sortUrl;
  return md5Encode(source.sourceUrl + sortUrl);
}

/** 上游 sortUrls()：返回分类列表；JS 求值的分类地址按 cacheKey 缓存 */
export function sortUrls(source: RssSource): RssSortUrl[] {
  const result: RssSortUrl[] = [];
  const sortUrl: string | null = source.sortUrl;
  if (sortUrl === null) {
    // 上游 sortUrl 可空：sortUrl?.startsWith(...) == true 分支不走，str = null，
    // 后面的 split 也不走，最后 isEmpty() 时补 ("", sourceUrl)。
    result.push(new RssSortUrl('', source.sourceUrl));
    return result;
  }
  const sortUrlsKey: string = getSortUrlsKey(source);
  try {
    let str: string | null = sortUrl;
    const lower: string = sortUrl.toLowerCase();
    if (lower.startsWith('<js>') || lower.startsWith('@js:')) {
      str = sortUrlCache.get(sortUrlsKey) === undefined ? null : sortUrlCache.get(sortUrlsKey) as string;
      if (str === null || str.trim().length === 0) {
        const jsStr: string = sortUrl.startsWith('@')
          ? sortUrl.substring(4)
          : sortUrl.substring(4, sortUrl.lastIndexOf('<'));
        const value: Object | null = JsRuleEval.evalJs(jsStr, null, null, null);
        str = value === null ? 'null' : String(value);
        sortUrlCache.set(sortUrlsKey, str);
      }
    }
    if (str !== null) {
      const parts: string[] = str.split(/(?:&&|\n)+/);
      for (let i = 0; i < parts.length; i++) {
        const sort: string = parts[i];
        const splitIndex: number = sort.indexOf('::');
        const name: string = splitIndex < 0 ? sort : sort.substring(0, splitIndex);
        const url: string = splitIndex < 0 ? '' : sort.substring(splitIndex + 2);
        if (url.length > 0) {
          result.push(new RssSortUrl(name, url));
        }
      }
    }
    if (result.length === 0) {
      result.push(new RssSortUrl('', source.sourceUrl));
    }
  } catch (err) {
    // 上游 runCatching：JS 抛错后不再补任何分类，直接返回已收集部分（此处为空数组）
  }
  return result;
}

/** 上游 removeSortCache()：删掉该源的 JS 分类缓存 */
export function removeSortCache(source: RssSource): void {
  sortUrlCache.delete(getSortUrlsKey(source));
}
