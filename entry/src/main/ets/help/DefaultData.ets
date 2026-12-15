/**
 * DefaultData —— 上游 help/DefaultData.kt（158 行）里 readConfigs / txtTocRules / dictRules 三份的落地，
 * 外加词典型的默认数据版本门控（上游 help/config/LocalConfig.kt 的 needUpDictRule / markDictRuleUpToDate）。
 *
 * 上游从 assets/defaultData/readConfig.json 反序列化出 6 份预设（1 份默认「微信读书」+ 预设1..预设5）。
 * 产品侧没有 Android assets 通道（rawfile 里也没有这份 json），因此按 JSON 逐字段在此重建；
 * 未在 JSON 出现的字段一律保持 ReadBookConfig 的构造默认值——与 GSON 缺字段走默认值的语义一致。
 *
 * 已知字段差异：JSON 里的 tipColor 在产品 ReadBookConfig 中没有对应字段（产品把它拆成
 * tipHeaderColor/tipFooterColor 等），这里不写；需要配色时由渲染侧按主题算。
 */
import { ReadBookConfig } from './config/ReadBookConfig';
import { TxtTocRule } from '../data/entities/TxtTocRule';
import { DictRule } from '../data/entities/DictRule';
import { DictRuleDao } from '../data/dao/DictRuleDao';
import { AppConfigStore } from './config/AppConfigStore';
import { compatDsInt } from './config/ConfigPrefs';
import { AppDatabase } from '../data/AppDatabase';
import { DictRuleDaoImpl } from '../data/DictRuleDaoImpl';
import { TxtTocRuleDao } from '../data/dao/TxtTocRuleDao';
import { TxtTocRuleDaoImpl } from '../data/TxtTocRuleDaoImpl';
import { Logger } from '../utils/AppLog';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

/** 上游 obsoleteDictRules: Map<String, String> 的一条（本端不用 Map 字面量，见 DefaultData 里说明） */
class ObsoleteDictRule {
  readonly name: string;
  readonly urlRule: string;

  constructor(name: string, urlRule: string) {
    this.name = name;
    this.urlRule = urlRule;
  }
}

export class DefaultData {
  /** 上游 val readConfigs: List<ReadBookConfig.Config> by lazy { ... } —— 6 份预设（默认 + 预设1..5） */
  static readConfigs(): ReadBookConfig[] {
    return [
      DefaultData.wechatReading(),
      DefaultData.preset1(),
      DefaultData.preset2(),
      DefaultData.preset3(),
      DefaultData.preset4(),
      DefaultData.preset5()
    ];
  }

  /** JSON[0]「微信读书」：全字段版（含页边距、页眉页脚、字号与行距） */
  private static wechatReading(): ReadBookConfig {
    const c: ReadBookConfig = new ReadBookConfig();
    c.name = '微信读书';
    c.bgStr = '#ffc0edc6';
    c.bgStrEInk = '#FFFFFF';
    c.bgStrNight = '#000000';
    c.bgType = 0;
    c.bgTypeEInk = 0;
    c.bgTypeNight = 0;
    c.darkStatusIcon = true;
    c.darkStatusIconEInk = true;
    c.darkStatusIconNight = false;
    c.footerMode = 0;
    c.footerPaddingBottom = 10;
    c.footerPaddingLeft = 13;
    c.footerPaddingRight = 17;
    c.footerPaddingTop = 0;
    c.headerMode = 0;
    c.headerPaddingBottom = 0;
    c.headerPaddingLeft = 19;
    c.headerPaddingRight = 16;
    c.headerPaddingTop = 10;
    c.letterSpacing = 0;
    c.lineSpacingExtra = 10;
    c.paddingBottom = 4;
    c.paddingLeft = 22;
    c.paddingRight = 22;
    c.paddingTop = 5;
    c.paragraphIndent = '　　';
    c.paragraphSpacing = 6;
    c.showFooterLine = true;
    c.showHeaderLine = true;
    // 上游 JSON 里 textBold = 0（不加粗）；产品 Config 的 textBold 默认值是 500（字重口径），
    // 这里按上游原值写入，字重换算归渲染侧，不在配置层改口径。
    c.textBold = 0;
    c.textColor = '#ff0b0b0b';
    c.textColorEInk = '#000000';
    c.textColorNight = '#ADADAD';
    c.textSize = 24;
    c.tipFooterLeft = 7;
    c.tipFooterMiddle = 0;
    c.tipFooterRight = 6;
    c.tipHeaderLeft = 1;
    c.tipHeaderMiddle = 0;
    c.tipHeaderRight = 2;
    c.titleBottomSpacing = 0;
    c.titleMode = 0;
    c.titleSize = 4;
    c.titleTopSpacing = 0;
    return c;
  }

  private static preset1(): ReadBookConfig {
    const c: ReadBookConfig = new ReadBookConfig();
    c.name = '预设1';
    c.bgStr = '#FFFFFF';
    c.bgStrNight = '#000000';
    c.textColor = '#000000';
    c.textColorNight = '#FFFFFF';
    c.bgType = 0;
    c.bgTypeNight = 0;
    c.darkStatusIcon = true;
    c.darkStatusIconNight = false;
    return c;
  }

  private static preset2(): ReadBookConfig {
    const c: ReadBookConfig = new ReadBookConfig();
    c.name = '预设2';
    c.bgStr = '#DDC090';
    c.bgStrNight = '#3C3F43';
    c.textColor = '#3E3422';
    c.textColorNight = '#DCDFE1';
    c.bgType = 0;
    c.bgTypeNight = 0;
    c.darkStatusIcon = true;
    c.darkStatusIconNight = false;
    return c;
  }

  private static preset3(): ReadBookConfig {
    const c: ReadBookConfig = new ReadBookConfig();
    c.name = '预设3';
    c.bgStr = '#C2D8AA';
    c.bgStrNight = '#3C3F43';
    c.textColor = '#596C44';
    c.textColorNight = '#88C16F';
    c.bgType = 0;
    c.bgTypeNight = 0;
    c.darkStatusIcon = false;
    c.darkStatusIconNight = false;
    return c;
  }

  private static preset4(): ReadBookConfig {
    const c: ReadBookConfig = new ReadBookConfig();
    c.name = '预设4';
    c.bgStr = '#DBB8E2';
    c.bgStrNight = '#3C3F43';
    c.textColor = '#68516C';
    c.textColorNight = '#F6AEAE';
    c.bgType = 0;
    c.bgTypeNight = 0;
    c.darkStatusIcon = false;
    c.darkStatusIconNight = false;
    return c;
  }

  /**
   * 上游 DefaultData.kt: val txtTocRules: List<TxtTocRule> by lazy { assets/defaultData/txtTocRule.json }
   * —— 27 条内置 TXT 目录规则（12 条默认启用），逐条按 JSON 原值重建：id/name/chapterRule/volumeRule/example/serialNumber/enable。
   * 产品无 Android assets 通道（rawfile 里也没有这份 json），因此按 JSON 逐字段在此重建；
   * 正则字符串原样保留（Java 方言），编译/归一化由 service/TxtFileAdapter.normalizeRule 负责。
   */
  static txtTocRules(): TxtTocRule[] {
    return [
      new TxtTocRule(
        -1,
        '目录(去空白)',
        '(?<=[　\\s])(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和]))).{0,30}$',
        '第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:卷|集(?![合和]))',
        '第一章 假装第一章前面有空白但我不要',
        0,
        true
      ),
      new TxtTocRule(
        -2,
        '目录',
        '^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和])|部(?![分赛游])|篇(?!张))).{0,30}$',
        '第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:卷|集(?![合和]))',
        '第一章 标准的粤语就是这样',
        1,
        true
      ),
      new TxtTocRule(
        -3,
        '目录(匹配简介)',
        '(?<=[　\\s])(?:(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和])|部(?![分赛游])|回(?![合来事去])|场(?![和合比电是])|篇(?!张))).{0,30}$',
        '第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:卷|集(?![合和]))',
        '简介 老夫诸葛村夫',
        2,
        false
      ),
      new TxtTocRule(
        -4,
        '目录(古典、轻小说备用)',
        '^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和])|部(?![分赛游])|回(?![合来事去])|场(?![和合比电是])|话|篇(?!张))).{0,30}$',
        '第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:卷|集(?![合和]))',
        '第一章 比上面只多了回和话',
        3,
        false
      ),
      new TxtTocRule(
        -5,
        '数字(纯数字标题)',
        '(?<=[　\\s])\\d+\\.?[ 　\\t]{0,4}$',
        '',
        '12',
        4,
        false
      ),
      new TxtTocRule(
        -6,
        '大写数字(纯数字标题)',
        '(?<=[　\\s])[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,12}[ 　\\t]{0,4}$',
        '',
        '一百七十',
        5,
        false
      ),
      new TxtTocRule(
        -7,
        '数字混合(纯数字标题)',
        '(?<=[　\\s])[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟\\d]{1,12}[ 　\\t]{0,4}$',
        '',
        '12\n一百七十',
        6,
        false
      ),
      new TxtTocRule(
        -8,
        '数字 可选分隔符 标题名称',
        '^[ 　\\t]{0,4}\\d{1,5}[:：,.， 、_—\\-]?.{1,30}$',
        '',
        '1、这个就是标题\n02美好的明天',
        7,
        true
      ),
      new TxtTocRule(
        -9,
        '大写数字 分隔符 标题名称',
        '^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章?)[ 、_—\\-].{1,30}$',
        '',
        '一、只有前面的数字有差别\n二十四章 我瞎编的标题',
        8,
        true
      ),
      new TxtTocRule(
        -10,
        '数字混合 分隔符 标题名称',
        '^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章?[ 、_—\\-]|\\d{1,5}章?[:：,.， 、_—\\-]).{0,30}$',
        '',
        '1、人参公鸡\n二百二十章 boy next door',
        9,
        false
      ),
      new TxtTocRule(
        -11,
        '正文 标题/序号',
        '^[ 　\\t]{0,4}正文[ 　]{1,4}.{0,20}$',
        '',
        '正文 我奶常山赵子龙',
        10,
        true
      ),
      new TxtTocRule(
        -12,
        'Chapter/Section/Part/Episode 序号 标题',
        '^[ 　\\t]{0,4}(?:[Cc]hapter|[Ss]ection|[Pp]art|ＰＡＲＴ|[Nn][oO][.、]|[Ee]pisode|(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外)\\s{0,4}\\d{1,4}.{0,30}$',
        '',
        'Chapter 1 MyGrandmaIsNB',
        11,
        true
      ),
      new TxtTocRule(
        -13,
        'Chapter(去简介)',
        '^[ 　\\t]{0,4}(?:[Cc]hapter|[Ss]ection|[Pp]art|ＰＡＲＴ|[Nn][Oo]\\.|[Ee]pisode)\\s{0,4}\\d{1,4}.{0,30}$',
        '',
        'Chapter 1 MyGrandmaIsNB',
        12,
        false
      ),
      new TxtTocRule(
        -14,
        '特殊符号 序号 标题',
        '(?<=[\\s　])[【〔〖「『〈［\\[](?:第|[Cc]hapter)[\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,10}[章节].{0,20}$',
        '',
        '【第一章 后面的符号可以没有',
        13,
        true
      ),
      new TxtTocRule(
        -15,
        '特殊符号 标题(成对)',
        '(?<=[\\s　]{0,4})(?:[\\[〈「『〖〔《（【\\(].{1,30}[\\)】）》〕〗』」〉\\]]?|(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外)[ 　]{0,4}$',
        '',
        '『加个直角引号更专业』\n(11)我奶常山赵子聋',
        14,
        false
      ),
      new TxtTocRule(
        -16,
        '特殊符号 标题(单个)',
        '(?<=[\\s　]{0,4})(?:[☆★✦✧].{1,30}|(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外)[ 　]{0,4}$',
        '',
        '☆、晋江作者最喜欢的格式',
        15,
        true
      ),
      new TxtTocRule(
        -17,
        '章/卷 序号 标题',
        '^[ \\t　]{0,4}(?:(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|[卷章][\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8})[ 　]{0,4}.{0,30}$',
        '',
        '卷五 开源盛世',
        16,
        true
      ),
      new TxtTocRule(
        -18,
        '顶格标题',
        '^\\S.{1,20}$',
        '',
        '20字以内顶格写的都是标题',
        17,
        false
      ),
      new TxtTocRule(
        -19,
        '中文顶格标题',
        '^[一-龟]{1,20}$',
        '',
        '20字以内顶格写的中文视为标题',
        18,
        false
      ),
      new TxtTocRule(
        -20,
        '双标题(前向)',
        '(?m)(?<=[ \\t　]{0,4})第[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章.{0,30}$(?=[\\s　]{0,8}第[\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章)',
        '',
        '第一章 真正的标题\n第一章 这个不要',
        19,
        false
      ),
      new TxtTocRule(
        -21,
        '双标题(后向)',
        '(?m)(?<=[ \\t　]{0,4}第[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章.{0,30}$[\\s　]{0,8})第[\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章.{0,30}$',
        '',
        '第一章 这个标题不要\n第一章真正的标题',
        20,
        false
      ),
      new TxtTocRule(
        -22,
        '书名 括号 序号',
        '^[一-龥]{1,20}[ 　\\t]{0,4}[(（][\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}[)）][ 　\\t]{0,4}$',
        '',
        '标题后面数字有括号(12)',
        21,
        true
      ),
      new TxtTocRule(
        -23,
        '书名 序号',
        '^[一-龥]{1,20}[ 　\\t]{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}[ 　\\t]{0,4}$',
        '',
        '标题后面数字没有括号124',
        22,
        true
      ),
      new TxtTocRule(
        -24,
        '特定字符 标题 特定符号',
        '(?<=\\={3,6}).{1,40}?(?=\\=)',
        '',
        '===起这种标题干什么===',
        23,
        false
      ),
      new TxtTocRule(
        -25,
        '字数分割 分节阅读',
        '(?<=[ 　\\t]{0,4})(?:.{0,15}分[页节章段]阅读[-_ ]|第\\s{0,4}[\\d零一二两三四五六七八九十百千万]{1,6}\\s{0,4}[页节]).{0,30}$',
        '',
        '分节|分页|分段阅读\n第一页',
        24,
        true
      ),
      new TxtTocRule(
        -26,
        '通用规则',
        '(?im)^.{0,6}(?:[引楔]子|正文(?!完|结)|[引序前]言|[序终]章|扉页|[上中下][部篇卷]|卷首语|后记|尾声|番外|={2,4}|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|页[、 　]|集(?![合和])|部(?![分是门落])|篇(?!张))).{0,40}$|^.{0,6}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟a-z]{1,8}[、. 　].{0,20}$',
        '',
        '激进规则,适配更多非常用格式',
        25,
        false
      ),
      new TxtTocRule(
        -100,
        '默认分章规则',
        '',
        '',
        '兜底规则，请勿改动此内容',
        99,
        false
      )
    ];
  }

  private static preset5(): ReadBookConfig {
    const c: ReadBookConfig = new ReadBookConfig();
    c.name = '预设5';
    c.bgStr = '#ABCEE0';
    c.bgStrNight = '#3C3F43';
    c.textColor = '#3D4C54';
    c.textColorNight = '#90BFF5';
    c.bgType = 0;
    c.bgTypeNight = 0;
    c.darkStatusIcon = false;
    c.darkStatusIconNight = false;
    return c;
  }

  // =========================================================================
  // 6. 内置词典规则（上游 DefaultData.kt:111-117 dictRules / :146-157 importDefaultDictRules）
  // =========================================================================
  //
  // 上游在 APK assets 里读 defaultData/dictRules.json（GSON.fromJsonArray<DictRule>(json).getOrThrow()）；
  // 本端没有 assets 通道，改走 rawfile：entry/src/main/resources/rawfile/defaultData/dictRules.json
  // （570 字节，与上游 pin 的 blob 逐字节一致），读法与 service/web/WebApi.ets 相同：
  // context.resourceManager.getRawFileContentSync + util.TextDecoder 解码。
  //
  // 版本门控照上游 help/config/LocalConfig.kt:116-117 / :125：
  //   needUpDictRule = getInt("needUpDictRule", 0) < DICT_RULE_VERSION(=3)
  //   markDictRuleUpToDate() = markDefaultDataVersion("needUpDictRule", 3)（只在小于时写回）
  // 本端没有 LocalConfig 等价模块（LocalConfig.kt 179 行整体未移植，且它管的是本地书/漫画目录与字体），
  // 而迁移入口就在 DefaultData，所以版本常量、键与门控放在本类；存储仍走全仓统一的
  // help/config/AppConfigStore（preferences 后端，与其它设置/版本键同库）。语义与上游一致，只是分层不同。

  /** 上游 help/config/LocalConfig.kt:29 private const val DICT_RULE_VERSION = 3 */
  static readonly DICT_RULE_VERSION: number = 3;

  /** 上游 LocalConfig.kt:117 getInt("needUpDictRule", 0) 的字面键名 */
  private static readonly KEY_NEED_UP_DICT_RULE: string = 'needUpDictRule';

  /** 上游 appCtx.assets.open("defaultData/dictRules.json") 对应的 rawfile 相对路径 */
  private static readonly DICT_RULES_ASSET: string = 'defaultData/dictRules.json';

  /** 上游 dictRules 是 by lazy（进程内只读一次）；本端同义缓存 */
  private static dictRulesCache: DictRule[] | null = null;

  /**
   * 上游 obsoleteDictRules = mapOf("百度汉语" to "https://dict.baidu.com/s?wd={{key}}")
   * 只在 urlRule 与旧内置值完全一致时删，避免误删用户自建的同名规则。
   */
  private static readonly OBSOLETE_DICT_RULES: ObsoleteDictRule[] = [
    new ObsoleteDictRule('百度汉语', 'https://dict.baidu.com/s?wd={{key}}')
  ];

  /**
   * 上游 val dictRules: List<DictRule> by lazy { ... GSON.fromJsonArray<DictRule>(json).getOrThrow() }
   * 读不到/解析不出都抛错（对齐 getOrThrow 的失败语义，不做「读不到就当空表」）。
   */
  static dictRules(context: common.Context): DictRule[] {
    const cached: DictRule[] | null = DefaultData.dictRulesCache;
    if (cached !== null) {
      return cached;
    }
    const bytes: Uint8Array =
      context.resourceManager.getRawFileContentSync(DefaultData.DICT_RULES_ASSET);
    const text: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
    const rules: DictRule[] = DefaultData.parseDictRules(text);
    DefaultData.dictRulesCache = rules;
    return rules;
  }

  /**
   * 上游 GSON.fromJsonArray<DictRule>：字段缺失取实体默认值（'' / true / 0），结构不对直接抛错。
   * 解析写法照本仓已验证过的同类入口（data/entities/BookSource.ets:1087 的
   * `JSON.parse(text) as T[]` + Array.isArray 守卫），不走 any。
   */
  private static parseDictRules(text: string): DictRule[] {
    let raw: DictRule[];
    try {
      raw = JSON.parse(text) as DictRule[];
    } catch (error) {
      throw new Error('内置词典规则解析失败（defaultData/dictRules.json）: ' + (error as Error).message);
    }
    if (!Array.isArray(raw)) {
      throw new Error('内置词典规则解析失败（defaultData/dictRules.json）：顶层不是数组');
    }
    const rules: DictRule[] = [];
    for (const item of raw) {
      const rule: DictRule = new DictRule();
      rule.name = typeof item.name === 'string' ? item.name : '';
      rule.urlRule = typeof item.urlRule === 'string' ? item.urlRule : '';
      rule.showRule = typeof item.showRule === 'string' ? item.showRule : '';
      rule.enabled = typeof item.enabled === 'boolean' ? item.enabled : true;
      rule.sortNumber = typeof item.sortNumber === 'number' ? item.sortNumber : 0;
      rules.push(rule);
    }
    return rules;
  }

  /** 上游 fun importDefaultDictRules()：先清理失效的内置规则，再整批 insert（REPLACE 语义由 dao 保证） */
  static async importDefaultDictRules(dictRuleDao: DictRuleDao, context: common.Context): Promise<void> {
    for (const obsolete of DefaultData.OBSOLETE_DICT_RULES) {
      const existing: DictRule | null = await dictRuleDao.getByName(obsolete.name);
      if (existing === null) {
        continue;
      }
      if (existing.urlRule === obsolete.urlRule) {
        await dictRuleDao.deleteByName(obsolete.name);
      }
    }
    await dictRuleDao.insert(DefaultData.dictRules(context));
  }

  /** 上游 LocalConfig.needUpDictRule（getInt("needUpDictRule", 0) < DICT_RULE_VERSION） */
  static needUpDictRule(): boolean {
    return compatDsInt(AppConfigStore.preferences, DefaultData.KEY_NEED_UP_DICT_RULE, 0)
      < DefaultData.DICT_RULE_VERSION;
  }

  /** 上游 LocalConfig.markDictRuleUpToDate() = markDefaultDataVersion("needUpDictRule", 3)：只在小于时写回 */
  static markDictRuleUpToDate(): void {
    const current: number =
      compatDsInt(AppConfigStore.preferences, DefaultData.KEY_NEED_UP_DICT_RULE, 0);
    if (current < DefaultData.DICT_RULE_VERSION) {
      AppConfigStore.putInt(DefaultData.KEY_NEED_UP_DICT_RULE, DefaultData.DICT_RULE_VERSION);
    }
  }

  // =========================================================================
  // 7. 内置 TXT 目录规则（上游 DefaultData.kt:79-85 txtTocRules / :132-135 importDefaultTocRules）
  // =========================================================================
  // 上游 assets/defaultData/txtTocRule.json 的 27 条规则由 txtTocRules() 就地重建（本类 :163）；
  // 版本门控照上游 help/config/LocalConfig.kt:27 / :110-111 / :121：
  //   needUpTxtTocRule = getInt("txtTocRuleVersion", 0) < TXT_TOC_RULE_VERSION(=4)
  //   markTxtTocRuleUpToDate() = markDefaultDataVersion("txtTocRuleVersion", 4)（只在小于时写回）

  /** 上游 help/config/LocalConfig.kt:27 private const val TXT_TOC_RULE_VERSION = 4 */
  static readonly TXT_TOC_RULE_VERSION: number = 4;

  /** 上游 LocalConfig.kt:111 getInt("txtTocRuleVersion", 0) 的字面键名 */
  private static readonly KEY_TXT_TOC_RULE_VERSION: string = 'txtTocRuleVersion';

  /**
   * 上游 DefaultData.kt:132-135 importDefaultTocRules()：
   *   appDb.txtTocRuleDao.deleteDefault()
   *   appDb.txtTocRuleDao.insert(*txtTocRules.toTypedArray())
   * 本端 dao.insert 是单条签名（TxtTocRuleDao），故等价为逐条 insert（REPLACE 语义由 dao 保证）。
   */
  static async importDefaultTocRules(txtTocRuleDao: TxtTocRuleDao): Promise<void> {
    await txtTocRuleDao.deleteDefault();
    const rules: TxtTocRule[] = DefaultData.txtTocRules();
    for (let i = 0; i < rules.length; i++) {
      await txtTocRuleDao.insert(rules[i]);
    }
  }

  /** 上游 LocalConfig.needUpTxtTocRule（getInt("txtTocRuleVersion", 0) < TXT_TOC_RULE_VERSION） */
  static needUpTxtTocRule(): boolean {
    return compatDsInt(AppConfigStore.preferences, DefaultData.KEY_TXT_TOC_RULE_VERSION, 0)
      < DefaultData.TXT_TOC_RULE_VERSION;
  }

  /** 上游 LocalConfig.markTxtTocRuleUpToDate() = markDefaultDataVersion("txtTocRuleVersion", 4)：只在小于时写回 */
  static markTxtTocRuleUpToDate(): void {
    const current: number =
      compatDsInt(AppConfigStore.preferences, DefaultData.KEY_TXT_TOC_RULE_VERSION, 0);
    if (current < DefaultData.TXT_TOC_RULE_VERSION) {
      AppConfigStore.putInt(DefaultData.KEY_TXT_TOC_RULE_VERSION, DefaultData.TXT_TOC_RULE_VERSION);
    }
  }

  /**
   * 上游 DefaultData.kt:38-58 upVersion()，由 App.kt:191 在**每次冷启动**调用。
   * 门控只是两次 int 比较（needUpTxtTocRule / needUpDictRule），很轻；这里不做「进程内只跑一次」的判断，与上游一致
   * （标记只由 markTxtTocRuleUpToDate / markDictRuleUpToDate 写，且只在版本落后时写）。
   *
   * 时机约束（两条，缺一不可）：
   *   1) 必须在 AppConfigBootstrap.ready() 之后——两个门控键（txtTocRuleVersion / needUpDictRule）都读 legado_settings；
   *   2) 数据库不在组合根之前可用（产品 AppModule.init 由首页 pages/Index.ets 调用），所以这里自己保证：
   *      AppDatabase.init 自身幂等（重复启动只做比对），随后直接用 AppDatabase.getStore() 构造 TxtTocRuleDao / DictRuleDao，
   *      不依赖 AppModule.init 的先后，也不与它抢初始化（它内部同样是 AppDatabase.init）。
   */
  static async upVersion(context: common.UIAbilityContext): Promise<void> {
    if (!DefaultData.hasPendingMigration()) {
      return;
    }
    await AppDatabase.init(context);
    await DefaultData.migrate(
      DefaultData.needUpTxtTocRule(),
      async (): Promise<void> => {
        await DefaultData.importDefaultTocRules(new TxtTocRuleDaoImpl(AppDatabase.getStore()));
      },
      (): void => {
        DefaultData.markTxtTocRuleUpToDate();
      });
    await DefaultData.migrate(
      DefaultData.needUpDictRule(),
      async (): Promise<void> => {
        await DefaultData.importDefaultDictRules(
          new DictRuleDaoImpl(AppDatabase.getStore()), context);
      },
      (): void => {
        DefaultData.markDictRuleUpToDate();
      });
  }

  /**
   * 上游 DefaultData.kt:48-50 hasPendingMigration：四项任一待迁移。
   * 本端目前只实现 txtTocRule 与 dictRule 两项（httpTTS / rssSources 各自切片未落地），
   * 铺到哪项就把哪项并进来。
   */
  private static hasPendingMigration(): boolean {
    return DefaultData.needUpTxtTocRule() || DefaultData.needUpDictRule();
  }

  /**
   * 上游 DefaultData.kt:53-58 private fun migrate(needed, import, mark)：
   * runCatching(import).onSuccess { mark() }.onFailure { it.printOnDebug() }
   * —— **只有导入成功才提交标记**；失败不写、下次冷启动重试（不吞成「已完成」）。
   */
  private static async migrate(needed: boolean, importDefault: () => Promise<void>, mark: () => void): Promise<void> {
    if (!needed) {
      return;
    }
    try {
      await importDefault();
      mark();
    } catch (error) {
      Logger.error('默认数据导入失败（不写版本标记，下次冷启动重试）: ' + (error as Error).message);
    }
  }
}
