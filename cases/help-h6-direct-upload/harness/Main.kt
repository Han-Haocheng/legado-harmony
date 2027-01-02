package io.legado.app.help

import io.legado.app.exception.NoStackTraceException
import io.legado.app.model.analyzeRule.AnalyzeRule
import io.legado.app.model.analyzeRule.DirectLinkAnalyzeRuleState
import io.legado.app.model.analyzeRule.DirectLinkAnalyzeUrlState
import io.legado.app.model.analyzeRule.DirectLinkUploadResponse
import io.legado.app.utils.DirectLinkStubState
import com.google.gson.JsonParser
import java.io.File
import java.io.IOException
import java.nio.file.Files
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 闭包内 harness：驱动 DirectLinkUpload（上游 pin 2e2c63c3 的 DirectLinkUpload.kt 真身）跑确定性场景。
 * 临时目录只做输入/输出载体，路径不进输出；协程用 startCoroutine 同步执行。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> b.append("\\\"")
                '\\' -> b.append("\\\\")
                '\n' -> b.append("\\n")
                else -> if (c.code < 0x20) b.append("\\u%04x".format(c.code)) else b.append(c)
            }
        }
        return b.toString()
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    private fun <T> runBlockingStub(block: suspend () -> T): T {
        var holder: Result<T>? = null
        block.startCoroutine(Continuation<T>(EmptyCoroutineContext) { holder = it })
        val got = holder ?: error("harness: suspend 块未同步完成")
        return got.getOrThrow()
    }

    private fun reset() {
        DirectLinkStubState.cache.clear()
        DirectLinkStubState.zipByteCalls.clear()
        DirectLinkStubState.zipFileCalls.clear()
        DirectLinkStubState.createFileReplaceCalls.clear()
        DirectLinkAnalyzeUrlState.requestedUrls.clear()
        DirectLinkAnalyzeUrlState.uploadedFileNames.clear()
        DirectLinkAnalyzeUrlState.uploadedContentTypes.clear()
        DirectLinkAnalyzeUrlState.uploadedFileKinds.clear()
        DirectLinkAnalyzeUrlState.uploadedFileContents.clear()
        DirectLinkAnalyzeUrlState.nextError = null
        DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("", "")
        DirectLinkAnalyzeRuleState.lastContent = null
        DirectLinkAnalyzeRuleState.lastBaseUrl = null
        DirectLinkAnalyzeRuleState.lastRule = null
        DirectLinkAnalyzeRuleState.result = ""
        DirectLinkAnalyzeRuleState.contextSet = false
    }

    private fun rule(uploadUrl: String = "https://up.example/upload", downloadUrlRule: String = "$.data",
                     summary: String = "s", compress: Boolean = false): DirectLinkUpload.Rule =
        DirectLinkUpload.Rule(uploadUrl, downloadUrlRule, summary, compress)

    private fun errName(e: Throwable): String = e::class.java.simpleName + ":" + (e.message ?: "")

    @JvmStatic
    fun main(args: Array<String>) {
        val root = Files.createTempDirectory("help-h6-du-").toFile()
        try {
            val assetsRoot = File(root, "assets")
            val defaultFile = File(assetsRoot, "defaultData/directLinkUpload.json")
            defaultFile.parentFile.mkdirs()
            defaultFile.writeText("[\n  {\n    \"uploadUrl\": \"https://sy.nyasama.net/shuyuan,{\\\"method\\\":\\\"POST\\\",\\\"body\\\": {\\\"file\\\": \\\"fileRequest\\\"},\\\"type\\\": \\\"multipart/form-data\\\"}\",\n    \"downloadUrlRule\": \"$.data@js:if (result == '') \\n '' \\n else \\n 'https://shuyuan.nyasama.net/shuyuan/' + result\",\n    \"summary\": \"喵公子网盘①(有效期30天·香港G口)\",\n    \"compress\": false\n  },\n  {\n    \"uploadUrl\": \"https://sy.mgz6.com/shuyuan,{\\\"method\\\":\\\"POST\\\",\\\"body\\\": {\\\"file\\\": \\\"fileRequest\\\"},\\\"type\\\": \\\"multipart/form-data\\\"}\",\n    \"downloadUrlRule\": \"$.data@js:if (result == '') \\n '' \\n else \\n 'https://shuyuan.mgz6.com/shuyuan/' + result\",\n    \"summary\": \"喵公子网盘②(有效期7天)\",\n    \"compress\": false\n  },\n  {\n    \"uploadUrl\": \"http://v2.jt12.eu/up-v2.php,{\\\"method\\\":\\\"POST\\\",\\\"body\\\": {\\\"file\\\": \\\"fileRequest\\\"},\\\"type\\\": \\\"multipart/form-data\\\"}\",\n    \"downloadUrlRule\": \"$.msg\",\n    \"summary\": \"橘涂书源网盘2.0 Beta(永久有效)\",\n    \"compress\": false\n  }\n]")
            DirectLinkStubState.assetsRoot = assetsRoot
            // s01 内置规则 / 配置读写 / getRule 回落 / 坏 JSON
            run {
                reset()
                rec("s01_defaults_config", "defaults.size=" + DirectLinkUpload.defaultRules.size)
                DirectLinkUpload.defaultRules.forEachIndexed { i, r ->
                    rec("s01_defaults_config", "default[" + i + "]=" + r.uploadUrl + "|" + r.downloadUrlRule + "|" + r.summary + "|" + r.compress + "|" + r.toString())
                }
                rec("s01_defaults_config", "getConfig.before=" + DirectLinkUpload.getConfig())
                rec("s01_defaults_config", "getRule.summary=" + DirectLinkUpload.getRule().summary)
                rec("s01_defaults_config", "getSummary=" + DirectLinkUpload.getSummary())
                DirectLinkUpload.putConfig(rule(summary = "我的规则"))
                rec("s01_defaults_config", "put.getSummary=" + DirectLinkUpload.getSummary())
                rec("s01_defaults_config", "put.uploadUrl=" + DirectLinkUpload.getConfig()?.uploadUrl)
                rec("s01_defaults_config", "put.compress=" + DirectLinkUpload.getConfig()?.compress)
                DirectLinkUpload.delConfig()
                rec("s01_defaults_config", "del.getConfig=" + DirectLinkUpload.getConfig())
                rec("s01_defaults_config", "del.getSummary=" + DirectLinkUpload.getSummary())
                DirectLinkStubState.cache[DirectLinkUpload.ruleFileName] = "{broken"
                rec("s01_defaults_config", "corrupt.getConfig=" + DirectLinkUpload.getConfig())
                rec("s01_defaults_config", "corrupt.getSummary=" + DirectLinkUpload.getSummary())
            }

            // s02 校验：uploadUrl / downloadUrlRule 为空（含空白）
            run {
                reset()
                DirectLinkAnalyzeRuleState.result = "ok"
                val lines = mutableListOf<String>()
                val r1 = try { runBlockingStub { DirectLinkUpload.upLoad("f.json", "{}", "application/json", rule(uploadUrl = "")) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s02_validation", "uploadUrl.empty=" + r1)
                val r2 = try { runBlockingStub { DirectLinkUpload.upLoad("f.json", "{}", "application/json", rule(uploadUrl = "  \n\t")) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s02_validation", "uploadUrl.blank=" + r2)
                val r3 = try { runBlockingStub { DirectLinkUpload.upLoad("f.json", "{}", "application/json", rule(downloadUrlRule = "")) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s02_validation", "downloadRule.empty=" + r3)
                val r4 = try { runBlockingStub { DirectLinkUpload.upLoad("f.json", "{}", "application/json", rule(downloadUrlRule = " \n")) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s02_validation", "downloadRule.blank=" + r4)
                rec("s02_validation", "requests.afterErrors=" + DirectLinkAnalyzeUrlState.requestedUrls.size)
                rec("s02_validation", "analyze.last=" + DirectLinkAnalyzeRuleState.lastRule)
            }

            // s03 普通上传：string 文件 + 默认规则（getRule 回落默认），下载地址规则结果原样返回
            run {
                reset()
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("{\"data\":\"https://dl.example/f\"}", "https://up.example/upload")
                DirectLinkAnalyzeRuleState.result = "https://dl.example/f"
                val ret = runBlockingStub { DirectLinkUpload.upLoad("rules.json", "{\"a\":1}", "application/json") }
                rec("s03_plain_string", "ret=" + ret)
                rec("s03_plain_string", "requests=" + DirectLinkAnalyzeUrlState.requestedUrls.joinToString(","))
                rec("s03_plain_string", "names=" + DirectLinkAnalyzeUrlState.uploadedFileNames.joinToString(","))
                rec("s03_plain_string", "contentTypes=" + DirectLinkAnalyzeUrlState.uploadedContentTypes.joinToString(","))
                rec("s03_plain_string", "kinds=" + DirectLinkAnalyzeUrlState.uploadedFileKinds.joinToString(","))
                rec("s03_plain_string", "contents=" + DirectLinkAnalyzeUrlState.uploadedFileContents.joinToString(","))
                rec("s03_plain_string", "rule.last=" + DirectLinkAnalyzeRuleState.lastRule)
                rec("s03_plain_string", "analyze.content=" + DirectLinkAnalyzeRuleState.lastContent)
                rec("s03_plain_string", "analyze.baseUrl=" + DirectLinkAnalyzeRuleState.lastBaseUrl)
                rec("s03_plain_string", "zipByte=" + DirectLinkStubState.zipByteCalls.size)
                rec("s03_plain_string", "zipFile=" + DirectLinkStubState.zipFileCalls.size)
            }

            // s04 下载地址规则解析为空：抛「上传失败,<body>」
            run {
                reset()
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("no-data", "https://up.example/u")
                DirectLinkAnalyzeRuleState.result = ""
                val r1 = try { runBlockingStub { DirectLinkUpload.upLoad("f.json", "{}", "application/json", rule(downloadUrlRule = "$.missing")) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s04_download_blank", "blank=" + r1)
                rec("s04_download_blank", "analyze.last=" + DirectLinkAnalyzeRuleState.lastRule)
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("{}", "https://up.example/u")
                DirectLinkAnalyzeRuleState.result = "   "
                val r2 = try { runBlockingStub { DirectLinkUpload.upLoad("f.json", "{}", "application/json", rule(downloadUrlRule = "$.missing")) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s04_download_blank", "spaces=" + r2)
            }

            // s05 compress=true + string 文件：zipByteArray(file.toByteArray(), fileName)
            run {
                reset()
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("{\"data\":\"ok\"}", "https://up.example/u")
                DirectLinkAnalyzeRuleState.result = "ok"
                val ret = runBlockingStub { DirectLinkUpload.upLoad("rules.json", "{\"a\":1}", "application/json", rule(compress = true)) }
                rec("s05_compress_string", "ret=" + ret)
                rec("s05_compress_string", "names=" + DirectLinkAnalyzeUrlState.uploadedFileNames.joinToString(","))
                rec("s05_compress_string", "contentTypes=" + DirectLinkAnalyzeUrlState.uploadedContentTypes.joinToString(","))
                rec("s05_compress_string", "kinds=" + DirectLinkAnalyzeUrlState.uploadedFileKinds.joinToString(","))
                rec("s05_compress_string", "contents=" + DirectLinkAnalyzeUrlState.uploadedFileContents.joinToString(","))
                rec("s05_compress_string", "zipByte=" + DirectLinkStubState.zipByteCalls.joinToString(","))
                rec("s05_compress_string", "zipFile=" + DirectLinkStubState.zipFileCalls.size)
                rec("s05_compress_string", "baseUrl=" + DirectLinkAnalyzeRuleState.lastBaseUrl)
            }

            // s06 compress=true + 对象文件：GSON.toJson 字节（Gson pretty 输出归一化后比较）
            run {
                reset()
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("{\"data\":\"ok\"}", "https://up.example/u2")
                DirectLinkAnalyzeRuleState.result = "ok"
                val file = linkedMapOf<String, Any>("k" to "v", "n" to 3)
                val ret = runBlockingStub { DirectLinkUpload.upLoad("rules.json", file, "application/json", rule(compress = true)) }
                rec("s06_compress_object", "ret=" + ret)
                rec("s06_compress_object", "kinds=" + DirectLinkAnalyzeUrlState.uploadedFileKinds.joinToString(","))
                val raw = DirectLinkAnalyzeUrlState.uploadedFileContents.last()
                val prefix = "ZIP[rules.json]"
                val json = if (raw.startsWith(prefix)) raw.substring(prefix.length) else raw
                rec("s06_compress_object", "contents.norm=" + JsonParser.parseString(json).toString())
                val zipRaw = DirectLinkStubState.zipByteCalls.last()
                val zipJson = zipRaw.substring(zipRaw.indexOf('|') + 1)
                rec("s06_compress_object", "zipByte.norm=" + JsonParser.parseString(zipJson).toString())
            }

            // s07 compress=true 但 contentType=application/zip：不压缩
            run {
                reset()
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("{\"data\":\"ok\"}", "https://up.example/u")
                DirectLinkAnalyzeRuleState.result = "ok"
                val ret = runBlockingStub { DirectLinkUpload.upLoad("raw.zip", "RAW", "application/zip", rule(compress = true)) }
                rec("s07_zip_content_type", "ret=" + ret)
                rec("s07_zip_content_type", "names=" + DirectLinkAnalyzeUrlState.uploadedFileNames.joinToString(","))
                rec("s07_zip_content_type", "contentTypes=" + DirectLinkAnalyzeUrlState.uploadedContentTypes.joinToString(","))
                rec("s07_zip_content_type", "kinds=" + DirectLinkAnalyzeUrlState.uploadedFileKinds.joinToString(","))
                rec("s07_zip_content_type", "contents=" + DirectLinkAnalyzeUrlState.uploadedFileContents.joinToString(","))
                rec("s07_zip_content_type", "zipByte=" + DirectLinkStubState.zipByteCalls.size)
                rec("s07_zip_content_type", "zipFile=" + DirectLinkStubState.zipFileCalls.size)
            }

            // s08 compress=true + File：externalCache/upload/<name>.zip → zipFile → 上传后删除 zip
            run {
                reset()
                val cacheDir = File(root, "externalCache")
                cacheDir.mkdirs()
                DirectLinkStubState.externalCacheDir = cacheDir
                val input = File(root, "in/rule.json")
                input.parentFile.mkdirs()
                input.writeText("{\"x\":1}")
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("{\"data\":\"https://dl/zip\"}", "https://up.example/u")
                DirectLinkAnalyzeRuleState.result = "https://dl/zip"
                val ret = runBlockingStub { DirectLinkUpload.upLoad("rule.json", input, "application/json", rule(compress = true)) }
                rec("s08_compress_file", "ret=" + ret)
                rec("s08_compress_file", "names=" + DirectLinkAnalyzeUrlState.uploadedFileNames.joinToString(","))
                rec("s08_compress_file", "contentTypes=" + DirectLinkAnalyzeUrlState.uploadedContentTypes.joinToString(","))
                rec("s08_compress_file", "kinds=" + DirectLinkAnalyzeUrlState.uploadedFileKinds.joinToString(","))
                rec("s08_compress_file", "contents=" + DirectLinkAnalyzeUrlState.uploadedFileContents.joinToString(","))
                rec("s08_compress_file", "zipFile=" + DirectLinkStubState.zipFileCalls.joinToString(","))
                rec("s08_compress_file", "zipByte=" + DirectLinkStubState.zipByteCalls.size)
                rec("s08_compress_file", "createFileReplace=" + DirectLinkStubState.createFileReplaceCalls.joinToString(","))
                rec("s08_compress_file", "zipExists=" + File(cacheDir, "upload/rule.json.zip").isFile)
                rec("s08_compress_file", "inputExists=" + input.isFile)
            }

            // s09 compress=false + File：上传后删除调用方传入的 File（上游 mFile.delete() 语义）
            run {
                reset()
                val input = File(root, "in/plain.json")
                input.parentFile.mkdirs()
                input.writeText("hello")
                DirectLinkAnalyzeUrlState.nextResponse = DirectLinkUploadResponse("{\"data\":\"d\"}", "https://up.example/u")
                DirectLinkAnalyzeRuleState.result = "d"
                val ret = runBlockingStub { DirectLinkUpload.upLoad("plain.json", input, "text/plain", rule()) }
                rec("s09_no_compress_file", "ret=" + ret)
                rec("s09_no_compress_file", "names=" + DirectLinkAnalyzeUrlState.uploadedFileNames.joinToString(","))
                rec("s09_no_compress_file", "contentTypes=" + DirectLinkAnalyzeUrlState.uploadedContentTypes.joinToString(","))
                rec("s09_no_compress_file", "kinds=" + DirectLinkAnalyzeUrlState.uploadedFileKinds.joinToString(","))
                rec("s09_no_compress_file", "contents=" + DirectLinkAnalyzeUrlState.uploadedFileContents.joinToString(","))
                rec("s09_no_compress_file", "inputExists=" + input.isFile)
                rec("s09_no_compress_file", "zipByte=" + DirectLinkStubState.zipByteCalls.size)
            }

            // s10 传输抛错：异常原样外抛、不删输入文件、不解析下载规则
            run {
                reset()
                val input = File(root, "in/err.json")
                input.parentFile.mkdirs()
                input.writeText("x")
                DirectLinkAnalyzeUrlState.nextError = IOException("net down")
                val r1 = try { runBlockingStub { DirectLinkUpload.upLoad("err.json", input, "text/plain", rule()) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s10_transport_error", "fileError=" + r1)
                rec("s10_transport_error", "inputExists=" + input.isFile)
                val r2 = try { runBlockingStub { DirectLinkUpload.upLoad("s.json", "{}", "application/json", rule()) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s10_transport_error", "stringError=" + r2)
                rec("s10_transport_error", "analyze.last=" + DirectLinkAnalyzeRuleState.lastRule)
            }

            // s11 压缩分支传输抛错：zip 文件保留（delete 在上传成功后）、输入保留
            run {
                reset()
                val cacheDir = File(root, "externalCache")
                cacheDir.mkdirs()
                DirectLinkStubState.externalCacheDir = cacheDir
                val input = File(root, "in/zipfail.json")
                input.parentFile.mkdirs()
                input.writeText("z")
                DirectLinkAnalyzeUrlState.nextError = IOException("boom")
                val r1 = try { runBlockingStub { DirectLinkUpload.upLoad("zipfail.json", input, "application/json", rule(compress = true)) }; "NO_THROW" } catch (e: Throwable) { errName(e) }
                rec("s11_zip_error_keeps_files", "error=" + r1)
                rec("s11_zip_error_keeps_files", "zipExists=" + File(cacheDir, "upload/zipfail.json.zip").isFile)
                rec("s11_zip_error_keeps_files", "inputExists=" + input.isFile)
                rec("s11_zip_error_keeps_files", "names=" + DirectLinkAnalyzeUrlState.uploadedFileNames.joinToString(","))
                rec("s11_zip_error_keeps_files", "kinds=" + DirectLinkAnalyzeUrlState.uploadedFileKinds.joinToString(","))
            }
        } finally {
            root.deleteRecursively()
        }
        println(render())
    }
}
