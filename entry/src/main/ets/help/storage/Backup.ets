/**
 * 转写上游 `help/storage/Backup.kt` 的 `backup()`（152-367）里「写包清单」部分：
 * 哪些文件、按什么顺序、受哪条忽略项控制。分支顺序即 ZIP 内条目顺序。
 *
 * 边界：writeListToJson / writeText / zip / copyBackup / GSON / AES / WebDAV 未转写（见 README §3）。
 */
export class BackupStep {
  readonly fileName: string;
  readonly category: string;
  readonly writer: string;

  constructor(fileName: string, category: string, writer: string) {
    this.fileName = fileName;
    this.category = category;
    this.writer = writer;
  }
}

export class BackupPlan {
  readonly steps: BackupStep[];
  /** 上游 `appDb.bookDao.all.filterNot { backupIgnoreLocalBook && it.isLocal }` */
  readonly filterLocalBooks: boolean;

  constructor(steps: BackupStep[], filterLocalBooks: boolean) {
    this.steps = steps;
    this.filterLocalBooks = filterLocalBooks;
  }
}

/** 上游 `backupFileNames` 里跨模块的四个文件名常量（值逐字一致） */
export class BackupFileNames {
  static readonly DIRECT_LINK_RULE: string = 'directLinkUploadRule.json';
  static readonly READ_CONFIG: string = 'readConfig.json';
  static readonly SHARE_READ_CONFIG: string = 'shareReadConfig.json';
  static readonly THEME_CONFIG: string = 'themeConfig.json';
  static readonly COVER_RULE: string = 'coverRule.json';
  static readonly CONFIG_XML: string = 'config.xml';
  static readonly BUBBLE_PACKAGES_DIR: string = 'bubblePackages';
}

export function buildBackupPlan(
  /** 已绑定 isBackup = true 的 BackupConfig.dbIsNotIgnored */
  dbIsNotIgnored: (key: string) => boolean,
  backupIgnoreReadConfig: boolean,
  backupIgnoreThemeConfig: boolean,
  backupIgnoreCoverConfig: boolean,
  backupIgnoreLocalBook: boolean,
  hasDirectLinkConfig: boolean,
  hasCoverConfig: boolean,
  hasBubblePackages: boolean,
): BackupPlan {
  const steps: BackupStep[] = [];
  // 书架不受 dbIsNotIgnored 控制：上游无条件写，只按 backupIgnoreLocalBook 过滤本地书
  steps.push(new BackupStep('bookshelf.json', 'bookshelf', 'list'));
  // 书签与划线/想法笔记（book_marks）视为一体，统一受既有 bookmark 忽略项控制
  if (dbIsNotIgnored('bookmark')) {
    steps.push(new BackupStep('bookmark.json', 'bookmark', 'list'));
    steps.push(new BackupStep('bookMarking.json', 'bookmark', 'list'));
  }
  if (dbIsNotIgnored('bookGroup')) {
    steps.push(new BackupStep('bookGroup.json', 'bookGroup', 'list'));
  }
  if (dbIsNotIgnored('bookSource')) {
    steps.push(new BackupStep('bookSource.json', 'bookSource', 'list'));
  }
  if (dbIsNotIgnored('rssSource')) {
    steps.push(new BackupStep('rssSources.json', 'rssSource', 'list'));
  }
  if (dbIsNotIgnored('rssStar')) {
    steps.push(new BackupStep('rssStar.json', 'rssStar', 'list'));
  }
  if (dbIsNotIgnored('replaceRule')) {
    steps.push(new BackupStep('replaceRule.json', 'replaceRule', 'list'));
  }
  if (dbIsNotIgnored('readRecord')) {
    steps.push(new BackupStep('readRecord.json', 'readRecord', 'list'));
    steps.push(new BackupStep('readRecordDetail.json', 'readRecord', 'list'));
    steps.push(new BackupStep('readRecordSession.json', 'readRecord', 'list'));
  }
  if (dbIsNotIgnored('searchHistory')) {
    steps.push(new BackupStep('searchHistory.json', 'searchHistory', 'list'));
  }
  if (dbIsNotIgnored('sourceSub')) {
    steps.push(new BackupStep('sourceSub.json', 'sourceSub', 'list'));
  }
  if (dbIsNotIgnored('txtTocRule')) {
    steps.push(new BackupStep('txtTocRule.json', 'txtTocRule', 'list'));
  }
  if (dbIsNotIgnored('httpTTS')) {
    steps.push(new BackupStep('httpTTS.json', 'httpTTS', 'list'));
    // 空数组也要写出，用来区分旧备份未保存音色与确实没有音色。
    steps.push(new BackupStep('httpTtsVoices.json', 'httpTTS', 'text'));
  }
  if (dbIsNotIgnored('keyboardAssists')) {
    steps.push(new BackupStep('keyboardAssists.json', 'keyboardAssists', 'list'));
  }
  if (dbIsNotIgnored('dictRule')) {
    steps.push(new BackupStep('dictRule.json', 'dictRule', 'list'));
  }
  if (dbIsNotIgnored('homepageModules')) {
    steps.push(new BackupStep('homepageModules.json', 'homepageModules', 'list'));
  }
  if (dbIsNotIgnored('homepageCustomSets')) {
    steps.push(new BackupStep('homepageCustomSets.json', 'homepageCustomSets', 'list'));
  }
  if (dbIsNotIgnored('highlightRule')) {
    steps.push(new BackupStep('highlightRule.json', 'highlightRule', 'list'));
  }
  if (dbIsNotIgnored('highlightTagRule')) {
    steps.push(new BackupStep('highlightTagRule.json', 'highlightTagRule', 'list'));
  }
  if (dbIsNotIgnored('tagGroupRule')) {
    steps.push(new BackupStep('tagGroupRule.json', 'tagGroupRule', 'list'));
  }
  if (dbIsNotIgnored('server')) {
    steps.push(new BackupStep('servers.json', 'server', 'encryptedText'));
  }
  if (!backupIgnoreReadConfig) {
    steps.push(new BackupStep(BackupFileNames.READ_CONFIG, 'readConfig', 'text'));
    steps.push(new BackupStep(BackupFileNames.SHARE_READ_CONFIG, 'readConfig', 'text'));
  }
  if (!backupIgnoreThemeConfig) {
    steps.push(new BackupStep(BackupFileNames.THEME_CONFIG, 'themeConfig', 'text'));
  }
  if (hasDirectLinkConfig) {
    steps.push(new BackupStep(BackupFileNames.DIRECT_LINK_RULE, 'directLink', 'text'));
  }
  if (!backupIgnoreCoverConfig && hasCoverConfig) {
    steps.push(new BackupStep(BackupFileNames.COVER_RULE, 'coverConfig', 'text'));
  }
  steps.push(new BackupStep(BackupFileNames.CONFIG_XML, 'config.xml', 'xml'));
  if (hasBubblePackages) {
    steps.push(new BackupStep(BackupFileNames.BUBBLE_PACKAGES_DIR, 'bubblePackages', 'dir'));
  }
  return new BackupPlan(steps, backupIgnoreLocalBook);
}
