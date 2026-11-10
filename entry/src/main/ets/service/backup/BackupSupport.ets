/**
 * 适配层的「计划步骤 → 本端能不能做」判定，以及未支持类别的清单。
 *
 * BackupPlan / RestorePlan（上游 31 / 32 步）列的是上游全部类别；鸿蒙端只有 8 张表
 * （books / chapters / bookmarks / book_markings / book_groups / replace_rules /
 * txt_toc_rules / book_sources），其余类别由 help/storage/Backup.ets（导出）与 service/BackupService.ets（导入）在处理计划时逐个跳过，
 * 并在这里取原因文本，记进 BackupExportResult.unsupportedFiles /
 * AndroidBackupData.unsupportedFiles。这样「少写了哪几个文件、为什么」是可见的，
 * 而不是静默少文件。
 *
 * 清单最初搬自「备份导出」集成前的 UNSUPPORTED 表（25 项）；接入划线笔记
 * （book_markings 表）与书源（book_sources 表）后，bookMarking.json / bookSource.json 的导出与
 * 导入都已支持，先后从清单移出，另补 bubblePackages.zip（上游旧版备份的段评气泡包，恢复侧会识别、
 * 导出侧不会写），现余 24 项。
 */
export class UnsupportedCategory {
  /** 上游包里的文件名 / 目录名 */
  readonly fileName: string;
  /** 鸿蒙端没有它的原因 */
  readonly reason: string;

  constructor(fileName: string, reason: string) {
    this.fileName = fileName;
    this.reason = reason;
  }
}

export class BackupSupport {
  private static reasons: Map<string, string> | null = null;

  /** 取某个未支持类别的完整说明 */
  static unsupported(fileName: string): UnsupportedCategory {
    return new UnsupportedCategory(fileName, BackupSupport.reasonOf(fileName));
  }

  static reasonOf(fileName: string): string {
    const reason: string | undefined = BackupSupport.reasonMap().get(fileName);
    return reason === undefined ? '鸿蒙端未接入该类别' : reason;
  }

  private static reasonMap(): Map<string, string> {
    if (BackupSupport.reasons !== null) {
      return BackupSupport.reasons;
    }
    const map: Map<string, string> = new Map<string, string>();
    map.set('rssSources.json', 'RSS 源，鸿蒙端未接入 RSS');
    map.set('rssStar.json', 'RSS 收藏，鸿蒙端未接入 RSS');
    map.set('readRecord.json', '阅读记录汇总（上游 readRecord 表），鸿蒙端只有 books.read_time 累计时长');
    map.set('readRecordDetail.json', '阅读记录明细，鸿蒙端无会话表');
    map.set('readRecordSession.json', '阅读会话，鸿蒙端无会话表');
    map.set('searchHistory.json', '搜索历史，鸿蒙端未持久化搜索词');
    map.set('sourceSub.json', '书源订阅，鸿蒙端无书源订阅');
    map.set('httpTTS.json', '朗读引擎，鸿蒙端未接入 HTTP TTS');
    map.set('httpTtsVoices.json', '朗读音色，鸿蒙端未接入 HTTP TTS');
    map.set('keyboardAssists.json', '键盘辅助，鸿蒙端无该功能');
    map.set('dictRule.json', '字典规则，鸿蒙端未接入查词');
    map.set('homepageModules.json', '首页模块，鸿蒙端无首页模块表');
    map.set('homepageCustomSets.json', '首页自定义合集，鸿蒙端无该表');
    map.set('highlightRule.json',
      '高亮规则表；鸿蒙端高亮规则内嵌在 ReadBookConfig.highlightRules，随 readConfig.json 走');
    map.set('highlightTagRule.json', '高亮标签规则，鸿蒙端无该表');
    map.set('tagGroupRule.json', '标签分组规则，鸿蒙端无该表');
    map.set('servers.json', 'Web 服务配置，鸿蒙端无内置 Web 服务');
    map.set('directLinkUploadRule.json', '直链上传规则，鸿蒙端无直链上传');
    map.set('shareReadConfig.json', '共享排版，鸿蒙端只有一份 ReadBookConfig');
    map.set('themeConfig.json', '主题配置，鸿蒙端无主题包存储');
    map.set('coverRule.json', '封面生成规则，鸿蒙端无封面规则');
    map.set('config.xml',
      '应用偏好 XML；鸿蒙端除 ReadBookConfig 外没有独立偏好项（AppConfigStoreDaoImpl 的旧键都是 ReadBookConfig 镜像）');
    map.set('bubblePackages', '段评气泡包，鸿蒙端无段评');
    map.set('bubblePackages.zip', '段评气泡包（旧版单 zip），鸿蒙端无段评');
    BackupSupport.reasons = map;
    return map;
  }
}
