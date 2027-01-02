package io.legado.app.help.update

import io.legado.app.constant.AppConst
import io.legado.app.constant.AppInfo
import io.legado.app.domain.gateway.OtherSettings
import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.domain.gateway.OtherSettingsStub
import io.legado.app.help.http.HttpReply
import io.legado.app.help.http.HttpStubState
import io.legado.app.utils.GSON
import io.legado.app.utils.fromJsonObject
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CancellationException
import org.koin.core.context.GlobalContext
import okhttp3.Headers
import java.nio.file.Files
import java.time.ZoneId
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 闭包内 harness：驱动 update 三件（AppReleaseInfo / AppUpdate / AppUpdateGitHub，pin 2e2c63c3 真身）
 * 跑确定性场景：GSON 解析与选包、ABI/产品过滤、SemVer、GitHub API 异常文案、清单/镜像/API 路由、tag 反查。
 * HTTP 由 HttpStubState 队列脚本化；目录无临时文件依赖；时间固定 UTC。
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
    private fun assetJson(name: String, valid: Boolean = true, createdAt: String = "2024-01-01T00:00:00Z"): String {
        val ct = if (valid) "application/vnd.android.package-archive" else "application/octet-stream"
        val st = if (valid) "uploaded" else "pending"
        return "{\"browser_download_url\":\"https://dl/" + name + "\",\"content_type\":\"" + ct +
            "\",\"created_at\":\"" + createdAt + "\",\"download_count\":7,\"id\":1,\"name\":\"" + name +
            "\",\"state\":\"" + st + "\",\"url\":\"https://asset/" + name + "\"}"
    }

    private fun releaseJson(tag: String, pre: Boolean, createdAt: String, body: String?, assets: List<String>?): String {
        val sb = StringBuilder()
        sb.append("{\"tag_name\":\"").append(tag).append("\",\"prerelease\":").append(pre)
        sb.append(",\"name\":\"n-").append(tag).append("\",\"created_at\":\"").append(createdAt).append("\",\"body\":")
        sb.append(if (body == null) "null" else "\"" + body + "\"")
        sb.append(",\"assets\":")
        sb.append(if (assets == null) "null" else "[" + assets.joinToString(",") + "]")
        sb.append("}")
        return sb.toString()
    }

    private fun reply(code: Int, body: String, vararg headers: Pair<String, String>): HttpReply =
        HttpReply(code, Headers(headers.toList()), body)

    private fun reset() {
        HttpStubState.queue.clear()
        HttpStubState.requests.clear()
        HttpStubState.failWith = null
        OtherSettingsStub.currentSettings = OtherSettings("official_version", "auto")
        AppConst.appInfo = AppInfo(1L, "1.0.0", AppVariant.OFFICIAL)
        GlobalContext.koin.instances[OtherSettingsGateway::class.java] = OtherSettingsStub
    }

    private fun urls(): String = HttpStubState.requests.joinToString(",") { it.first }
    private fun hdrNames(index: Int): String = HttpStubState.requests[index].second.names().sorted().joinToString("+")
    private fun errMsg(e: Throwable): String = e::class.java.simpleName + ":" + (e.message ?: "")
    private fun infoRow(info: AppUpdate.UpdateInfo): String =
        info.tagName + "|" + info.updateLog + "|" + info.downloadUrl + "|" + info.fileName
    private fun runCheck(): String {
        return try {
            val info = runBlockingStub { AppUpdateGitHub.checkNow() }
            "ok:" + infoRow(info)
        } catch (e: Throwable) {
            "err:" + errMsg(e)
        }
    }
    private fun names(list: List<Asset>): String = list.joinToString(",") { it.name }

    private fun runCheckClass(): String {
        return try {
            val info = runBlockingStub { AppUpdateGitHub.checkNow() }
            "ok:" + info.tagName
        } catch (e: Throwable) {
            val text = e.message ?: ""
            val norm = if (text.startsWith("解析失败 ")) "解析失败 " else ("other:" + e::class.java.simpleName + ":" + text)
            "err:" + norm
        }
    }

    @JvmStatic
    fun main(args: Array<String>) {
        try {
            // s01 AppVariant / AppProduct 成员序与当前构建
            run {
                rec("s01_variant_product", "variants=" + AppVariant.entries.joinToString(",") { it.name + "=" + it.ordinal })
                rec("s01_variant_product", "products=" + AppProduct.entries.joinToString(",") { it.name + ":" + it.tag })
                rec("s01_variant_product", "current=" + AppProduct.current.name)
            }

            // s02 Asset 字段/isValid 与 GSON 解析（含缺字段）
            run {
                val pkg = "application/vnd.android.package-archive"
                val a0 = Asset("https://dl/a.apk", pkg, "2024-01-01T00:00:00Z", 3, 9, "a.apk", "uploaded", "https://asset/a")
                rec("s02_asset_fields", "valid=" + a0.isValid)
                rec("s02_asset_fields", "fields=" + listOf(a0.apkUrl, a0.contentType, a0.createdAt, a0.downloadCount.toString(), a0.id.toString(), a0.name, a0.state, a0.url).joinToString("|"))
                val badCt = Asset("u", "application/octet-stream", "2024-01-01T00:00:00Z", 0, 1, "b.apk", "uploaded", "au")
                val badState = Asset("u", pkg, "2024-01-01T00:00:00Z", 0, 1, "c.apk", "pending", "au")
                val bothBad = Asset("u", "x", "2024-01-01T00:00:00Z", 0, 1, "d.apk", "pending", "au")
                rec("s02_asset_fields", "validFlags=" + badCt.isValid + "|" + badState.isValid + "|" + bothBad.isValid)
                val parsed = GSON.fromJsonObject<Asset>(assetJson("p.apk", true, "2024-02-03T04:05:06Z")).getOrThrow()
                rec("s02_asset_fields", "parsed=" + listOf(parsed.apkUrl, parsed.contentType, parsed.createdAt, parsed.downloadCount.toString(), parsed.id.toString(), parsed.name, parsed.state, parsed.url, parsed.isValid.toString()).joinToString("|"))
                val missing = GSON.fromJsonObject<Asset>("{\"name\":\"m.apk\"}").getOrThrow()
                rec("s02_asset_fields", "missing=" + listOf(missing.apkUrl, missing.contentType, missing.createdAt, missing.downloadCount.toString(), missing.id.toString(), missing.name, missing.state, missing.url, missing.isValid.toString()).joinToString("|"))
            }

            // s03 selectCompatibleAssets：ABI 优先级 + 合法性过滤
            run {
                val pkg = "application/vnd.android.package-archive"
                val bad = "application/octet-stream"
                fun mk(name: String, ct: String = pkg, state: String = "uploaded"): Asset =
                    Asset("u", ct, "2024-01-01T00:00:00Z", 0, 1, name, state, "a")
                val assets = listOf(
                    mk("app-arm64-v8a.apk"),
                    mk("app-armeabi-v7a.apk"),
                    mk("app-x86_64.apk"),
                    mk("app-x86.apk"),
                    mk("app-armeabi.apk"),
                    mk("app-universal.apk"),
                    mk("app-arm64-v8a-bad.apk", bad),
                    mk("APP-ARM64-V8A.apk")
                )
                val combos = listOf(
                    listOf("arm64-v8a"),
                    listOf("arm64-v8a", "armeabi-v7a"),
                    listOf("armeabi-v7a", "arm64-v8a"),
                    listOf("x86_64"),
                    listOf("x86"),
                    listOf("armeabi", "armeabi-v7a"),
                    listOf("mips")
                )
                combos.forEach { abis -> rec("s03_select_abi", abis.joinToString("+") + "=" + names(selectCompatibleAssets(assets, abis))) }
            }

            // s04 产品标记过滤（core/comic/无标记/旧包）
            run {
                val pkg = "application/vnd.android.package-archive"
                fun mk(name: String): Asset = Asset("u", pkg, "2024-01-01T00:00:00Z", 0, 1, name, "uploaded", "a")
                val tagged = listOf(mk("app-1.0-core-arm64-v8a.apk"), mk("app-1.0-comic-arm64-v8a.apk"), mk("app-1.0-arm64-v8a.apk"))
                val abis = listOf("arm64-v8a")
                rec("s04_product_filter", "core=" + names(selectCompatibleAssets(tagged, abis, AppProduct.CORE)))
                rec("s04_product_filter", "comic=" + names(selectCompatibleAssets(tagged, abis, AppProduct.COMIC)))
                rec("s04_product_filter", "null=" + names(selectCompatibleAssets(tagged, abis, null)))
                val old = listOf(mk("app-0.9-arm64-v8a.apk"))
                rec("s04_product_filter", "old=" + names(selectCompatibleAssets(old, abis, AppProduct.CORE)))
                val mix = listOf(mk("app-1.0-comic-arm64-v8a.apk"), mk("app-1.0-CORE-arm64-v8a.apk"), mk("app-1.0-extra-arm64-v8a.apk"))
                rec("s04_product_filter", "upper=" + names(selectCompatibleAssets(mix, abis, AppProduct.CORE)))
                val noTag = listOf(mk("app-1.0-extra-arm64-v8a.apk"))
                rec("s04_product_filter", "noTagComic=" + names(selectCompatibleAssets(noTag, abis, AppProduct.COMIC)))
            }

            // s05 gitReleaseToAppReleaseInfo（GSON JSON → AppReleaseInfo）
            run {
                val json = releaseJson("v2.1.0", false, "2024-05-06T07:08:09Z", "note body",
                    listOf(assetJson("app-2.1.0-core-arm64-v8a.apk"), assetJson("app-2.1.0-core-armeabi-v7a.apk")))
                val release = GSON.fromJsonObject<GithubRelease>(json).getOrThrow()
                val infos = release.gitReleaseToAppReleaseInfo(listOf("arm64-v8a"), AppProduct.CORE)
                rec("s05_release_to_info", "count=" + infos.size)
                val info = infos[0]
                rec("s05_release_to_info", "info=" + listOf(info.appVariant.name, info.createdAt.toString(), info.note, info.name, info.downloadUrl, info.assetUrl, info.versionName).joinToString("|"))
                val betaJson = releaseJson("v2.2.0-beta", true, "2024-06-01T00:00:00Z", null, listOf(assetJson("app-2.2.0-beta-arm64-v8a.apk")))
                val beta = GSON.fromJsonObject<GithubRelease>(betaJson).getOrThrow()
                val betaInfos = beta.gitReleaseToAppReleaseInfo()
                rec("s05_release_to_info", "betaCount=" + betaInfos.size)
                rec("s05_release_to_info", "beta=" + listOf(betaInfos[0].appVariant.name, betaInfos[0].createdAt.toString(), betaInfos[0].note, betaInfos[0].name, betaInfos[0].versionName).joinToString("|"))
                val noAbi = release.gitReleaseToAppReleaseInfo(listOf("mips"), AppProduct.CORE)
                rec("s05_release_to_info", "noAbi=" + noAbi.size)
                val allAbis = release.gitReleaseToAppReleaseInfo(listOf("arm64-v8a", "armeabi-v7a"), AppProduct.CORE)
                rec("s05_release_to_info", "allAbis=" + allAbis.size)
            }

            // s06 无资产 / 空资产
            run {
                val nullAssets = GithubRelease(null, null, false, "v1.0.0", null, null)
                val e1 = try { nullAssets.gitReleaseToAppReleaseInfo(listOf("arm64-v8a"), AppProduct.CORE); "NO_THROW" } catch (e: Throwable) { errMsg(e) }
                rec("s06_release_no_assets", "nullAssets=" + e1)
                val emptyAssets = GithubRelease(emptyList(), null, false, "v1.0.0", null, null)
                rec("s06_release_no_assets", "emptyAssets=" + emptyAssets.gitReleaseToAppReleaseInfo(listOf("arm64-v8a"), AppProduct.CORE).size)
            }

            // s07 assetToAppReleaseInfo：Instant 解析与 variant 分流
            run {
                fun mk(createdAt: String): Asset = Asset("https://dl/a.apk", "ct", createdAt, 0, 1, "a.apk", "uploaded", "https://api/a")
                val base = mk("2024-01-02T03:04:05Z").assetToAppReleaseInfo(false, "n", "v1")
                rec("s07_instant", "utc=" + base.createdAt)
                rec("s07_instant", "fields=" + listOf(base.appVariant.name, base.note, base.name, base.downloadUrl, base.assetUrl, base.versionName).joinToString("|"))
                rec("s07_instant", "frac=" + mk("2024-01-02T03:04:05.123Z").assetToAppReleaseInfo(false, "n", "v1").createdAt)
                rec("s07_instant", "offset=" + mk("2024-01-02T03:04:05+08:00").assetToAppReleaseInfo(false, "n", "v1").createdAt)
                rec("s07_instant", "betaVariant=" + mk("2024-01-02T03:04:05Z").assetToAppReleaseInfo(true, "n", "v1").appVariant.name)
                val bad = try { mk("2024-01-02 03:04:05").assetToAppReleaseInfo(false, "n", "v1"); "NO_THROW" } catch (e: Throwable) { "THROW" }
                rec("s07_instant", "invalid=" + bad)
            }

            // s08 SemVer / versionCompare 矩阵
            run {
                val pairs = listOf(
                    "1.2.3" to "1.2.3",
                    "1.2.3" to "1.2.4",
                    "1.10.0" to "1.9.9",
                    "2.0.0" to "1.9.9",
                    "1.2.3-beta" to "1.2.3",
                    "1.2.3" to "1.2.3-beta",
                    "1.2.3-alpha" to "1.2.3-beta",
                    "1.2.3-alpha.1" to "1.2.3-alpha.2",
                    "1.2.3-alpha.1" to "1.2.3-alpha",
                    "1.2.3-alpha.beta" to "1.2.3-alpha.2",
                    "v1.2.3" to "1.2.3",
                    "1.2.3_beta" to "1.2.3",
                    "1.2.3-rc_1" to "1.2.3-rc_1"
                )
                with(AppUpdateGitHub) {
                    pairs.forEach { p -> rec("s08_version_compare", p.first + " vs " + p.second + "=" + p.first.versionCompare(p.second)) }
                    val err = try { "abc".versionCompare("1.2.3").toString() } catch (e: Throwable) { "THROW:" + (e.message ?: "") }
                    rec("s08_version_compare", "invalid=" + err)
                }
            }

            // s09 githubApiException 文案
            run {
                fun h(vararg pairs: Pair<String, String>): Headers = Headers.of(*pairs)
                fun msg(code: Int, headers: Headers, body: String, zone: String): String =
                    githubApiException(code, headers, body, ZoneId.of(zone)).message ?: ""
                rec("s09_github_api_exception", "retryAfter=" + msg(403, h("Retry-After" to "30"), "", "UTC"))
                rec("s09_github_api_exception", "rateLimitUtc=" + msg(429, h("Retry-After" to "abc", "X-RateLimit-Remaining" to "0", "X-RateLimit-Reset" to "1700000000"), "", "UTC"))
                rec("s09_github_api_exception", "rateLimitShanghai=" + msg(403, h("X-RateLimit-Remaining" to "0", "X-RateLimit-Reset" to "1700000000"), "", "Asia/Shanghai"))
                rec("s09_github_api_exception", "rateLimitNoReset=" + msg(403, h("X-RateLimit-Remaining" to "0"), "", "UTC"))
                rec("s09_github_api_exception", "forbiddenOther=" + msg(403, h("X-RateLimit-Remaining" to "5"), "", "UTC"))
                rec("s09_github_api_exception", "notFoundDetail=" + msg(404, h(), "{\"message\":\"Not Found\"}", "UTC"))
                rec("s09_github_api_exception", "badJson=" + msg(500, h(), "{broken", "UTC"))
                rec("s09_github_api_exception", "blankDetail=" + msg(500, h(), "{\"message\":\"  \"}", "UTC"))
                rec("s09_github_api_exception", "noBody=" + msg(500, h(), "", "UTC"))
                rec("s09_github_api_exception", "retryAfterNegative=" + msg(429, h("Retry-After" to "-5"), "", "UTC"))
                val e = githubApiException(404, h(), "{}", ZoneId.of("UTC"))
                rec("s09_github_api_exception", "exceptionName=" + e::class.java.simpleName)
                val headers = h("Retry-After" to "30")
                rec("s09_github_api_exception", "headersGet=" + headers["Retry-After"] + "|" + headers["retry-after"] + "|" + headers["missing"])
            }

            // s10 更新渠道/变体路由
            run {
                // official（默认设置）：official.json 清单直接命中
                reset()
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-01-01T00:00:00Z", "official note", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                rec("s10_variant_routing", "official=" + runCheck())
                rec("s10_variant_routing", "official.urls=" + urls())
                rec("s10_variant_routing", "official.headers=" + hdrNames(0))
                // beta_release_version：beta.json
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("beta_release_version", "auto")
                HttpStubState.queue.add(reply(200, releaseJson("v2.1.0-beta", true, "2024-02-01T00:00:00Z", "beta note", listOf(assetJson("app-2.1.0-beta-core-arm64-v8a.apk")))))
                rec("s10_variant_routing", "beta=" + runCheck())
                rec("s10_variant_routing", "beta.urls=" + urls())
                // all_version：official + beta 两份清单按 createdAt 降序选最新
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("all_version", "auto")
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-01-01T00:00:00Z", "o", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                HttpStubState.queue.add(reply(200, releaseJson("v3.0.0-beta", true, "2024-02-01T00:00:00Z", "b", listOf(assetJson("app-3.0.0-beta-core-arm64-v8a.apk", true, "2024-02-01T00:00:00Z")))))
                rec("s10_variant_routing", "all=" + runCheck())
                rec("s10_variant_routing", "all.urls=" + urls())
                // 未知 updateToVariant 回落 AppConst.appInfo.appVariant
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("weird", "auto")
                AppConst.appInfo = AppInfo(1L, "1.0.0", AppVariant.BETA_RELEASE)
                HttpStubState.queue.add(reply(200, releaseJson("v2.2.0-beta", true, "2024-03-01T00:00:00Z", "b2", listOf(assetJson("app-2.2.0-beta-core-arm64-v8a.apk")))))
                rec("s10_variant_routing", "fallback=" + runCheck())
                rec("s10_variant_routing", "fallback.urls=" + urls())
            }

            // s11 清单选择：预发布不匹配/镜像/IO 回落/无效资产/非 2xx/已是最新/非法版本
            run {
                reset()
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0-beta", true, "2024-01-01T00:00:00Z", "mismatch", listOf(assetJson("app-2.0.0-beta-core-arm64-v8a.apk")))))
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-02-01T00:00:00Z", "mirror note", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                rec("s11_manifest_selection", "mirror=" + runCheck())
                rec("s11_manifest_selection", "mirror.urls=" + urls())
                // 首地址 IO 异常 → 吞成 null → 次地址镜像命中
                reset()
                HttpStubState.failWith = java.io.IOException("net down")
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-07-01T00:00:00Z", "mirror after io", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                rec("s11_manifest_selection", "ioThenMirror=" + runCheck())
                rec("s11_manifest_selection", "ioThenMirror.urls=" + urls())
                // 清单资产全无效 → 两份清单都 null → auto 回落 API latest
                reset()
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-01-01T00:00:00Z", "bad asset", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk", false)))))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-03-01T00:00:00Z", "api note", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                rec("s11_manifest_selection", "fallbackApi=" + runCheck())
                rec("s11_manifest_selection", "fallbackApi.urls=" + urls())
                rec("s11_manifest_selection", "fallbackApi.headers=" + hdrNames(2))
                // 非 2xx 清单 + 镜像 404 → API
                reset()
                HttpStubState.queue.add(reply(500, "{}"))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-04-01T00:00:00Z", "api note 2", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                rec("s11_manifest_selection", "non2xx=" + runCheck())
                rec("s11_manifest_selection", "non2xx.urls=" + urls())
                // 已是最新版本
                reset()
                AppConst.appInfo = AppInfo(1L, "2.0.0", AppVariant.OFFICIAL)
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-01-01T00:00:00Z", "same", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                rec("s11_manifest_selection", "upToDate=" + runCheck())
                // 版本号非法（nightly）→ versionCompare 异常被吞 → 已是最新版本
                reset()
                HttpStubState.queue.add(reply(200, releaseJson("nightly", false, "2024-01-01T00:00:00Z", "nightly", listOf(assetJson("app-nightly-core-arm64-v8a.apk")))))
                rec("s11_manifest_selection", "invalidVersion=" + runCheck())
            }

            // s12 API 回落：beta 列表过滤 / ALL 合并去重 / 解析失败前缀 / 403 / 空 body
            run {
                val betaList = "[" + releaseJson("v2.2.0-beta", true, "2024-02-01T00:00:00Z", "b", listOf(assetJson("app-2.2.0-beta-core-arm64-v8a.apk"))) + "," +
                    releaseJson("v2.0.0", false, "2024-01-01T00:00:00Z", "o", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk"))) + "]"
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("beta_release_version", "auto")
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, betaList))
                rec("s12_api_variants", "betaList=" + runCheck())
                rec("s12_api_variants", "betaList.urls=" + urls())
                rec("s12_api_variants", "betaList.apiHeaders=" + hdrNames(2))
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("all_version", "auto")
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, betaList))
                HttpStubState.queue.add(reply(200, releaseJson("v3.0.0", false, "2024-05-01T00:00:00Z", "latest official", listOf(assetJson("app-3.0.0-core-arm64-v8a.apk")))))
                rec("s12_api_variants", "allApi=" + runCheck())
                rec("s12_api_variants", "allApi.urls=" + urls())
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("all_version", "auto")
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, betaList))
                HttpStubState.queue.add(reply(200, "{broken"))
                rec("s12_api_variants", "allApiBadLatest=" + runCheckClass())
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("beta_release_version", "auto")
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, "not-json"))
                rec("s12_api_variants", "betaBadList=" + runCheckClass())
                reset()
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, "{broken"))
                rec("s12_api_variants", "officialBadLatest=" + runCheckClass())
                reset()
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(403, "{\"message\":\"rate\"}", "Retry-After" to "10"))
                rec("s12_api_variants", "api403=" + runCheck())
                reset()
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, "   "))
                rec("s12_api_variants", "apiBlank=" + runCheck())
            }

            // s13 getReleaseByTag：清单反查（beta 优先/镜像包装/API 兜底/404/无资产）
            run {
                reset()
                val tag = "v2.0.0-beta"
                val rel = releaseJson(tag, true, "2024-02-01T00:00:00Z", "tag note", listOf(assetJson("app-2.0.0-beta-core-arm64-v8a.apk")))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, rel))
                val info1 = runBlockingStub { AppUpdateGitHub.getReleaseByTag(tag) }
                rec("s13_get_release_by_tag", "beta=" + (if (info1 == null) "null" else infoRow(info1)))
                rec("s13_get_release_by_tag", "beta.urls=" + urls())
                reset()
                val tag2 = "v2.0.0"
                HttpStubState.queue.add(reply(200, releaseJson(tag2, false, "2024-01-01T00:00:00Z", "stable note", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                val info2 = runBlockingStub { AppUpdateGitHub.getReleaseByTag(tag2) }
                rec("s13_get_release_by_tag", "stable=" + (if (info2 == null) "null" else infoRow(info2)))
                rec("s13_get_release_by_tag", "stable.urls=" + urls())
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("official_version", "github")
                val tag3 = "v9.9.9"
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, releaseJson(tag3, false, "2024-06-01T00:00:00Z", "api tag", listOf(assetJson("app-9.9.9-core-arm64-v8a.apk")))))
                val info3 = runBlockingStub { AppUpdateGitHub.getReleaseByTag(tag3) }
                rec("s13_get_release_by_tag", "apiTag=" + (if (info3 == null) "null" else infoRow(info3)))
                rec("s13_get_release_by_tag", "apiTag.urls=" + urls())
                rec("s13_get_release_by_tag", "apiTag.headers=" + hdrNames(2))
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("official_version", "github")
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                val info4 = runBlockingStub { AppUpdateGitHub.getReleaseByTag("v0.0.0") }
                rec("s13_get_release_by_tag", "notFound=" + (if (info4 == null) "null" else infoRow(info4)))
                reset()
                OtherSettingsStub.currentSettings = OtherSettings("official_version", "github")
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(404, ""))
                HttpStubState.queue.add(reply(200, releaseJson("v1.0.0", false, "2024-01-01T00:00:00Z", "empty assets", emptyList())))
                val info5 = runBlockingStub { AppUpdateGitHub.getReleaseByTag("v1.0.0") }
                rec("s13_get_release_by_tag", "noAssets=" + (if (info5 == null) "null" else infoRow(info5)))
            }

            // s14 check(scope) / AppUpdate.gitHubUpdate 接口 / 取消异常外抛
            run {
                reset()
                rec("s14_check_coroutine", "gitHubUpdateNonNull=" + (AppUpdate.gitHubUpdate != null))
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.0", false, "2024-01-01T00:00:00Z", "c note", listOf(assetJson("app-2.0.0-core-arm64-v8a.apk")))))
                val c1 = AppUpdateGitHub.check(CoroutineScope())
                rec("s14_check_coroutine", "directCheck=" + infoRow(c1.value))
                reset()
                HttpStubState.queue.add(reply(200, releaseJson("v2.0.1", false, "2024-01-01T00:00:00Z", "if note", listOf(assetJson("app-2.0.1-core-arm64-v8a.apk")))))
                val iface = AppUpdate.gitHubUpdate
                val c2 = iface?.check(CoroutineScope())
                rec("s14_check_coroutine", "ifaceCheck=" + (if (c2 == null) "null" else infoRow(c2.value)))
                reset()
                HttpStubState.failWith = CancellationException("cancel")
                rec("s14_check_coroutine", "cancel=" + runCheck())
            }
        } catch (fatal: Throwable) {
            System.err.println("HARNESS_FATAL: " + fatal.toString())
            throw fatal
        }
        println(render())
    }
}
