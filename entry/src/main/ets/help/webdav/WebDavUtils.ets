/**
 * 进度文件名的两个上游工具函数（本端无 utils/StringExtensions.normalizeFileName 与
 * utils/UrlUtil.replaceReservedChar 的完整移植，这里只落 WebDAV 进度同步用到的两个纯函数）。
 *
 * 出处：
 *  - normalizeFileName：upstream utils/StringExtensions.kt:169-171
 *    （replace(AppPattern.fileNameRegex2, "_")，AppPattern.kt:38 fileNameRegex2 = [\\/:*?"<>|]）
 *  - replaceReservedChar：upstream utils/UrlUtil.kt:26-46（19 个字符逐一替换成 %XX）
 *
 * 为什么不直接用 RegExp：文件名里的字符集是短小的固定集合，逐字符比较与上游 replace 的
 * 分支顺序完全一致，也避开 ArkTS 正则对 '\\' 转义的歧义。
 */

/** 上游 AppPattern.fileNameRegex2 = Regex("[\\\\/:*?\"<>|]") 的等价判定 */
function isFileNameReserved(ch: string): boolean {
  return ch === '\\' || ch === '/' || ch === ':' || ch === '*' || ch === '?'
    || ch === '"' || ch === '<' || ch === '>' || ch === '|';
}

/** 上游 String.normalizeFileName()：命中 [\\/:*?"<>|] 的字符逐个替换成 '_' */
export function normalizeFileName(text: string): string {
  let out: string = '';
  for (let i = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    out += isFileNameReserved(ch) ? '_' : ch;
  }
  return out;
}

/**
 * 上游 UrlUtil.replaceReservedChar：顺序与上游一致（'%' 必须在最前，
 * 否则后面替换出来的 '%' 会被二次编码）。
 */
export function replaceReservedChar(text: string): string {
  let out: string = text;
  out = out.replace(/%/g, '%25');
  out = out.replace(/ /g, '%20');
  out = out.replace(/"/g, '%22');
  out = out.replace(/#/g, '%23');
  out = out.replace(/&/g, '%26');
  out = out.replace(/\(/g, '%28');
  out = out.replace(/\)/g, '%29');
  out = out.replace(/\+/g, '%2B');
  out = out.replace(/,/g, '%2C');
  out = out.replace(/\//g, '%2F');
  out = out.replace(/:/g, '%3A');
  out = out.replace(/;/g, '%3B');
  out = out.replace(/</g, '%3C');
  out = out.replace(/=/g, '%3D');
  out = out.replace(/>/g, '%3E');
  out = out.replace(/\?/g, '%3F');
  out = out.replace(/@/g, '%40');
  out = out.replace(/\\/g, '%5C');
  out = out.replace(/\|/g, '%7C');
  return out;
}
