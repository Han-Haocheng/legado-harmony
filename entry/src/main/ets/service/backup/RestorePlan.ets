/**
 * 转写上游 `help/storage/Restore.kt` 的 `restore(path)`（131-416）里的「导入清单」：
 * 类别顺序、每个文件用哪种写法落库、受哪条忽略项控制、备份里有没有这个条目。
 *
 * 边界：解压 / DocumentFile / Room 事务 / AppLog / toast / DataStore 批量写 /
 * BubblePackageManager / LauncherIconHelp 未转写（见 README §3）。
 */
export class RestoreStep {
  readonly fileName: string;
  readonly category: string;
  readonly mode: string;
  /** 备份包里有没有这个条目（上游在 fileToListT / File.exists 里就地判断） */
  readonly present: boolean;

  constructor(fileName: string, category: string, mode: string, present: boolean) {
    this.fileName = fileName;
    this.category = category;
    this.mode = mode;
    this.present = present;
  }
}

export function buildRestorePlan(
  /** 已绑定 isBackup = false 的 BackupConfig.dbIsNotIgnored */
  dbIsNotIgnored: (key: string) => boolean,
  ignoreReadConfig: boolean,
  ignoreThemeConfig: boolean,
  ignoreCoverConfig: boolean,
  presentFiles: Set<string>,
): RestoreStep[] {
  const steps: RestoreStep[] = [];
  const add = (fileName: string, category: string, mode: string): void => {
    steps.push(new RestoreStep(fileName, category, mode, presentFiles.has(fileName)));
  };

  add('bookshelf.json', 'bookshelf', 'bookPlan');
  // 书签与划线/想法笔记（book_marks）视为一体，统一受既有 bookmark 忽略项控制
  if (dbIsNotIgnored('bookmark')) {
    add('bookmark.json', 'bookmark', 'insert');
    add('bookMarking.json', 'bookmark', 'insert');
  }
  if (dbIsNotIgnored('bookGroup')) {
    add('bookGroup.json', 'bookGroup', 'replaceAll');
  }
  if (dbIsNotIgnored('bookSource')) {
    add('bookSource.json', 'bookSource', 'insert');
  }
  if (dbIsNotIgnored('rssSource')) {
    add('rssSources.json', 'rssSource', 'insert');
  }
  if (dbIsNotIgnored('rssStar')) {
    add('rssStar.json', 'rssStar', 'insert');
  }
  if (dbIsNotIgnored('replaceRule')) {
    add('replaceRule.json', 'replaceRule', 'insert');
  }
  if (dbIsNotIgnored('searchHistory')) {
    add('searchHistory.json', 'searchHistory', 'insert');
  }
  if (dbIsNotIgnored('sourceSub')) {
    add('sourceSub.json', 'sourceSub', 'insert');
  }
  if (dbIsNotIgnored('txtTocRule')) {
    add('txtTocRule.json', 'txtTocRule', 'insert');
  }
  if (dbIsNotIgnored('httpTTS')) {
    add('httpTTS.json', 'httpTTS', 'httpTts');
    add('httpTtsVoices.json', 'httpTTS', 'httpTts');
  }
  if (dbIsNotIgnored('dictRule')) {
    add('dictRule.json', 'dictRule', 'insert');
  }
  if (dbIsNotIgnored('keyboardAssists')) {
    add('keyboardAssists.json', 'keyboardAssists', 'insert');
  }
  if (dbIsNotIgnored('homepageModules')) {
    add('homepageModules.json', 'homepageModules', 'replaceAll');
  }
  if (dbIsNotIgnored('homepageCustomSets')) {
    add('homepageCustomSets.json', 'homepageCustomSets', 'replaceAll');
  }
  if (dbIsNotIgnored('highlightRule')) {
    add('highlightRule.json', 'highlightRule', 'replaceAll');
  }
  if (dbIsNotIgnored('highlightTagRule')) {
    add('highlightTagRule.json', 'highlightTagRule', 'replaceAll');
  }
  if (dbIsNotIgnored('tagGroupRule')) {
    add('tagGroupRule.json', 'tagGroupRule', 'replaceAll');
  }
  if (dbIsNotIgnored('readRecord')) {
    add('readRecord.json', 'readRecord', 'readRecord');
    add('readRecordDetail.json', 'readRecord', 'readRecord');
    add('readRecordSession.json', 'readRecord', 'readRecord');
  }
  if (dbIsNotIgnored('server')) {
    add('servers.json', 'server', 'serverEncrypted');
  }
  add('directLinkUploadRule.json', 'directLink', 'cacheText');
  // 恢复主题配置
  if (!ignoreThemeConfig) {
    add('themeConfig.json', 'themeConfig', 'fileCopy');
  }
  if (!ignoreCoverConfig) {
    add('coverRule.json', 'coverConfig', 'fileCopy');
  }
  if (!ignoreReadConfig) {
    add('readConfig.json', 'readConfig', 'fileCopy');
    add('shareReadConfig.json', 'readConfig', 'fileCopy');
  }
  // 新版备份是整棵 bubblePackages/ 目录，旧版是 bubblePackages.zip；先目录后旧包
  add('bubblePackages', 'bubblePackages', 'bubbleTree');
  add('bubblePackages.zip', 'bubblePackages', 'bubbleLegacyZip');
  add('config.xml', 'config.xml', 'configXml');
  return steps;
}
