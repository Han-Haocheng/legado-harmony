// 边界替身：utils/MD5Utils#md5Encode16，只为 import 可解析而存在。
// 同 stub-fileio.ts：重放路径上 cacheRoot 未注入，coverPathOf 在调本函数之前就返回空串，本替身不被调用。
// 封面文件名口径（上游 LocalBook.getCoverPath = md5-16(bookUrl)）不在本 case 判据内。
export function md5Encode16(_text: string): string { return ''; }
