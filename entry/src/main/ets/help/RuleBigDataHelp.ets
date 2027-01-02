/**
 * 上游：app/src/main/java/io/legado/app/help/RuleBigDataHelp.kt（145 行）
 *
 * 规则大变量落盘：ruleData/{book,rss}/<md5>/<md5>/<md5>.txt，键名走 MD5，bookUrl.txt/origin.txt
 * 只在缺失时写；value=null 删值文件；clearInvalid 清掉无效目录内容（目录本身保留）。
 *
 * 平台替换（平台替身，档 4，登记见 docs/known-deviations.md「help 批 H2」）：
 *  - splitties.init.appCtx.externalFiles → 可注入 filesDir（configure）或 AppModule.context.filesDir；
 *    上游 externalFiles 与 filesDir 的差异只在卸载后是否保留（本端随应用数据清除）。
 *  - java.io.File / FileUtils → @kit.CoreFileKit fileIo（mkdrs/unlink/rmdir 语义按 FileUtils.delete 复刻）；
 *  - withContext(Dispatchers.IO) → async/Promise（clearInvalid 返回 Promise；DAO has 为异步）；
 *  - appDb.bookDao.has / rssSourceDao.has → AppModule.book.has / AppModule.rssSources.getByKey
 *    （可通过 configureDaoHooks 注入同步判定替身用于确定性重放）。
 *  - 上游 `object RuleBigDataHelp` → ArkTS class 静态方法；md5Encode 直接用产品 utils/MD5Utils。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { md5Encode } from '../utils/MD5Utils';
import { AppModule } from '../di/AppModule';

export type RuleBookExistsHook = (bookUrl: string) => Promise<boolean>;
export type RuleRssExistsHook = (origin: string) => Promise<boolean>;

export class RuleBigDataHelp {
  private static filesDir: string = '';
  private static bookExistsHook: RuleBookExistsHook | null = null;
  private static rssExistsHook: RuleRssExistsHook | null = null;

  /** 平台替身注入点：显式指定规则数据根（对应上游 appCtx.externalFiles） */
  static configure(filesDir: string): void {
    RuleBigDataHelp.filesDir = filesDir;
  }

  /** 测试/接线注入点：clearInvalid 的存在性判定（不注入时走 AppModule DAO） */
  static configureDaoHooks(bookExists: RuleBookExistsHook | null, rssExists: RuleRssExistsHook | null): void {
    RuleBigDataHelp.bookExistsHook = bookExists;
    RuleBigDataHelp.rssExistsHook = rssExists;
  }

  private static externalRoot(): string {
    if (RuleBigDataHelp.filesDir.length > 0) {
      return RuleBigDataHelp.filesDir;
    }
    return AppModule.context.filesDir;
  }

  private static rootDir(): string {
    return RuleBigDataHelp.ensureDir(RuleBigDataHelp.externalRoot() + '/ruleData');
  }

  private static bookDir(): string {
    return RuleBigDataHelp.ensureDir(RuleBigDataHelp.rootDir() + '/book');
  }

  private static rssDir(): string {
    return RuleBigDataHelp.ensureDir(RuleBigDataHelp.rootDir() + '/rss');
  }

  private static ensureDir(path: string): string {
    try {
      fs.mkdirSync(path, true);
    } catch (err) {
      // 已存在视为成功
    }
    return path;
  }

  private static exist(path: string): boolean {
    try {
      fs.accessSync(path);
      return true;
    } catch (err) {
      return false;
    }
  }

  private static isDirectory(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (err) {
      return false;
    }
  }

  private static listChildren(path: string): string[] {
    try {
      const names: string[] = fs.listFileSync(path);
      const out: string[] = [];
      for (let i: number = 0; i < names.length; i++) {
        out.push(path + '/' + names[i]);
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  private static readText(path: string): string {
    try {
      return fs.readTextSync(path, { encoding: 'utf-8' });
    } catch (err) {
      return '';
    }
  }

  private static writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, text);
    } finally {
      fs.closeSync(file);
    }
  }

  private static createFile(path: string): string {
    if (!RuleBigDataHelp.exist(path)) {
      const slash: number = path.lastIndexOf('/');
      const parent: string = slash <= 0 ? '' : path.substring(0, slash);
      if (parent.length > 0) {
        RuleBigDataHelp.ensureDir(parent);
      }
      try {
        const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
        fs.closeSync(file);
      } catch (err) {
        // 与上游 createFileIfNotExist 的吞异常口径一致
      }
    }
    return path;
  }

  private static join(root: string, parts: string[]): string {
    let path: string = root;
    for (let i: number = 0; i < parts.length; i++) {
      path += '/' + parts[i];
    }
    return path;
  }

  /** 上游 FileUtils.delete(file, deleteRootDir=false)：目录内容递归删除，根目录仅在 deleteRootDir 时删 */
  private static deletePath(path: string, deleteRootDir: boolean): boolean {
    if (!RuleBigDataHelp.exist(path)) {
      return false;
    }
    if (RuleBigDataHelp.isDirectory(path)) {
      const children: string[] = RuleBigDataHelp.listChildren(path);
      for (let i: number = 0; i < children.length; i++) {
        RuleBigDataHelp.deletePath(children[i], true);
      }
      if (deleteRootDir) {
        try {
          fs.rmdirSync(path);
        } catch (err) {
          // 目录非空或删除失败与上游返回 false 同口径
        }
      }
    } else {
      try {
        fs.unlinkSync(path);
      } catch (err) {
        // 同 FileUtils.deletePath 的布尔结果
      }
    }
    return true;
  }

  static async clearInvalid(): Promise<void> {
    const bookData: string = RuleBigDataHelp.bookDir();
    const bookChildren: string[] = RuleBigDataHelp.listChildren(bookData);
    for (let i: number = 0; i < bookChildren.length; i++) {
      const child: string = bookChildren[i];
      if (!RuleBigDataHelp.isDirectory(child)) {
        RuleBigDataHelp.deletePath(child, false);
      } else {
        const bookUrlFile: string = child + '/bookUrl.txt';
        if (!RuleBigDataHelp.exist(bookUrlFile)) {
          RuleBigDataHelp.deletePath(child, false);
        } else {
          const bookUrl: string = RuleBigDataHelp.readText(bookUrlFile);
          const known: boolean = RuleBigDataHelp.bookExistsHook !== null
            ? await RuleBigDataHelp.bookExistsHook(bookUrl)
            : await AppModule.book.has(bookUrl);
          if (!known) {
            RuleBigDataHelp.deletePath(child, false);
          }
        }
      }
    }
    const rssData: string = RuleBigDataHelp.rssDir();
    const rssChildren: string[] = RuleBigDataHelp.listChildren(rssData);
    for (let i: number = 0; i < rssChildren.length; i++) {
      const child: string = rssChildren[i];
      if (!RuleBigDataHelp.isDirectory(child)) {
        RuleBigDataHelp.deletePath(child, false);
      } else {
        const originFile: string = child + '/origin.txt';
        if (!RuleBigDataHelp.exist(originFile)) {
          RuleBigDataHelp.deletePath(child, false);
        } else {
          const origin: string = RuleBigDataHelp.readText(originFile);
          const known: boolean = RuleBigDataHelp.rssExistsHook !== null
            ? await RuleBigDataHelp.rssExistsHook(origin)
            : (await AppModule.rssSources.getByKey(origin)) !== null;
          if (!known) {
            RuleBigDataHelp.deletePath(child, false);
          }
        }
      }
    }
  }

  static putBookVariable(bookUrl: string, key: string, value: string | null): void {
    const md5BookUrl: string = md5Encode(bookUrl);
    const md5Key: string = md5Encode(key);
    const valuePath: string = RuleBigDataHelp.join(RuleBigDataHelp.bookDir(), [md5BookUrl, md5Key + '.txt']);
    if (value === null) {
      RuleBigDataHelp.deletePath(valuePath, true);
    } else {
      const valueFile: string = RuleBigDataHelp.createFile(valuePath);
      RuleBigDataHelp.writeText(valueFile, value);
      const bookUrlFile: string = RuleBigDataHelp.join(RuleBigDataHelp.bookDir(), [md5BookUrl, 'bookUrl.txt']);
      if (!RuleBigDataHelp.exist(bookUrlFile)) {
        RuleBigDataHelp.writeText(bookUrlFile, bookUrl);
      }
    }
  }

  static getBookVariable(bookUrl: string, key: string | null): string | null {
    const md5BookUrl: string = md5Encode(bookUrl);
    const md5Key: string = md5Encode(key === null ? '' : key);
    const path: string = RuleBigDataHelp.join(RuleBigDataHelp.bookDir(), [md5BookUrl, md5Key + '.txt']);
    if (RuleBigDataHelp.exist(path)) {
      return RuleBigDataHelp.readText(path);
    }
    return null;
  }

  static hasBookVariable(bookUrl: string, key: string): boolean {
    const md5BookUrl: string = md5Encode(bookUrl);
    const md5Key: string = md5Encode(key);
    const path: string = RuleBigDataHelp.join(RuleBigDataHelp.bookDir(), [md5BookUrl, md5Key + '.txt']);
    return RuleBigDataHelp.exist(path);
  }

  static putChapterVariable(bookUrl: string, chapterUrl: string, key: string, value: string | null): void {
    const md5BookUrl: string = md5Encode(bookUrl);
    const md5ChapterUrl: string = md5Encode(chapterUrl);
    const md5Key: string = md5Encode(key);
    const valuePath: string = RuleBigDataHelp.join(RuleBigDataHelp.bookDir(),
      [md5BookUrl, md5ChapterUrl, md5Key + '.txt']);
    if (value === null) {
      RuleBigDataHelp.deletePath(valuePath, false);
    } else {
      const valueFile: string = RuleBigDataHelp.createFile(valuePath);
      RuleBigDataHelp.writeText(valueFile, value);
      const bookUrlFile: string = RuleBigDataHelp.join(RuleBigDataHelp.bookDir(), [md5BookUrl, 'bookUrl.txt']);
      if (!RuleBigDataHelp.exist(bookUrlFile)) {
        RuleBigDataHelp.writeText(bookUrlFile, bookUrl);
      }
    }
  }

  static getChapterVariable(bookUrl: string, chapterUrl: string, key: string): string | null {
    const md5BookUrl: string = md5Encode(bookUrl);
    const md5ChapterUrl: string = md5Encode(chapterUrl);
    const md5Key: string = md5Encode(key);
    const path: string = RuleBigDataHelp.join(RuleBigDataHelp.bookDir(),
      [md5BookUrl, md5ChapterUrl, md5Key + '.txt']);
    if (RuleBigDataHelp.exist(path)) {
      return RuleBigDataHelp.readText(path);
    }
    return null;
  }

  static putRssVariable(origin: string, link: string, key: string, value: string | null): void {
    const md5Origin: string = md5Encode(origin);
    const md5Link: string = md5Encode(link);
    const md5Key: string = md5Encode(key);
    const filePath: string = RuleBigDataHelp.join(RuleBigDataHelp.rssDir(),
      [md5Origin, md5Link, md5Key + '.txt']);
    if (value === null) {
      RuleBigDataHelp.deletePath(filePath, false);
    } else {
      const valueFile: string = RuleBigDataHelp.createFile(filePath);
      RuleBigDataHelp.writeText(valueFile, value);
      const originFile: string = RuleBigDataHelp.join(RuleBigDataHelp.rssDir(), [md5Origin, 'origin.txt']);
      if (!RuleBigDataHelp.exist(originFile)) {
        RuleBigDataHelp.writeText(originFile, origin);
      }
      const linkOriginFile: string = RuleBigDataHelp.join(RuleBigDataHelp.rssDir(),
        [md5Origin, md5Link, 'origin.txt']);
      if (!RuleBigDataHelp.exist(linkOriginFile)) {
        RuleBigDataHelp.writeText(linkOriginFile, link);
      }
    }
  }

  static getRssVariable(origin: string, link: string, key: string): string | null {
    const md5Origin: string = md5Encode(origin);
    const md5Link: string = md5Encode(link);
    const md5Key: string = md5Encode(key);
    const path: string = RuleBigDataHelp.join(RuleBigDataHelp.rssDir(),
      [md5Origin, md5Link, md5Key + '.txt']);
    if (RuleBigDataHelp.exist(path)) {
      return RuleBigDataHelp.readText(path);
    }
    return null;
  }
}
