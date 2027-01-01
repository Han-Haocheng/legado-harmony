package io.legado.app.help.config

import android.content.InMemorySharedPreferences
import io.legado.app.data.local.preferences.LocalPreferencesKeys
import io.legado.app.data.repository.StubSettingsRepository
import io.legado.app.utils.getBoolean
import io.legado.app.utils.getInt
import io.legado.app.utils.getLong
import io.legado.app.utils.getString
import io.legado.app.utils.putBoolean
import io.legado.app.utils.putInt
import io.legado.app.utils.putLong
import io.legado.app.utils.putString
import io.legado.app.utils.remove
import org.koin.java.KoinJavaComponent
import splitties.init.appCtx

/**
 * 闭包内 harness：驱动 LocalConfig（SharedPreferences 委托 + localPreferencesRepository 属性 + 版本门控）
 * 跑确定性场景。SP 为内存替身，Repository 为内存替身（Koin 注入）。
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

    @JvmStatic
    fun main(args: Array<String>) {
        val repo = StubSettingsRepository()
        KoinJavaComponent.settingsRepository = repo
        val sp = appCtx.getSharedPreferences("local", 0) as InMemorySharedPreferences
        sp.data.clear()

        // s1: 默认值
        rec("s1_defaults", "password=" + LocalConfig.password)
        rec("s1_defaults", "lastBackup=" + LocalConfig.lastBackup)
        rec("s1_defaults", "privacyPolicyOk=" + LocalConfig.privacyPolicyOk)
        rec("s1_defaults", "navExtended=" + LocalConfig.navExtended)
        rec("s1_defaults", "appLocaleMigrated=" + LocalConfig.appLocaleMigrated)
        rec("s1_defaults", "needUpHttpTTS=" + LocalConfig.needUpHttpTTS)
        rec("s1_defaults", "needUpTxtTocRule=" + LocalConfig.needUpTxtTocRule)
        rec("s1_defaults", "needUpRssSources=" + LocalConfig.needUpRssSources)
        rec("s1_defaults", "needUpDictRule=" + LocalConfig.needUpDictRule)
        rec("s1_defaults", "versionCode=" + LocalConfig.versionCode)
        rec("s1_defaults", "bookInfoDeleteAlert=" + LocalConfig.bookInfoDeleteAlert)
        rec("s1_defaults", "deleteBookOriginal=" + LocalConfig.deleteBookOriginal)

        // s2: 首次打开
        rec("s2_first_open", "first=" + LocalConfig.isFirstOpenApp)
        rec("s2_first_open", "second=" + LocalConfig.isFirstOpenApp)
        rec("s2_first_open", "stored=" + LocalConfig.getBoolean("firstOpen", true))

        // s3: isLastVersion（含 firstOpenKey 分支）
        rec("s3_is_last_version", "read1=" + LocalConfig.readHelpVersionIsLast)
        rec("s3_is_last_version", "read2=" + LocalConfig.readHelpVersionIsLast)
        rec("s3_is_last_version", "readVer=" + LocalConfig.getInt("readHelpVersion", 0))
        LocalConfig.putBoolean("firstRead", false)
        LocalConfig.remove("readHelpVersion")
        rec("s3_is_last_version", "firstReadFalse=" + LocalConfig.readHelpVersionIsLast)
        rec("s3_is_last_version", "firstReadFalseVer=" + LocalConfig.getInt("readHelpVersion", 0))
        rec("s3_is_last_version", "rule1=" + LocalConfig.ruleHelpVersionIsLast)
        rec("s3_is_last_version", "rule2=" + LocalConfig.ruleHelpVersionIsLast)
        rec("s3_is_last_version", "ruleVer=" + LocalConfig.getInt("ruleHelpVersion", 0))
        rec("s3_is_last_version", "backup1=" + LocalConfig.backupHelpVersionIsLast)
        rec("s3_is_last_version", "backupVer=" + LocalConfig.getInt("backupHelpVersion", 0))
        LocalConfig.putBoolean("firstBackup", false)
        LocalConfig.remove("backupHelpVersion")
        rec("s3_is_last_version", "backupFirstFalse=" + LocalConfig.backupHelpVersionIsLast)
        rec("s3_is_last_version", "backupFirstFalseVer=" + LocalConfig.getInt("backupHelpVersion", 0))

        // s4: 默认数据版本门控
        LocalConfig.markHttpTTSUpToDate()
        rec("s4_default_gates", "http=" + LocalConfig.getInt("httpTtsVersion", 0) + "/" + LocalConfig.needUpHttpTTS)
        LocalConfig.markHttpTTSUpToDate()
        rec("s4_default_gates", "httpAgain=" + LocalConfig.getInt("httpTtsVersion", 0))
        LocalConfig.markTxtTocRuleUpToDate()
        rec("s4_default_gates", "txt=" + LocalConfig.getInt("txtTocRuleVersion", 0) + "/" + LocalConfig.needUpTxtTocRule)
        LocalConfig.markRssSourcesUpToDate()
        rec("s4_default_gates", "rss=" + LocalConfig.getInt("rssSourceVersion", 0) + "/" + LocalConfig.needUpRssSources)
        LocalConfig.markDictRuleUpToDate()
        rec("s4_default_gates", "dict=" + LocalConfig.getInt("needUpDictRule", 0) + "/" + LocalConfig.needUpDictRule)
        LocalConfig.putInt("httpTtsVersion", 99)
        LocalConfig.markHttpTTSUpToDate()
        rec("s4_default_gates", "httpHigher=" + LocalConfig.getInt("httpTtsVersion", 0) + "/" + LocalConfig.needUpHttpTTS)
        LocalConfig.putInt("txtTocRuleVersion", 3)
        rec("s4_default_gates", "txtOld=" + LocalConfig.needUpTxtTocRule)
        LocalConfig.markTxtTocRuleUpToDate()
        rec("s4_default_gates", "txtMarked=" + LocalConfig.getInt("txtTocRuleVersion", 0))
        LocalConfig.putInt("rssSourceVersion", 5)
        rec("s4_default_gates", "rssOld=" + LocalConfig.needUpRssSources)
        LocalConfig.markRssSourcesUpToDate()
        rec("s4_default_gates", "rssMarked=" + LocalConfig.getInt("rssSourceVersion", 0))
        LocalConfig.putInt("needUpDictRule", 2)
        rec("s4_default_gates", "dictOld=" + LocalConfig.needUpDictRule)
        LocalConfig.markDictRuleUpToDate()
        rec("s4_default_gates", "dictMarked=" + LocalConfig.getInt("needUpDictRule", 0))

        // s5: password / lastBackup / privacyPolicyOk（走 localPreferencesRepository）
        LocalConfig.password = "abc"
        rec("s5_password_backup", "pw1=" + LocalConfig.password)
        rec("s5_password_backup", "repoPw=" + repo.values[LocalPreferencesKeys.PASSWORD])
        LocalConfig.password = null
        rec("s5_password_backup", "pwNull=" + LocalConfig.password)
        LocalConfig.password = "xyz"
        LocalConfig.password = ""
        rec("s5_password_backup", "pwEmpty=" + LocalConfig.password)
        LocalConfig.lastBackup = 1234567890123L
        rec("s5_password_backup", "lastBackup=" + LocalConfig.lastBackup)
        rec("s5_password_backup", "repoLastBackup=" + repo.values[LocalPreferencesKeys.LAST_BACKUP])
        LocalConfig.privacyPolicyOk = true
        rec("s5_password_backup", "privacy1=" + LocalConfig.privacyPolicyOk)
        LocalConfig.privacyPolicyOk = false
        rec("s5_password_backup", "privacy2=" + LocalConfig.privacyPolicyOk)
        rec("s5_password_backup", "repoPrivacy=" + repo.values[LocalPreferencesKeys.PRIVACY_POLICY_OK])

        // s6: 杂项开关
        rec("s6_flags", "navDefault=" + LocalConfig.navExtended)
        LocalConfig.navExtended = true
        rec("s6_flags", "navSet=" + LocalConfig.navExtended + "/" + LocalConfig.getBoolean("navExtended", false))
        rec("s6_flags", "localeDefault=" + LocalConfig.appLocaleMigrated)
        LocalConfig.appLocaleMigrated = true
        rec("s6_flags", "localeSet=" + LocalConfig.appLocaleMigrated)
        rec("s6_flags", "alertDefault=" + LocalConfig.bookInfoDeleteAlert)
        LocalConfig.bookInfoDeleteAlert = false
        rec("s6_flags", "alertSet=" + LocalConfig.bookInfoDeleteAlert)
        rec("s6_flags", "deleteDefault=" + LocalConfig.deleteBookOriginal)
        LocalConfig.deleteBookOriginal = true
        rec("s6_flags", "deleteSet=" + LocalConfig.deleteBookOriginal)

        // s7: versionCode
        rec("s7_version_code", "default=" + LocalConfig.versionCode)
        LocalConfig.versionCode = 202601020755L
        rec("s7_version_code", "set=" + LocalConfig.versionCode)
        rec("s7_version_code", "raw=" + LocalConfig.getLong("appVersionCode", 0L))

        // s8: SharedPreferences 委托面
        rec("s8_shared_surface", "bool=" + LocalConfig.getBoolean("missing", true))
        rec("s8_shared_surface", "int=" + LocalConfig.getInt("missing", 7))
        rec("s8_shared_surface", "long=" + LocalConfig.getLong("missing", 9L))
        rec("s8_shared_surface", "stringDef=" + LocalConfig.getString("missing", "d"))
        rec("s8_shared_surface", "stringNull=" + LocalConfig.getString("missing"))
        LocalConfig.putString("k", "v")
        LocalConfig.putBoolean("kb", true)
        LocalConfig.putInt("ki", 3)
        LocalConfig.putLong("kl", 4L)
        rec("s8_shared_surface", "k=" + LocalConfig.getString("k", ""))
        rec("s8_shared_surface", "kb=" + LocalConfig.getBoolean("kb", false))
        rec("s8_shared_surface", "ki=" + LocalConfig.getInt("ki", 0))
        rec("s8_shared_surface", "kl=" + LocalConfig.getLong("kl", 0L))
        rec("s8_shared_surface", "contains=" + LocalConfig.contains("k"))
        LocalConfig.remove("k")
        rec("s8_shared_surface", "containsAfter=" + LocalConfig.contains("k"))
        rec("s8_shared_surface", "kAfter=" + LocalConfig.getString("k", "d"))

        print(render())
    }
}