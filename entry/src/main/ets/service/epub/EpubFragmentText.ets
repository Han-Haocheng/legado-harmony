// 【C 类平台替身 / fallback，不是主路径】正文 fragment 截取的文本级实现。
//
// 主路径是 model/localBook/LocalBookSemanticHtml.ets 的 cutChapterBodyHtml()：
// 它按上游 LocalBookSemanticHtml.kt:53-114 在 lib/jsoup/Dom.ets 的 DOM 上做 trimBefore/trimAfter，
// 并删 [style*=display:none]。本文件**只在 DOM 解析抛错时**由那个入口内部调用，
// 调用方（service/EpubBookParser）不得直接 import 本文件。
//
// 替身可证范围：片段边界只按「元素起始标签的字符位置」判定，能覆盖
//   1) startId/endId 都命中且不在同一嵌套层；2) 只有一端命中（另一端不截）；3) 两个 id 都不存在（原样返回）。
// 替身失效范围（与上游 DOM 语义不同，均为已知偏差）：
//   1) 祖先包装标签在截断处被丢弃（上游保留空壳祖先），块级换行可能少一层缩进；
//   2) 不删 [style*=display:none] 元素（DOM 主路径会删）；
//   3) 不按 id/name 的属性语义查找：只看标签里有没有 name="ID"/id="ID" 这个字面串，
//      大小写与 HTML 实体解码行为都不保证与 jsoup 一致。
// 上一轮曾把它当主路径，本批已降级；它的存在只为「DOM 解析失败也给出近似片段」。

import { EpubBookAssembler } from './EpubBookAssembler';

/** 内容按原始文本处理、内部不解析标签的元素（避免把脚本里的 '<' 当标签） */
const RAW_TEXT_TAGS: Set<string> = new Set<string>([
  'script', 'style', 'textarea', 'title', 'xmp', 'iframe', 'noembed', 'noframes', 'plaintext',
]);

class TagHit {
  start: number = 0;
  end: number = 0;
  name: string = '';
  attrs: Map<string, string> = new Map<string, string>();
}

/**
 * 按 fragmentId 截取原始 xhtml：startFragmentId/endFragmentId 都可能为 null（不截）。
 * 两个 id 都找不到时原样返回（上游此时不动 body）。
 */
export function cutChapterBodyText(
  raw: string,
  startFragmentId: string | null,
  endFragmentId: string | null,
): string {
  const startId: string = decodeFragment(startFragmentId);
  const endId: string = decodeFragment(endFragmentId);
  const startAt: number = startId.length > 0 ? findElementStart(raw, startId) : -1;
  let endAt: number = -1;
  if (endId.length > 0 && endId !== startId) {
    endAt = findElementStart(raw, endId);
  }
  if (startAt < 0 && endAt < 0) {
    return raw;
  }
  if (startAt >= 0 && endAt >= 0 && endAt <= startAt) {
    endAt = -1;
  }
  const from: number = startAt < 0 ? 0 : startAt;
  const to: number = endAt < 0 ? raw.length : endAt;
  return raw.substring(from, to);
}

/** 上游 decodeFragment：URLDecoder 解一遍（'+' 先换成 %2B，所以不会被当成空格） */
function decodeFragment(fragment: string | null): string {
  if (fragment === null) {
    return '';
  }
  return EpubBookAssembler.decodePercent(fragment);
}

/** 先按 id 找，找不到再按 name 找（上游 findByIdOrName 的顺序） */
function findElementStart(raw: string, fragmentId: string): number {
  const byId: number = scanForAttribute(raw, 'id', fragmentId);
  if (byId >= 0) {
    return byId;
  }
  return scanForAttribute(raw, 'name', fragmentId);
}

function scanForAttribute(raw: string, attribute: string, expected: string): number {
  let i: number = 0;
  const n: number = raw.length;
  while (i < n) {
    const lt: number = raw.indexOf('<', i);
    if (lt < 0) {
      return -1;
    }
    const next: string = lt + 1 < n ? raw.charAt(lt + 1) : '';
    if (next === '!' || next === '?') {
      const gt: number = raw.indexOf('>', lt + 2);
      if (gt < 0) {
        return -1;
      }
      i = gt + 1;
      continue;
    }
    if (next === '/') {
      const gt: number = raw.indexOf('>', lt + 2);
      if (gt < 0) {
        return -1;
      }
      i = gt + 1;
      continue;
    }
    const hit: TagHit | null = readStartTag(raw, lt);
    if (hit === null) {
      return -1;
    }
    const value: string | undefined = hit.attrs.get(attribute);
    if (value !== undefined && value === expected) {
      return hit.start;
    }
    if (RAW_TEXT_TAGS.has(hit.name)) {
      const close: number = findEndTag(raw, hit.end + 1, hit.name);
      if (close < 0) {
        return -1;
      }
      i = close;
      continue;
    }
    i = hit.end + 1;
  }
  return -1;
}

/** 解析 lt 位置的开始标签（含属性），失败返回 null */
function readStartTag(raw: string, lt: number): TagHit | null {
  const n: number = raw.length;
  let i: number = lt + 1;
  const nameStart: number = i;
  while (i < n && isNameChar(raw.charCodeAt(i))) {
    i++;
  }
  if (i === nameStart) {
    return null;
  }
  const hit: TagHit = new TagHit();
  hit.start = lt;
  hit.name = raw.substring(nameStart, i).toLowerCase();
  while (i < n) {
    while (i < n && isSpace(raw.charCodeAt(i))) {
      i++;
    }
    if (i >= n) {
      return null;
    }
    if (raw.charAt(i) === '>') {
      hit.end = i;
      return hit;
    }
    if (raw.charAt(i) === '/' && i + 1 < n && raw.charAt(i + 1) === '>') {
      hit.end = i + 1;
      return hit;
    }
    const keyStart: number = i;
    while (i < n && !isSpace(raw.charCodeAt(i)) && raw.charAt(i) !== '=' &&
      raw.charAt(i) !== '>' && raw.charAt(i) !== '/') {
      i++;
    }
    if (i === keyStart) {
      i++;
      continue;
    }
    const key: string = raw.substring(keyStart, i).toLowerCase();
    while (i < n && isSpace(raw.charCodeAt(i))) {
      i++;
    }
    let value: string = '';
    if (i < n && raw.charAt(i) === '=') {
      i++;
      while (i < n && isSpace(raw.charCodeAt(i))) {
        i++;
      }
      if (i < n && (raw.charAt(i) === '"' || raw.charAt(i) === "'")) {
        const quote: string = raw.charAt(i);
        i++;
        const valueStart: number = i;
        while (i < n && raw.charAt(i) !== quote) {
          i++;
        }
        value = raw.substring(valueStart, i);
        if (i < n) {
          i++;
        }
      } else {
        const valueStart: number = i;
        while (i < n && !isSpace(raw.charCodeAt(i)) && raw.charAt(i) !== '>') {
          i++;
        }
        value = raw.substring(valueStart, i);
      }
    }
    hit.attrs.set(key, value);
  }
  return null;
}

function findEndTag(raw: string, from: number, name: string): number {
  let i: number = from;
  const n: number = raw.length;
  while (i < n) {
    const lt: number = raw.indexOf('</', i);
    if (lt < 0) {
      return -1;
    }
    let j: number = lt + 2;
    let ok: boolean = true;
    for (let k: number = 0; k < name.length; k++) {
      if (j + k >= n || raw.charAt(j + k).toLowerCase() !== name.charAt(k)) {
        ok = false;
        break;
      }
    }
    if (ok) {
      return lt;
    }
    i = lt + 2;
  }
  return -1;
}

function isNameChar(code: number): boolean {
  return (code >= 0x61 && code <= 0x7a) || (code >= 0x41 && code <= 0x5a) ||
    (code >= 0x30 && code <= 0x39) || code === 0x2d || code === 0x5f || code === 0x3a;
}

function isSpace(code: number): boolean {
  return code === 0x20 || code === 0x09 || code === 0x0a || code === 0x0d || code === 0x0c;
}
