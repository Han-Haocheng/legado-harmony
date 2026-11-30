import { HighlightRule } from '../entities/HighlightRule';

/**
 * 阅读页「高亮规则 → 预设规则」清单。上游：`app/src/main/java/io/legado/app/data/repository/HighlightRulePresets.kt`（124 行）。
 *
 * 1:1：12 条预设的 id / name / pattern / sampleText / targetScope / enabled 与上游逐条一致；
 * 样式统一为同一个半透明底纹 PRESET_BG_COLOR（上游注释：预设是起点，不预设一堆颜色组合）。
 * id 与 `HighlightRuleRepository.createDefaultRules` 一致——已存在的同 id 规则标「已有」并默认不勾选，
 * 只补缺失项、不覆盖用户改过的样式（该判定在 UI 侧，本文件只提供清单）。
 *
 * 两处与上游形态不同，但数据面等价：
 *  1. 上游 `object HighlightRulePresets { val rules }` → 本端静态只读数组（首次访问构造）；
 *  2. 上游 `HighlightRule(id=…, bgColor=…)` 具名构造 → 本端实体没有构造函数，用 rule() 逐字段赋值。
 */
const PRESET_BG_COLOR: number = 872399111;

export class HighlightRulePresets {
  private static cached: HighlightRule[] | null = null;

  /** 上游 val rules: List<HighlightRule> */
  static rules(): HighlightRule[] {
    if (HighlightRulePresets.cached === null) {
      HighlightRulePresets.cached = [
    HighlightRulePresets.rule(
      'dialog_default', '对话高亮',
      "“[^“”]{1,500}”|\"[^\"\\n]{1,500}\"|「[^「」]{1,500}」|『[^『』]{1,500}』",
      "她轻声说：“今晚就出发。”",
      0, true
    ),
    HighlightRulePresets.rule(
      'book_title_default', '书名号高亮',
      "《[^》\\n]{1,120}》",
      "最近在重读《百年孤独》，节奏依然很稳。",
      0, true
    ),
    HighlightRulePresets.rule(
      'bracket_note_default', '括号标注高亮',
      "（[^（）\\n]{1,120}）|\\([^()\\n]{1,120}\\)|【[^】\\n]{1,120}】|\\[[^\\]\\n]{1,120}]",
      "他停了一下（像是忽然想起了什么）。",
      0, true
    ),
    HighlightRulePresets.rule(
      'title_emphasis_default', '标题强调',
      "(?m)^[ \\t　]{0,2}(?:第[0-9零〇一二两三四五六七八九十百千万IVXLCDMivxlcdm]{1,12}[章节卷回部篇集幕]|序章|楔子|引子|终章|尾声|后记|番外)[^\\n]{0,200}$",
      "第一章 雨夜来客",
      1, true
    ),
    HighlightRulePresets.rule(
      'thought_default', '心理活动',
      "（[^）\\n]{0,40}(?:心想|暗道|心道|想到|寻思着|琢磨|嘀咕)[^）\\n]{0,40}）",
      "她心中一紧（暗道不对，这里一定有问题）。",
      0, false
    ),
    HighlightRulePresets.rule(
      'narrator_default', '旁白说明',
      "(?m)^[ \\t　]{0,2}(?:(?:未完待续|待续|下文再表)[。…！!]{0,2}|(?:按|注)[:：][^\\n]{0,40})[ \\t　]*$|（(?:注|旁白|作者有话说)[:：][^）\\n]{0,40}）",
      "（注：此处时间线与前文同步）",
      0, false
    ),
    HighlightRulePresets.rule(
      'emphasis_default', '重点强调',
      "\\*\\*[^\\n*_]{1,40}\\*\\*|__[^\\n*_]{1,40}__|(?:!{3,}|！{2,}|！？|？！|\\?!|!\\?)[^\\n]{0,20}",
      "**这是重点内容**，需要特别注意。",
      0, false
    ),
    HighlightRulePresets.rule(
      'poetry_default', '诗词引用',
      "(?m)^[ \\t　]*(?!(?:第[零〇一二两三四五六七八九十百千万0-9]{1,12}[章节卷回部篇集幕]|序章|楔子|引子|终章|尾声|后记|番外))(?:[\\p{IsHan}]{5}|[\\p{IsHan}]{7})[，。！？；]?[ \\t　]*$",
      "床前明月光，\n疑是地上霜。",
      0, false
    ),
    HighlightRulePresets.rule(
      'ellipsis_default', '省略停顿',
      "…{2,}|\\.{3,}|—{2,}|-{3,}",
      "他沉默了很久……最后还是点了头。",
      0, false
    ),
    HighlightRulePresets.rule(
      'number_default', '数字金额',
      "[¥￥][ \\t]?\\d+(?:\\.\\d+)?(?:元|块|万|千|百|亿)?|\\d+(?:\\.\\d+)?(?:元|块|万|千|百|亿|%|％)|[零〇一二两三四五六七八九十百千万亿]+(?:元|块|万|千|百|亿)",
      "原价100元，现在只要50元。",
      0, false
    ),
    HighlightRulePresets.rule(
      'english_default', '英文单词',
      "\\b[A-Za-z]{2,}[A-Za-z0-9'-]*\\b",
      "Hello World，你好世界。",
      0, false
    ),
    HighlightRulePresets.rule(
      'date_time_default', '时间日期',
      "(?:\\d{2,4}年(?:0?[1-9]|1[0-2])月(?:(?:0?[1-9]|[12]\\d|3[01])[日号]?)?|[零〇一二三四五六七八九十]{2,4}年(?:十一|十二|正|[一二三四五六七八九十冬腊])月(?:(?:初[一二三四五六七八九十]|十[一二三四五六七八九]?|二十[一二三四五六七八九]?|三十|廿[一二三四五六七八九]?|卅|[一二三四五六七八九])[日号]?)?)(?![0-9零〇一二三四五六七八九十初廿卅日号])|(?<!\\d)(?:[01]?\\d|2[0-3]):[0-5]\\d(?!\\d)|(?<!\\d)(?:[01]?\\d|2[0-3])点(?:[0-5]?\\d分?)?(?!\\d)",
      "2024年8月12日，上午10:30出发。",
      0, false
    )
      ];
    }
    return HighlightRulePresets.cached;
  }

  private static rule(id: string, name: string, pattern: string, sampleText: string,
                      targetScope: number, enabled: boolean): HighlightRule {
    const rule = new HighlightRule();
    rule.id = id;
    rule.name = name;
    rule.pattern = pattern;
    rule.sampleText = sampleText;
    rule.targetScope = targetScope;
    rule.enabled = enabled;
    rule.bgColor = PRESET_BG_COLOR;
    return rule;
  }
}
