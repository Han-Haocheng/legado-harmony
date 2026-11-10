package io.legado.app.help.book

/**
 * ContentHelp.reSegment 的基准（golden）生成器。
 *
 * 输出结构 [{scenario, pages:[{text}]}]，与 verify-fidelity 的默认结构一致。
 * 场景设计约束（见 README）：reduceLength/findNewLines 中存在 Math.random()，随机分支只在
 * 句末标点（含英文 "."，且扫描上界为 len-2）个数达到 trigger 时才可能进入；本表全部场景都
 * 落在提前 return 分支，故 1000 次重复运行输出唯一（gen-golden 两次逐字节比对亦通过）。
 */
object Main {

    private fun esc(s: String): String {
        val sb = StringBuilder("\"")
        for (c in s) {
            when (c) {
                '\\' -> sb.append("\\\\")
                '"' -> sb.append("\\\"")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> if (c < ' ') sb.append("\\u%04x".format(c.code)) else sb.append(c)
            }
        }
        return sb.append("\"").toString()
    }

    private fun emit(out: StringBuilder, name: String, content: String, title: String) {
        val result = ContentHelp.reSegment(content, title)
        out.append("{\"scenario\":").append(esc(name))
            .append(",\"pages\":[{\"text\":").append(esc(result)).append("}]}")
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val out = StringBuilder("[")
        // 标题行丢弃：chapterName 与首段（去空白后）相同
        emit(out, "r01_title_dropped", "第一章 开始\n这是第一段。\n这是第二段", "第一章 开始"); out.append(",")
        // 标题行保留：chapterName 与首段不同
        emit(out, "r02_title_kept", "第一章 起源\n这是第一段。\n这是第二段", "第一章"); out.append(",")
        // 断段黏合：前段没有句末标点，与后段黏合；句末标点后插入换行
        emit(out, "r03_broken_join", "书名\n第一段没有结束\n第二段接上。\n第三段", "书名"); out.append(",")
        // 引号规范化：&quot; -> “
        emit(out, "r04_quote_entity", "书名\n&quot;你好&quot;\n他走了", "书名"); out.append(",")
        // 引号规范化：冒号+引号 -> ：“
        emit(out, "r05_quote_normalize", "书名\n他说:\"走吧\n我们\"继续。", "书名"); out.append(",")
        // 全角空格 U+3000 与半角空格
        emit(out, "r06_fullwidth_space", "书名\n这是\u3000第一段 有空格。\n第二段", "书名"); out.append(",")
        // 英文句点按句中标点处理（不参与断句），且段落内空格被删除
        emit(out, "r07_english_period", "Chapter 1\nThis is one sentence. This is two\nand more.", "Chapter 1"); out.append(",")
        // 英文句点断句：([问说喊唱叫骂道着答])[\.。] -> $1。\n
        emit(out, "r08_english_say_split", "书名\n他说.下一句\n另一段", "书名"); out.append(",")
        // 空内容
        emit(out, "r09_empty", "", ""); out.append(",")
        // 单段
        emit(out, "r10_single_para", "书名\n只有一段，没有句号", "书名"); out.append(",")
        // 连续空行
        emit(out, "r11_blank_lines", "书名\n\n\n第一段\n\n第二段", "书名"); out.append(",")
        // 对话模式：reduceLength 的 dialogue 状态机 + splitQuote
        emit(out, "r12_dialogue", "书名\n“你好。”他说\n“走吧”\n“锅”、“碗”", "书名"); out.append(",")
        // 字典词条：makeDict/seekLast/字典验证跳过不必要换行
        emit(out, "r13_dict_words", "书名\n他说：“锅”、“碗”、“锅”、“碗”都在。", "书名"); out.append(",")
        // 引号未闭合：mod=4/-4 修正 + insQuote 补引号
        emit(out, "r14_unclosed_quote", "书名\n他抬头看着天说：“今天真好\n我们出去吧", "书名"); out.append(",")
        // 整段被引号包围（PARAGRAPH_DIAGLOG）
        emit(out, "r15_quoted_para", "书名\n“你好”\n他说这话\n“再来一次”\n结束", "书名")
        out.append("]")
        println(out)
    }
}
