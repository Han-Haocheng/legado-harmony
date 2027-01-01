package io.legado.app.data.entities

import android.content.Context
import androidx.datastore.preferences.StubPreferencesDataStore
import androidx.datastore.preferences.core.Preferences
import io.legado.app.data.local.preferences.LocalPreferencesKeys
import io.legado.app.data.local.preferences.localDataStore
import java.lang.reflect.Field
import java.lang.reflect.Modifier

/**
 * data 层批 D3 golden harness：上游 pin 2e2c63c3 的 4 个实体文件 + LocalPreferences.kt 真身编译执行。
 * 输出与 cases/data-d3-entities/src/scenarios.ts 逐场景/逐项同构。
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

    private fun fmt(v: Any?): String = when (v) {
        null -> "null"
        is Boolean -> v.toString()
        is String -> v
        is Float -> if (v.isFinite() && v == v.toLong().toFloat()) v.toLong().toString() else v.toString()
        is Double -> if (v.isFinite() && v == v.toLong().toDouble()) v.toLong().toString() else v.toString()
        is Number -> v.toString()
        is List<*> -> v.joinToString(",", "[", "]") { fmt(it) }
        else -> v.toString()
    }

    private fun dumpEntity(obj: Any): String {
        val cls = obj.javaClass
        val parts = mutableListOf<String>()
        for (f in cls.declaredFields) {
            if (Modifier.isStatic(f.modifiers) || f.isSynthetic) continue
            f.isAccessible = true
            val v = f.get(obj)
            val text = if ((f.name == "createdAt" || f.name == "updatedAt") && v is Long && v > 1_000_000_000_000L) "now" else fmt(v)
            parts.add(f.name + "=" + text)
        }
        return cls.simpleName + "|" + parts.joinToString("|")
    }

    private fun dumpCompanion(cls: Class<*>): String {
        val parts = mutableListOf<String>()
        for (f in cls.declaredFields) {
            if (!Modifier.isStatic(f.modifiers)) continue
            if (f.name == "Companion" || f.name == "INSTANCE" || f.name.startsWith("$") || f.isSynthetic) continue
            f.isAccessible = true
            parts.add(f.name + "=" + fmt(f.get(null)))
        }
        return "companion|" + cls.simpleName + "|" + parts.joinToString("|")
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val s01 = "s01_bgm_pool_entities"
        rec(s01, "defaults|" + dumpEntity(BgmPoolGroupEntity(id = "", name = "")))
        rec(s01, "full|" + dumpEntity(BgmPoolGroupEntity(id = "g1", name = "Group1", parentId = "p1", order = 3, enabled = false, createdAt = 1001L, updatedAt = 2002L)))
        rec(s01, "defaults|" + dumpEntity(BgmPoolEntity(id = "", name = "")))
        rec(s01, "full|" + dumpEntity(BgmPoolEntity(id = "b1", name = "Pool1", groupId = "g1", order = 2, enabled = false, createdAt = 1001L, updatedAt = 2002L)))
        rec(s01, "defaults|" + dumpEntity(BgmPoolMember(poolId = "", trackId = "")))
        rec(s01, "full|" + dumpEntity(BgmPoolMember(poolId = "b1", trackId = "t1", enabled = false)))
        rec(s01, "defaults|" + dumpEntity(BgmTrackEntity(id = "", name = "", path = "")))
        rec(s01, "full|" + dumpEntity(BgmTrackEntity(id = "t1", name = "Track1", path = "/bgm/t1.mp3", durationMs = 123456L, sizeBytes = 654321L, order = 4, enabled = false, volume = 0.5f, createdAt = 1001L, updatedAt = 2002L)))

        val s02 = "s02_book_knowledge"
        rec(s02, "defaults|" + dumpEntity(BookCharacterProfile(id = "", bookUrl = "", name = "")))
        rec(s02, "full|" + dumpEntity(BookCharacterProfile(id = "c1", bookUrl = "u1", name = "Alice", aliasesJson = "aliases-a", avatarUri = "/a.png", tagsJson = "tags-a", role = "male_lead", voiceGender = "male", voiceAgeBand = "adult", personality = "brave", summary = "sum", status = 2, source = "ai", confidence = 0.75f, schemaVersion = 2, createdAt = 1001L, updatedAt = 2002L)))
        rec(s02, "defaults|" + dumpEntity(BookCharacterEvent(id = "", bookUrl = "", characterId = "", content = "")))
        rec(s02, "full|" + dumpEntity(BookCharacterEvent(id = "e1", bookUrl = "u1", characterId = "c1", chapterIndex = 7, chapterTitle = "Ch7", eventTimeText = "Morning", content = "Event content", importance = 5, sourceTextHash = "h1", evidenceJson = "ev", source = "import", confidence = 0.5f, schemaVersion = 2, createdAt = 1001L, updatedAt = 2002L)))
        rec(s02, "defaults|" + dumpEntity(BookCharacterRelation(id = "", bookUrl = "", fromCharacterId = "", toCharacterId = "", relationType = "")))
        rec(s02, "full|" + dumpEntity(BookCharacterRelation(id = "r1", bookUrl = "u1", fromCharacterId = "c1", toCharacterId = "c2", relationType = "friend", summary = "summary", attitude = "warm", evidenceJson = "ev", chapterIndex = 3, status = 3, source = "ai", confidence = 0.25f, schemaVersion = 2, createdAt = 1001L, updatedAt = 2002L)))
        rec(s02, "defaults|" + dumpEntity(BookKnowledgeEntry(id = "", bookUrl = "", type = "", title = "", content = "")))
        rec(s02, "full|" + dumpEntity(BookKnowledgeEntry(id = "k1", bookUrl = "u1", type = "world_rule", title = "Magic", keywordsJson = "kw", content = "content", scopeStartChapter = 2, scopeEndChapter = 9, priority = 4, source = "import", confidence = 0.75f, evidenceJson = "ev", schemaVersion = 2, createdAt = 1001L, updatedAt = 2002L)))
        rec(s02, "defaults|" + dumpEntity(BookOutlineNode(id = "", bookUrl = "", nodeType = "", title = "", summary = "")))
        rec(s02, "full|" + dumpEntity(BookOutlineNode(id = "o1", bookUrl = "u1", parentId = "p1", nodeType = "arc", title = "Arc", summary = "summary", startChapterIndex = 1, endChapterIndex = 10, order = 6, source = "ai", confidence = 0.5f, schemaVersion = 2, createdAt = 1001L, updatedAt = 2002L)))
        rec(s02, dumpCompanion(BookCharacterProfile::class.java))
        rec(s02, dumpCompanion(BookKnowledgeEntry::class.java))
        rec(s02, dumpCompanion(BookOutlineNode::class.java))

        val s03 = "s03_readaloud_speech"
        rec(s03, "defaults|" + dumpEntity(ReadAloudVoiceEntity(id = "", engineType = "", displayName = "")))
        rec(s03, "full|" + dumpEntity(ReadAloudVoiceEntity(id = "v1", engineType = "cloud", engineId = "eng", speakerId = "spk", displayName = "Voice", traitsJson = "tr", emotionCatalogJson = "em", managedBy = "ai", enabled = false, available = false, excluded = true, revision = 9L, createdAt = 1001L, updatedAt = 2002L)))
        rec(s03, "defaults|" + dumpEntity(BookVoiceBindingEntity(bookUrl = "", subjectType = "", subjectId = "", voiceId = "")))
        rec(s03, "full|" + dumpEntity(BookVoiceBindingEntity(bookUrl = "u1", subjectType = "role", subjectId = "s1", voiceId = "v1", locked = true, source = "import", confidence = 0.5f, createdAt = 1001L, updatedAt = 2002L)))
        rec(s03, "defaults|" + dumpEntity(ChapterSpeechAnalysisEntity(id = "", bookUrl = "", chapterIndex = 0, contentHash = "", resolverVersion = "")))
        rec(s03, "full|" + dumpEntity(ChapterSpeechAnalysisEntity(id = "a1", bookUrl = "u1", chapterIndex = 12, contentHash = "hash", resolverVersion = "rv2", characterRevision = "cr3", status = "done", error = "err", createdAt = 1001L, updatedAt = 2002L)))
        rec(s03, "defaults|" + dumpEntity(ChapterSpeechSegmentEntity(id = "", analysisId = "", bookUrl = "", chapterIndex = 0, paragraphIndex = 0, start = 0, end = 0, chapterPosition = 0, text = "", roleType = "", source = "")))
        rec(s03, "full|" + dumpEntity(ChapterSpeechSegmentEntity(id = "seg1", analysisId = "a1", bookUrl = "u1", chapterIndex = 12, paragraphIndex = 5, start = 10, end = 50, chapterPosition = 300, text = "hello", roleType = "dialogue", characterId = "c1", characterName = "Alice", emotion = "happy", confidence = 0.75f, source = "ai", userLocked = true, createdAt = 1001L, updatedAt = 2002L)))

        val s04 = "s04_voice_pool_entities"
        rec(s04, "defaults|" + dumpEntity(VoicePoolGroupEntity(id = "", name = "")))
        rec(s04, "full|" + dumpEntity(VoicePoolGroupEntity(id = "vg1", name = "Group", parentId = "vp1", order = 5, enabled = false, createdAt = 1001L, updatedAt = 2002L)))
        rec(s04, "defaults|" + dumpEntity(VoicePoolEntity(id = "", name = "")))
        rec(s04, "full|" + dumpEntity(VoicePoolEntity(id = "v1", name = "Pool", groupId = "vg1", groupName = "Group/Sub", order = 3, enabled = false, isDefault = true, createdAt = 1001L, updatedAt = 2002L)))
        rec(s04, "defaults|" + dumpEntity(VoicePoolMember(poolId = "", voiceId = "")))
        rec(s04, "full|" + dumpEntity(VoicePoolMember(poolId = "v1", voiceId = "voice1", enabled = false)))

        val s05 = "s05_local_preferences"
        val keyCls = LocalPreferencesKeys::class.java
        var idx = 0
        for (f in keyCls.declaredFields) {
            if (!Modifier.isStatic(f.modifiers) || f.name == "INSTANCE" || f.isSynthetic) continue
            f.isAccessible = true
            val key = f.get(null) as Preferences.Key<*>
            rec(s05, "key[" + idx.toString().padStart(2, '0') + "]|" + f.name + "=" + key.name)
            idx++
        }
        val ctx = Context()
        val store = ctx.localDataStore as StubPreferencesDataStore
        rec(s05, "localDataStore|name=" + store.name)

        println(render())
    }
}
