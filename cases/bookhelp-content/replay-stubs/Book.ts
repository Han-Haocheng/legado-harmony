// [case-glue] 边界替身：产品 Book 实体的最小面（BookHelp 内容/图片缓存批用到的字段与目录名/字符集方法）。
// 逻辑逐字对齐上游 Book.kt getFolderName/getFolderNameNoCache/fileCharset 与产品 Book.ets 同实现；
// 其余实体字段/方法不在本 case 覆盖（由实体自身 case 承担）。
import { md5Encode16 } from '../../utils/MD5Utils';
import { forName } from '../../utils/Charsets';

export class Book {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  origin: string = 'loc_book';
  originName: string = '';
  type: number = 8;
  charset: string | null = null;
  private folderName: string | null = null;

  constructor(bookUrl: string = '', name: string = '') {
    this.bookUrl = bookUrl;
    this.name = name;
  }

  getFolderName(): string {
    if (this.folderName !== null) {
      return this.folderName;
    }
    this.folderName = this.getFolderNameNoCache();
    return this.folderName;
  }

  getFolderNameNoCache(): string {
    const cleaned: string = this.name.replace(/[\\/:*?"<>|.]/g, '');
    return cleaned.substring(0, Math.min(9, cleaned.length)) + md5Encode16(this.bookUrl);
  }

  fileCharset(): any {
    return forName(this.charset !== null ? this.charset : 'UTF-8');
  }
}
