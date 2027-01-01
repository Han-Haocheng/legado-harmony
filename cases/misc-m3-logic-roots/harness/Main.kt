package io.legado.app

import android.content.Context
import android.content.Intent
import android.net.Network
import android.os.BatteryManager
import android.os.Build
import io.legado.app.constant.AppConst
import io.legado.app.exception.NoBooksDirException
import io.legado.app.exception.NoStackTraceException
import io.legado.app.help.update.AppVariant
import io.legado.app.receiver.NetworkChangedListener
import io.legado.app.receiver.TimeBatteryReceiver
import io.legado.app.service.CueSpeechState
import io.legado.app.service.SPEECH_WINDOW_DEPTH
import io.legado.app.service.SystemTtsSpeechWindow
import io.legado.app.service.canSpeakInSameEngineState
import io.legado.app.utils.PostEventLog
import splitties.systemservices.connectivityManager
import java.util.Date
import java.util.TimeZone

// cases/misc-m3-logic-roots/harness/Main.kt —— 其余逻辑根批 M-3（#734）：A+B 5 件。
// 直接引用 pin commit 的上游 Kotlin 真身（SystemTtsSpeechWindow / AppConst / NoBooksDirException /
// NetworkChangedListener / TimeBatteryReceiver + 依赖 EventBus / NoStackTraceException），
// 与产品 src/scenarios.ts 逐场景同构；平台边界只经 manual-extractions.json 的桩。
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

    private fun resetNetworkCounters() {
        connectivityManager.registerCallbackCount = 0
        connectivityManager.unregisterCallbackCount = 0
        connectivityManager.lastCallback = null
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // 三个时间格式按 UTC 对拍（与产品重放 scenarios.ts 顶部 process.env.TZ='UTC' 对齐）。
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"))

        run {
            val s = "s01_speech_window_constants"
            rec(s, "SPEECH_WINDOW_DEPTH=" + SPEECH_WINDOW_DEPTH)
        }
        run {
            val s = "s02_cue_state"
            val state = CueSpeechState("engine-1", "voice-zh", 1.25f, 0.5f)
            rec(s, "engineId=" + state.engineId)
            rec(s, "voiceName=" + state.voiceName)
            rec(s, "rate=" + state.rate)
            rec(s, "pitch=" + state.pitch)
            rec(s, "copy.engineId=" + state.copy().engineId)
            rec(s, "copy.rate=" + state.copy().rate)
        }
        run {
            val s = "s03_can_speak_same_engine_state"
            val base = CueSpeechState("e1", "v1", 1.0f, 1.0f)
            fun check(label: String, next: CueSpeechState) {
                rec(s, label + "=" + canSpeakInSameEngineState(base, next))
            }
            check("same", CueSpeechState("e1", "v1", 1.0f, 1.0f))
            check("engineDiff", CueSpeechState("e2", "v1", 1.0f, 1.0f))
            check("voiceDiff", CueSpeechState("e1", "v2", 1.0f, 1.0f))
            check("rateDiffSmall", CueSpeechState("e1", "v1", 1.0005f, 1.0f))
            check("rateDiffBig", CueSpeechState("e1", "v1", 1.002f, 1.0f))
            check("rateDiffExactEpsilon", CueSpeechState("e1", "v1", 1.001f, 1.0f))
            check("rateDiffBelowEpsilon", CueSpeechState("e1", "v1", 1.0009f, 1.0f))
            check("rateDiffNegativeSmall", CueSpeechState("e1", "v1", 0.9995f, 1.0f))
            check("pitchDiffSmall", CueSpeechState("e1", "v1", 1.0f, 1.0005f))
            check("pitchDiffBig", CueSpeechState("e1", "v1", 1.0f, 1.002f))
            check("pitchDiffExactEpsilon", CueSpeechState("e1", "v1", 1.0f, 1.001f))
            check("bothDiffSmall", CueSpeechState("e1", "v1", 1.0005f, 0.9995f))
        }
        run {
            val s = "s04_speech_window"
            val w = SystemTtsSpeechWindow()
            rec(s, "initial.session=" + w.session)
            rec(s, "initial.size=" + w.size)
            rec(s, "initial.isFull=" + w.isFull)
            rec(s, "initial.hasPending=" + w.hasPending)
            rec(s, "initial.contains0=" + w.contains(0))
            rec(s, "initial.complete0=" + w.complete(0))
            w.add(1)
            rec(s, "add1.size=" + w.size)
            rec(s, "add1.contains1=" + w.contains(1))
            rec(s, "add1.hasPending=" + w.hasPending)
            rec(s, "add1.isFull=" + w.isFull)
            w.add(1)
            rec(s, "add1again.size=" + w.size)
            w.add(2)
            w.add(3)
            rec(s, "add3.size=" + w.size)
            rec(s, "add3.isFull=" + w.isFull)
            w.add(4)
            rec(s, "add4.size=" + w.size)
            rec(s, "add4.isFull=" + w.isFull)
            rec(s, "complete2.first=" + w.complete(2))
            rec(s, "complete2.second=" + w.complete(2))
            rec(s, "afterComplete.size=" + w.size)
            rec(s, "afterComplete.contains2=" + w.contains(2))
            w.reset(7)
            rec(s, "reset.session=" + w.session)
            rec(s, "reset.size=" + w.size)
            w.add(5)
            rec(s, "reset.add5.contains5=" + w.contains(5))
            w.clear()
            rec(s, "clear.session=" + w.session)
            rec(s, "clear.size=" + w.size)
            rec(s, "clear.complete5=" + w.complete(5))
            val w2 = SystemTtsSpeechWindow(2)
            w2.add(10)
            w2.add(11)
            rec(s, "cap2.size=" + w2.size)
            rec(s, "cap2.isFull=" + w2.isFull)
            w2.add(12)
            rec(s, "cap2.add12.size=" + w2.size)
            rec(s, "cap2.add12.isFull=" + w2.isFull)
        }
        run {
            val s = "s05_app_const"
            rec(s, "APP_TAG=" + AppConst.APP_TAG)
            rec(s, "channelIdDownload=" + AppConst.channelIdDownload)
            rec(s, "channelIdBookSourceCheck=" + AppConst.channelIdBookSourceCheck)
            rec(s, "channelIdReadAloud=" + AppConst.channelIdReadAloud)
            rec(s, "channelIdWeb=" + AppConst.channelIdWeb)
            rec(s, "UA_NAME=" + AppConst.UA_NAME)
            rec(s, "MAX_THREAD=" + AppConst.MAX_THREAD)
            rec(s, "DEFAULT_WEBDAV_ID=" + AppConst.DEFAULT_WEBDAV_ID)
            rec(s, "imagePathKey=" + AppConst.imagePathKey)
            rec(s, "authority=" + AppConst.authority)
            rec(s, "menuViewNames=" + AppConst.menuViewNames.joinToString(","))
            rec(s, "charsets=" + AppConst.charsets.joinToString(","))
            rec(s, "timeFormat.pattern=" + AppConst.timeFormat.pattern)
            rec(s, "dateFormat.pattern=" + AppConst.dateFormat.pattern)
            rec(s, "fileNameFormat.pattern=" + AppConst.fileNameFormat.pattern)
            val stamps = listOf(0L, 946684800000L, 978307199000L, 1000000000000L, 1700000000000L, 1735689600000L)
            for (ms in stamps) {
                val date = Date(ms)
                rec(s, "fmt." + ms + ".time=" + AppConst.timeFormat.format(date))
                rec(s, "fmt." + ms + ".date=" + AppConst.dateFormat.format(date))
                rec(s, "fmt." + ms + ".file=" + AppConst.fileNameFormat.format(date))
            }
            rec(s, "AppVariant.values=" + AppVariant.values().joinToString(","))
            rec(s, "AppVariant.ordinals=" + AppVariant.values().joinToString(",") { it.ordinal.toString() })
            rec(s, "AppVariant.valueOf.BETA_RELEASE.ordinal=" + AppVariant.valueOf("BETA_RELEASE").ordinal)
            val defaultInfo = AppConst.AppInfo()
            rec(s, "AppInfo.default.versionCode=" + defaultInfo.versionCode)
            rec(s, "AppInfo.default.versionName=[" + defaultInfo.versionName + "]")
            rec(s, "AppInfo.default.appVariant=" + defaultInfo.appVariant.name)
            val info = AppConst.AppInfo(7L, "1.2.3", AppVariant.BETA_RELEASE)
            rec(s, "AppInfo.custom.versionCode=" + info.versionCode)
            rec(s, "AppInfo.custom.versionName=" + info.versionName)
            rec(s, "AppInfo.custom.appVariant=" + info.appVariant.name)
        }
        run {
            val s = "s06_no_books_dir_exception"
            val e = NoBooksDirException()
            rec(s, "message=" + e.message)
            rec(s, "simpleName=" + e.javaClass.simpleName)
            rec(s, "isNSE=" + (e is NoStackTraceException))
            rec(s, "isException=" + (e is Exception))
            rec(s, "stackSize=" + e.stackTrace.size)
            rec(s, "causeNull=" + (e.cause == null))
            rec(s, "fillSame=" + (e.fillInStackTrace() === e))
            rec(s, "stackAfterFill=" + e.stackTrace.size)
        }
        run {
            val s = "s07_network_changed_listener"
            resetNetworkCounters()
            Build.VERSION.SDK_INT = 30
            val ctx = Context()
            val listener = NetworkChangedListener(ctx)
            var hits = 0
            listener.onNetworkChanged = { hits++ }
            listener.register()
            rec(s, "cb.register:cbReg=" + connectivityManager.registerCallbackCount + ",ctxReg=" + ctx.registerReceiverCount + ",hits=" + hits)
            connectivityManager.lastCallback.onAvailable(Network())
            rec(s, "cb.available:hits=" + hits)
            connectivityManager.lastCallback.onLost(Network())
            rec(s, "cb.lost:hits=" + hits)
            listener.register()
            rec(s, "cb.registerAgain:cbReg=" + connectivityManager.registerCallbackCount + ",ctxReg=" + ctx.registerReceiverCount)
            listener.unRegister()
            rec(s, "cb.unregister:cbUnreg=" + connectivityManager.unregisterCallbackCount + ",ctxUnreg=" + ctx.unregisterReceiverCount + ",hits=" + hits)
            listener.unRegister()
            rec(s, "cb.unregisterAgain:cbUnreg=" + connectivityManager.unregisterCallbackCount + ",ctxUnreg=" + ctx.unregisterReceiverCount)
            connectivityManager.lastCallback.onAvailable(Network())
            rec(s, "cb.availableAfterUnregister:hits=" + hits)

            resetNetworkCounters()
            Build.VERSION.SDK_INT = 23
            val ctx2 = Context()
            val listener2 = NetworkChangedListener(ctx2)
            var hits2 = 0
            listener2.onNetworkChanged = { hits2++ }
            listener2.register()
            rec(s, "legacy.register:cbReg=" + connectivityManager.registerCallbackCount + ",ctxReg=" + ctx2.registerReceiverCount + ",hits=" + hits2)
            rec(s, "legacy.filter=" + ctx2.lastFilter.actions.joinToString(","))
            ctx2.lastReceiver.onReceive(ctx2, Intent())
            rec(s, "legacy.receive:hits=" + hits2)
            listener2.register()
            rec(s, "legacy.registerAgain:ctxReg=" + ctx2.registerReceiverCount)
            listener2.unRegister()
            rec(s, "legacy.unregister:cbUnreg=" + connectivityManager.unregisterCallbackCount + ",ctxUnreg=" + ctx2.unregisterReceiverCount)
            listener2.unRegister()
            rec(s, "legacy.unregisterAgain:ctxUnreg=" + ctx2.unregisterReceiverCount)
            ctx2.lastReceiver.onReceive(ctx2, Intent())
            rec(s, "legacy.receiveAfterUnregister:hits=" + hits2)

            resetNetworkCounters()
            Build.VERSION.SDK_INT = 30
            val ctx3 = Context()
            val listener3 = NetworkChangedListener(ctx3)
            listener3.register()
            connectivityManager.lastCallback.onAvailable(Network())
            rec(s, "nullCallback:cbReg=" + connectivityManager.registerCallbackCount + ",ctxReg=" + ctx3.registerReceiverCount)

            resetNetworkCounters()
            Build.VERSION.SDK_INT = 30
            val ctx4 = Context()
            val listener4 = NetworkChangedListener(ctx4)
            var hits4 = 0
            listener4.onNetworkChanged = { hits4++ }
            listener4.register()
            Build.VERSION.SDK_INT = 23
            listener4.unRegister()
            rec(s, "sdkFlip30to23:cbReg=" + connectivityManager.registerCallbackCount + ",cbUnreg=" + connectivityManager.unregisterCallbackCount + ",ctxReg=" + ctx4.registerReceiverCount + ",ctxUnreg=" + ctx4.unregisterReceiverCount)
            connectivityManager.lastCallback.onAvailable(Network())
            rec(s, "sdkFlip30to23.availableAfterUnregister:hits=" + hits4)

            resetNetworkCounters()
            Build.VERSION.SDK_INT = 23
            val ctx5 = Context()
            val listener5 = NetworkChangedListener(ctx5)
            var hits5 = 0
            listener5.onNetworkChanged = { hits5++ }
            listener5.register()
            Build.VERSION.SDK_INT = 30
            listener5.unRegister()
            rec(s, "sdkFlip23to30:cbReg=" + connectivityManager.registerCallbackCount + ",cbUnreg=" + connectivityManager.unregisterCallbackCount + ",ctxReg=" + ctx5.registerReceiverCount + ",ctxUnreg=" + ctx5.unregisterReceiverCount)
            ctx5.lastReceiver.onReceive(ctx5, Intent())
            rec(s, "sdkFlip23to30.receiverStillFires:hits=" + hits5)
        }
        run {
            val s = "s08_time_battery_receiver"
            PostEventLog.clear()
            val receiver = TimeBatteryReceiver()
            rec(s, "filter=" + receiver.filter.actions.joinToString(","))
            val ctx = Context()
            receiver.onReceive(ctx, Intent(Intent.ACTION_TIME_TICK))
            rec(s, "afterTick=" + PostEventLog.events.joinToString("|"))
            receiver.onReceive(ctx, Intent(Intent.ACTION_BATTERY_CHANGED).putExtra(BatteryManager.EXTRA_LEVEL, 42))
            rec(s, "afterBattery42=" + PostEventLog.events.joinToString("|"))
            receiver.onReceive(ctx, Intent(Intent.ACTION_BATTERY_CHANGED))
            rec(s, "afterBatteryDefault=" + PostEventLog.events.joinToString("|"))
            receiver.onReceive(ctx, Intent("io.legado.app.UNKNOWN"))
            rec(s, "afterUnknown=" + PostEventLog.events.joinToString("|"))
            receiver.onReceive(ctx, Intent(Intent.ACTION_BATTERY_CHANGED).putExtra(BatteryManager.EXTRA_LEVEL, 0))
            rec(s, "afterBattery0=" + PostEventLog.events.joinToString("|"))
        }
        println(render())
    }
}
