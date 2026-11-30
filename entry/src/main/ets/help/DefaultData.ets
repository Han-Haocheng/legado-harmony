/**
 * DefaultData —— 上游 help/DefaultData.kt（158 行）里 readConfigs 这一份的落地。
 *
 * 上游从 assets/defaultData/readConfig.json 反序列化出 6 份预设（1 份默认「微信读书」+ 预设1..预设5）。
 * 产品侧没有 Android assets 通道（rawfile 里也没有这份 json），因此按 JSON 逐字段在此重建；
 * 未在 JSON 出现的字段一律保持 ReadBookConfig 的构造默认值——与 GSON 缺字段走默认值的语义一致。
 *
 * 已知字段差异：JSON 里的 tipColor 在产品 ReadBookConfig 中没有对应字段（产品把它拆成
 * tipHeaderColor/tipFooterColor 等），这里不写；需要配色时由渲染侧按主题算。
 */
import { ReadBookConfig } from './config/ReadBookConfig';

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
}
