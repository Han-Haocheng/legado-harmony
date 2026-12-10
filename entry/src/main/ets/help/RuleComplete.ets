/**
 * 上游：app/src/main/java/io/legado/app/help/RuleComplete.kt（89 行，object RuleComplete）
 *
 * 1:1 说明：
 *   - 对象 → 静态成员类；`autoComplete(rules: String?, preRule: String?, type: Int): String?` 参数名/顺序/默认值一致。
 *   - Kotlin 的命名分组替换串 `"@text\${seq}"` → JS 的 `'@text$<seq>'`（语义相同的命名分组引用）。
 *   - 上游 `rules.split(Regex("##|,\\{"), 2)` 的 **limit=2 截断**照抄：第二个分隔符之后的内容会被丢弃，
 *     这是上游既有行为（不是本端 bug），golden 已覆盖。
 *   - 正则字面量与分组一一对应（needComplete / notComplete / fixImgInfo / isXpath）。
 */
export class RuleComplete {
    /** 需要补全（上游 needComplete）：取值后缀前后的分隔位置，命名分组 seq。 */
    private static readonly NEED_COMPLETE: RegExp = new RegExp(
        '(?<!(@|/|^|[|%&]{2})(attr|text|ownText|textNodes|href|content|html|alt|all|value|src)(\\(\\))?)(?<seq>&&|%%|\\|{2}|$)',
        'g');

    /** 不能补全（上游 notComplete）：JS / JSON / 模板 / 复杂规则。 */
    private static readonly NOT_COMPLETE: RegExp = new RegExp('^:|^##|\\{\\{|@js:|<js>|@Json:|\\$\\.');

    /** 修正从图片获取信息（上游 fixImgInfo），命名分组 at / seq。 */
    private static readonly FIX_IMG_INFO: RegExp = new RegExp(
        '(?<=(^|tag\\.|[+/@>~| &]))img(?<at>(\\[@?.+\\]|\\.[-\\w]+)?)[@/]+text(\\(\\))?(?<seq>&&|%%|\\|{2}|$)',
        'g');

    private static readonly IS_XPATH: RegExp = new RegExp('^//|^@Xpath:');

    /** 上游 rules.split(Regex("##|,\\{"), 2) 里的那个分隔正则。 */
    private static readonly SPLIT_TAIL: RegExp = new RegExp('##|,\\{');

    /**
     * 对简单规则进行补全，简化部分书源规则的编写；对 JSOUP/XPath/CSS 规则生效。
     *
     * @param rules 需要补全的规则
     * @param preRule 预处理规则或列表规则
     * @param type 补全结果的类型：1 文字（默认）、2 链接、3 图片
     * @return 补全后的规则 或 原规则
     */
    static autoComplete(rules: string | null, preRule: string | null = null, type: number = 1): string | null {
        if (rules === null || rules.length === 0 || RuleComplete.NOT_COMPLETE.test(rules)
            || (preRule !== null && RuleComplete.NOT_COMPLETE.test(preRule))) {
            return rules;
        }

        /** 尾部 ## 分割的正则或由 ,{ 分割的参数；Kotlin split(regex, 2) 的第二段是「分隔符之后的全部剩余」，不能截断 */
        const matched: RegExpExecArray | null = RuleComplete.SPLIT_TAIL.exec(rules);
        const cleanedRule: string = matched === null ? rules : rules.substring(0, matched.index);
        const tailStr: string = matched === null ? '' : rules.substring(matched.index);

        let textRule: string;
        let linkRule: string;
        let imgRule: string;
        let imgText: string;
        if (RuleComplete.IS_XPATH.test(cleanedRule)) {
            textRule = '//text()$<seq>';
            linkRule = '//@href$<seq>';
            imgRule = '//@src$<seq>';
            imgText = 'img$<at>/@alt$<seq>';
        } else {
            textRule = '@text$<seq>';
            linkRule = '@href$<seq>';
            imgRule = '@src$<seq>';
            imgText = 'img$<at>@alt$<seq>';
        }
        if (type === 1) {
            return cleanedRule.replace(RuleComplete.NEED_COMPLETE, textRule).replace(RuleComplete.FIX_IMG_INFO, imgText) + tailStr;
        }
        if (type === 2) {
            return cleanedRule.replace(RuleComplete.NEED_COMPLETE, linkRule) + tailStr;
        }
        if (type === 3) {
            return cleanedRule.replace(RuleComplete.NEED_COMPLETE, imgRule) + tailStr;
        }
        return rules;
    }
}
