package io.legado.app.help.book

/**
 * org.apache.commons.text.similarity.JaccardSimilarity 的等价实现。
 *
 * 依据（两者都留了证据，见 .refs/bookhelp-case/batch1/ab/ 与 README）：
 *   1. javap -p -c 反查 commons-text 1.15.0（= 上游 gradle/libs.versions.toml 的 commonsText 版本）：
 *      apply(CharSequence, CharSequence) -> apply(SimilarityInput, SimilarityInput)：
 *        - 两侧 length 都为 0 -> 1.0
 *        - 只有一侧 length 为 0 -> 0.0
 *        - 否则各建一个 HashSet<占比元素>，union = left ∪ right，
 *          intersection = left.size + right.size - union.size，返回 1.0 * intersection / union.size
 *        - 全程无 Math.round：1.15.0（以及 1.10.0）都没有两位四舍五入
 *   2. 真 jar 实测（ab/Probe.java）：25/26 -> 0.9615384615384616（不是 0.96）。
 *
 * 元素粒度：SimilarityInput.input(CharSequence) 是 StringSimilarityInput，at(i) 返回 Character ——
 * 即 **UTF-16 code unit**（补充平面字符会被拆成两个代理项元素）。Kotlin/ArkTS 都按 code unit 迭代才等价。
 */
class JaccardSimilarity {

    fun apply(left: CharSequence, right: CharSequence): Double {
        val leftLength = left.length
        val rightLength = right.length
        if (leftLength == 0 && rightLength == 0) {
            return 1.0
        }
        if (leftLength == 0 || rightLength == 0) {
            return 0.0
        }
        val leftSet = HashSet<Char>(leftLength)
        for (i in 0 until leftLength) {
            leftSet.add(left[i])
        }
        val rightSet = HashSet<Char>(rightLength)
        for (i in 0 until rightLength) {
            rightSet.add(right[i])
        }
        val unionSet = HashSet<Char>(leftSet)
        unionSet.addAll(rightSet)
        val intersection = leftSet.size + rightSet.size - unionSet.size
        return 1.0 * intersection / unionSet.size
    }
}
