// 边界替身：上游 pathOf 的等价（本 case 只用于 resolveImagePath 的路径归一读数）。
export function pathOf(uri) {
  if (uri.startsWith('file://')) {
    const rest = uri.substring('file://'.length);
    return rest.length > 0 && rest[0] === '/' ? rest : rest;
  }
  return uri;
}
