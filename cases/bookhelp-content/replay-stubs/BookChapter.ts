// [case-glue] 边界替身：产品 BookChapter 实体的最小面（含 getFileName 逐字同实现）。
import { md5Encode16 } from '../../utils/MD5Utils';

export class BookChapter {
  url: string = '';
  title: string = '';
  isVolume: boolean = false;
  baseUrl: string = '';
  bookUrl: string = '';
  index: number = 0;
  wordCount: string | null = null;
  start: number | null = null;
  end: number | null = null;
  private titleMD5: string | null = null;

  constructor(index: number = 0, bookUrl: string = '', title: string = '', url: string = '') {
    this.index = index;
    this.bookUrl = bookUrl;
    this.title = title;
    this.url = url;
  }

  getFileName(suffix: string = 'nb'): string {
    if (this.titleMD5 === null) {
      this.titleMD5 = md5Encode16(this.title);
    }
    return String(this.index).padStart(5, '0') + '-' + this.titleMD5 + '.' + suffix;
  }
}
