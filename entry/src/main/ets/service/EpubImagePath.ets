// EPUB 包内图片路径解析（平台无关）。
//
// 为什么单独成文件：EpubBookParser.ets 依赖 @kit.CoreFileKit / @kit.ArkTS / @kit.BasicServicesKit，
// 不能在 Node 里跑；而「<img src> → 包内路径」是纯字符串运算，抽出来后可以整份复制成 .ts
// 对真实 EPUB 语料做离线验证（.refs/epub-image-case/）。EpubBookParser.resolveImagePath 直接
// 调用本文件，因此离线验证跑的就是生产代码那一份实现，不会出现「验证一份、上线另一份」。
//
// 路径口径与 EpubBookParser 原有的 OPF/NCX 私有实现一致（同样的 decodeHref / resolvePath /
// normalizePath 规则）。本文件是**独立副本**：不改动非图片路径的既有行为，代价是两处规则
// 需要同步维护（EpubBookParser 的私有方法只管 OPF/NCX/封面，与图片路径无调用关系）。
//
// 规则：
//   - href 先去掉 #fragment / ?query 再做一次百分号解码；
//   - 相对路径相对「当前 xhtml 所在目录」解析，以 '/' 开头的视为包根绝对路径；
//   - '.' 丢弃、'..' 回退一层，回退越界时直接丢弃（不会逃出解压目录）。

/** <img src> 归一化结果：包内路径，或空串（包外链接 / 空 src / 解析失败）。 */
export class EpubImagePath {
  /** 去掉首尾空白、#fragment、?query，并做一次百分号解码（与 EpubBookParser.decodeHref 同口径）。 */
  static decodeHref(href: string): string {
    let value: string = href.trim();
    const hash: number = value.indexOf('#');
    if (hash >= 0) {
      value = value.substring(0, hash);
    }
    const query: number = value.indexOf('?');
    if (query >= 0) {
      value = value.substring(0, query);
    }
    try {
      return decodeURIComponent(value);
    } catch (err) {
      return value;
    }
  }

  /**
   * 是否是 EPUB 包外链接：协议相对（//host/...）、带 scheme 的（http: / https: / data: / file: ...）。
   * 包内相对路径里出现 ':' 只可能是文件名的一部分，这种没有 scheme 语义，仍按包内路径处理。
   */
  static isExternal(href: string): boolean {
    const lower: string = href.toLowerCase();
    if (lower.indexOf('//') === 0) {
      return true;
    }
    const colon: number = lower.indexOf(':');
    if (colon <= 0) {
      return false;
    }
    // ':' 出现在第一个 '/' 之后 → 是路径段里的字符，不是 scheme
    const slash: number = lower.indexOf('/');
    if (slash >= 0 && slash < colon) {
      return false;
    }
    return true;
  }

  /** 取目录部分（不含末尾 '/'）；根目录返回空串。 */
  static dirName(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index > 0 ? path.substring(0, index) : '';
  }

  /** 归一化：去掉空段与 '.'，'..' 回退一层；越界回退直接丢弃。 */
  static normalize(path: string): string {
    const parts: string[] = path.split('/');
    const kept: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const segment: string = parts[i];
      if (segment.length === 0 || segment === '.') {
        continue;
      }
      if (segment === '..') {
        if (kept.length > 0) {
          kept.pop();
        }
      } else {
        kept.push(segment);
      }
    }
    return kept.join('/');
  }

  /** 相对 baseDir 解析 href（href 以 '/' 开头视为包根绝对路径）。 */
  static resolve(baseDir: string, href: string): string {
    if (href.length > 0 && href.charAt(0) === '/') {
      return EpubImagePath.normalize(href);
    }
    if (baseDir.length === 0) {
      return EpubImagePath.normalize(href);
    }
    return EpubImagePath.normalize(baseDir + '/' + href);
  }

  /**
   * 章节 xhtml 路径 + `<img src>` → EPUB 包内路径。
   * 空 src / 包外链接返回空串；**不检查文件是否存在**（那是解析器 + fileIo 的事）。
   */
  static resolveImage(chapterPath: string, src: string): string {
    const href: string = EpubImagePath.decodeHref(src);
    if (href.length === 0 || EpubImagePath.isExternal(href)) {
      return '';
    }
    return EpubImagePath.resolve(EpubImagePath.dirName(chapterPath), href);
  }
}
