package io.legado.app.help.book

import io.legado.app.constant.AppLog
import io.legado.app.data.entities.Book
import io.legado.app.domain.gateway.BookExportSettingsGateway
import io.legado.app.utils.normalizeFileName
import com.script.buildScriptBindings
import com.script.rhino.RhinoScriptEngine

private val exportGateway: BookExportSettingsGateway
    get() = org.koin.core.context.GlobalContext.get().get()

fun Book.getExportFileName(
    suffix: String,
    template: String? = exportGateway.currentSettings.bookExportFileName,
): String {
    if (template.isNullOrBlank()) {
        return "$name 作者：${getRealAuthor()}.$suffix"
    }

    return try {
        val regex = Regex("\\{([^}]*)\\}")
        val result = StringBuilder()
        var lastEnd = 0

        for (match in regex.findAll(template)) {
            result.append(template.substring(lastEnd, match.range.first))

            val inside = match.groupValues[1]

            val field = when {
                inside.equals("name", ignoreCase = true) -> name
                inside.equals("author", ignoreCase = true) -> getRealAuthor()
                inside.equals("group", ignoreCase = true) -> group
                inside.equals("source", ignoreCase = true) -> originName
                inside.equals("remark", ignoreCase = true) -> remark
                else -> null
            }

            if (field != null) {
                result.append(field)
            } else {
                result.append(inside)
            }

            lastEnd = match.range.last + 1
        }

        if (lastEnd < template.length) {
            result.append(template.substring(lastEnd))
        }

        "${result}.$suffix"

    } catch (e: Exception) {
        AppLog.put("导出书名规则错误,使用默认规则\n${e.localizedMessage}", e)
        "$name 作者：${getRealAuthor()}.$suffix"
    }
}


/**
 * 获取分割文件后的文件名
 */
fun Book.getExportFileName(
    suffix: String,
    epubIndex: Int,
    jsStr: String? = exportGateway.currentSettings.episodeExportFileName
): String {
    // 默认规则
    val default = "$name 作者：${getRealAuthor()} [${epubIndex}].$suffix"
    if (jsStr.isNullOrBlank()) {
        return default
    }
    val bindings = buildScriptBindings { bindings ->
        bindings["name"] = name
        bindings["author"] = getRealAuthor()
        bindings["epubIndex"] = epubIndex
    }
    return kotlin.runCatching {
        RhinoScriptEngine.eval(jsStr, bindings).toString() + "." + suffix
    }.onFailure {
        AppLog.put("导出书名规则错误,使用默认规则\n${it.localizedMessage}", it)
    }.getOrDefault(default).normalizeFileName()
}
