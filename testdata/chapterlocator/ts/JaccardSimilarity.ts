/**
 * org.apache.commons.text.similarity.JaccardSimilarity 的等价实现（逐字节对齐 IEEE-754 结果）。
 *
 * 依据（.refs/bookhelp-case/batch1/ab/ 留证）：
 *   1. javap -p -c 反查 commons-text 1.15.0（= 上游 gradle/libs.versions.toml 的 commonsText）：
 *      两侧 length 都为 0 -> 1.0；仅一侧为 0 -> 0.0；否则
 *        union = left ∪ right，intersection = |left| + |right| - |union|，返回 1.0 * intersection / |union|
 *      全程 **没有** Math.round：1.15.0 与 1.10.0 都没有两位四舍五入（此前评估报告的 Math.round 说法不成立）。
 *   2. 真 jar 实测：25/26 -> 0.9615384615384616（不是 0.96），0.96 阈值对这一点敏感。
 *
 * 元素粒度：commons-text 的 StringSimilarityInput.at(i) 返回 Character，即 **UTF-16 code unit**。
 * 因此这里按 charCodeAt 迭代，绝不能用 [...str]（按码点迭代会把补充平面字符合成一个元素）。
 */
export class JaccardSimilarity {
  apply(left: string, right: string): number {
    const leftLength = left.length;
    const rightLength = right.length;
    if (leftLength === 0 && rightLength === 0) {
      return 1.0;
    }
    if (leftLength === 0 || rightLength === 0) {
      return 0.0;
    }
    const leftSet: Set<number> = new Set<number>();
    for (let i = 0; i < leftLength; i++) {
      leftSet.add(left.charCodeAt(i));
    }
    const rightSet: Set<number> = new Set<number>();
    for (let i = 0; i < rightLength; i++) {
      rightSet.add(right.charCodeAt(i));
    }
    const unionSet: Set<number> = new Set<number>(leftSet);
    rightSet.forEach((code: number): void => {
      unionSet.add(code);
    });
    const intersection = leftSet.size + rightSet.size - unionSet.size;
    return 1.0 * intersection / unionSet.size;
  }
}
