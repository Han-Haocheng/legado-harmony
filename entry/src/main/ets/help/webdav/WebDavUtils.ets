/**
 * 兼容指针（issue #670）：本文件原先的两个上游工具函数已分别收口到 canonical（§5.1 替换即删除）：
 *  - normalizeFileName → utils/StringExtensions.ets（U4 #650）
 *  - replaceReservedChar → utils/UrlUtil.ets#UrlUtil（U5 #670）
 * 实现已删除；保留转发仅防外部旧引用，仓内调用方已改引 canonical。
 */
import { UrlUtil } from '../../utils/UrlUtil';

/** 上游 UrlUtil.replaceReservedChar 的转发指针（实现见 utils/UrlUtil.ets）。 */
export function replaceReservedChar(text: string): string {
  return UrlUtil.replaceReservedChar(text);
}
