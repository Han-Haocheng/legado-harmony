import { TxtTocRule } from "../../service/localBook/Models";
import { KRegex } from "../../service/localBook/Utils";

/** 上游 MIN_TXT_TOC_CHAPTER_MATCHES */
export const MIN_TXT_TOC_CHAPTER_MATCHES = 2;

/**
 * 从启用的 TXT 目录规则里挑一条最贴合样本文本的规则。
 * 与上游同序：rules.reversed() 倒序参与，命中数 >= 当前最大值才替换（同分时低 serialNumber 胜）。
 */
export function selectTxtTocRule(
  rules: TxtTocRule[],
  sample: string,
  minChapterMatches: number = MIN_TXT_TOC_CHAPTER_MATCHES,
  onInvalidPattern: (tocRule: TxtTocRule, error: Error) => void = (): void => {},
): TxtTocRule | null {
  let maxNum = minChapterMatches;
  let bestRule: TxtTocRule | null = null;
  // 序号大的规则先参与，命中数相等时由后到的低序号规则覆盖（低序号优先）
  for (let i = rules.length - 1; i >= 0; i--) {
    const tocRule = rules[i];
    let pattern: KRegex;
    try {
      pattern = new KRegex(tocRule.chapterRule, "m");
    } catch (e) {
      onInvalidPattern(tocRule, e as Error);
      continue;
    }
    const num = countChapterLikeMatches(pattern, sample);
    if (num >= maxNum) {
      maxNum = num;
      bestRule = tocRule;
    }
  }
  return bestRule;
}

/** 统计“章节样”的匹配数：只有与上一处计数匹配间隔超过 minGap 字符的匹配才计数。 */
export function countChapterLikeMatches(pattern: KRegex, sample: string, minGap: number = 1000): number {
  let start = 0;
  let num = 0;
  const matches = pattern.findAll(sample);
  for (let i = 0; i < matches.length; i++) {
    const m = matches[i];
    if (m.value.length === 0) {
      continue;
    }
    if (start === 0 || m.start - start > minGap) {
      num++;
      start = m.endInclusive + 1;
    }
  }
  return num;
}
