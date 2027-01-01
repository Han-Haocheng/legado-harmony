package io.legado.app.domain.model

import io.legado.app.data.entities.BookContentProcess
import io.legado.app.domain.model.manga.MangaBubbleSource
import io.legado.app.domain.model.manga.MangaComposition
import io.legado.app.domain.model.manga.MangaInpaintEngine
import io.legado.app.domain.model.manga.MangaProductCapabilities
import io.legado.app.domain.model.manga.MangaSettingField
import io.legado.app.domain.model.manga.MangaSettingsRelevance
import io.legado.app.domain.model.manga.MangaTranslateEngine
import io.legado.app.domain.model.manga.MangaTranslationSettings
import io.legado.app.domain.model.manga.MangaLocator
import io.legado.app.domain.model.readaloud.BookVoiceBinding
import io.legado.app.domain.model.readaloud.CanonicalSpeechParagraph
import io.legado.app.domain.model.readaloud.ChapterSpeechAnalysis
import io.legado.app.domain.model.readaloud.ChapterSpeechAnalysisResult
import io.legado.app.domain.model.readaloud.ChapterSpeechSegment
import io.legado.app.domain.model.readaloud.CharacterPerformanceProfile
import io.legado.app.domain.model.readaloud.HttpTtsCatalogDraft
import io.legado.app.domain.model.readaloud.HttpTtsEmotionDraft
import io.legado.app.domain.model.readaloud.HttpTtsSpeakerDraft
import io.legado.app.domain.model.readaloud.ReadAloudEngineSelection
import io.legado.app.domain.model.readaloud.ReadAloudVoice
import io.legado.app.domain.model.readaloud.SpeakerCharacter
import io.legado.app.domain.model.readaloud.SpeechAnalysisMode
import io.legado.app.domain.model.readaloud.SpeechAnalysisStatus
import io.legado.app.domain.model.readaloud.SpeechPlanItem
import io.legado.app.domain.model.readaloud.SpeechResolutionSource
import io.legado.app.domain.model.readaloud.SpeechRoleType
import io.legado.app.domain.model.readaloud.SpeechSegmentDraft
import io.legado.app.domain.model.readaloud.SpeechVoiceSelection
import io.legado.app.domain.model.readaloud.VoiceCatalogEntry

/**
 * domain 批 2 的 JVM golden harness —— 只产证据，不含被测逻辑。
 * 6 个场景：MatchMode / BookshelfConflict / MangaSettingsRelevance / HttpTtsCatalogDraft /
 * ReadAloudSpeechModels / BookContentProcessEngine，全部走上游 pin 2e2c63c3 真身。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) out.append(BQ).append(Q)
            else if (code == 0x5C) out.append(BQ).append(BQ)
            else if (code < 0x20) out.append(BQ).append('u').append("%04x".format(code))
            else out.append(c)
        }
        return out.toString()
    }

    private fun quote(s: String): String = Q + s + Q

    private fun disp(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            when {
                code == 0x5C -> out.append("\\\\")
                code == 0x0A -> out.append("\\n")
                code == 0x0D -> out.append("\\r")
                code == 0x09 -> out.append("\\t")
                code >= 0x20 && code < 0x7F -> out.append(c)
                else -> out.append("\\u").append("%04x".format(code))
            }
        }
        return out.toString()
    }

    private fun dispOrNull(s: String?): String = if (s == null) "null" else disp(s)

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append('{').append(quote("scenario")).append(':').append(quote(esc(name)))
            sb.append(',').append(quote("pages")).append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append(quote("text")).append(':').append(quote(esc(row))).append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    private fun pct(value: Float): Int = (value * 100f).toInt()

    private fun voiceFields(v: ReadAloudVoice): String =
        listOf(v.id, v.engineType, v.engineId, v.speakerId, v.displayName, v.traitsJson, v.emotionCatalogJson,
            v.managedBy, v.enabled.toString(), v.available.toString(), v.excluded.toString(), v.revision.toString())
            .joinToString("|")

    private fun summaryFields(s: ConflictBookSummary): String =
        listOf(disp(s.bookUrl), disp(s.name), disp(s.author), dispOrNull(s.coverUrl), dispOrNull(s.customCoverUrl),
            disp(s.origin), disp(s.sourceName), s.totalChapterNum.toString(), dispOrNull(s.latestChapterTitle),
            dispOrNull(s.displayCover)).joinToString("|")

    private fun roleValues(): String = listOf(SpeechRoleType.Narrator, SpeechRoleType.Character,
        SpeechRoleType.Thought, SpeechRoleType.Unknown).joinToString(",") { it.name + ":" + it.storageValue }
    private fun resolutionValues(): String = listOf(SpeechResolutionSource.Rule, SpeechResolutionSource.Local,
        SpeechResolutionSource.Ai, SpeechResolutionSource.User, SpeechResolutionSource.Fallback)
        .joinToString(",") { it.name + ":" + it.storageValue }
    private fun statusValues(): String = listOf(SpeechAnalysisStatus.Pending, SpeechAnalysisStatus.Running,
        SpeechAnalysisStatus.Success, SpeechAnalysisStatus.Partial, SpeechAnalysisStatus.Failed)
        .joinToString(",") { it.name + ":" + it.storageValue }
    private fun modeValues(): String = listOf(SpeechAnalysisMode.Rule, SpeechAnalysisMode.RuleWithAi,
        SpeechAnalysisMode.AiUnderstanding).joinToString(",") { it.name + ":" + it.storageValue }

    private fun settings(
        locator: MangaLocator = MangaLocator.AI,
        composition: MangaComposition = MangaComposition.SMART,
        textEngine: MangaTranslateEngine = MangaTranslateEngine.AI,
        ocrModelId: String = "",
        inpaintEngine: MangaInpaintEngine = MangaInpaintEngine.BUILTIN,
        bubbleSource: MangaBubbleSource = MangaBubbleSource.DEVICE,
    ): MangaTranslationSettings = MangaTranslationSettings(
        locator = locator, composition = composition, textEngine = textEngine,
        ocrModelId = ocrModelId, inpaintEngine = inpaintEngine, bubbleSource = bubbleSource,
    )

    private val probeFields = listOf(
        MangaSettingField.LOCATOR, MangaSettingField.OCR_MODEL, MangaSettingField.LOCAL_OCR_ENGINE,
        MangaSettingField.CLOUD_OCR, MangaSettingField.OCR_OPTIONS, MangaSettingField.TEXT_MODEL,
        MangaSettingField.REASONING_LEVEL, MangaSettingField.INPAINT_ENGINE, MangaSettingField.BUBBLE_SOURCE,
        MangaSettingField.IMAGE_MODEL, MangaSettingField.FONT_SCALE,
    )

    private fun mangaRows(label: String, relevance: MangaSettingsRelevance) {
        val s = "s03_manga_settings_relevance"
        rec(s, label + ".ignored=" + relevance.ignored.entries.sortedBy { it.key.name }
            .joinToString(",") { it.key.name + ":" + it.value.name })
        rec(s, label + ".degraded=" + relevance.degraded.entries.sortedBy { it.key.name }
            .joinToString(",") { it.key.name + ":" + it.value.name })
        rec(s, label + ".isActive=" + probeFields.joinToString(",") { it.name + ":" + relevance.isActive(it) })
        rec(s, label + ".inactiveOf=" + relevance.inactiveOf(probeFields).entries.joinToString(";") { e ->
            e.key.name + ":" + e.value.joinToString("+") { it.name } })
        rec(s, label + ".degradedOf=" + relevance.degradedOf(probeFields).entries.joinToString(";") { e ->
            e.key.name + ":" + e.value.joinToString("+") { it.name } })
    }

    private fun anchorJson(selectedText: String, chapterPosition: Int? = null, chapterIndex: Int = 0,
        contextBefore: String = "", contextAfter: String = "", normalizedTextHash: String = ""): String {
        val cp = if (chapterPosition == null) "null" else chapterPosition.toString()
        return "{\"chapterIndex\":" + chapterIndex + ",\"chapterPosition\":" + cp + ",\"selectedText\":" + quote(selectedText) + ",\"contextBefore\":" + quote(contextBefore) + ",\"contextAfter\":" + quote(contextAfter) + ",\"normalizedTextHash\":" + quote(normalizedTextHash) + "}"
    }

    private fun actionJson(type: String, replacement: String? = null, text: String? = null): String {
        val repl = if (replacement == null) "null" else quote(replacement)
        val txt = if (text == null) "null" else quote(text)
        return "{\"type\":" + quote(type) + ",\"replacement\":" + repl + ",\"text\":" + txt + "}"
    }

    private fun proc(id: String, anchorJson: String, actionJson: String = "", kind: String = "replace",
        enabled: Boolean = true, status: Int = BookContentProcess.STATUS_ACTIVE,
        stage: String = BookContentProcess.STAGE_CONTENT): BookContentProcess = BookContentProcess(
        id = id, bookUrl = "book-1", kind = kind, stage = stage, anchorJson = anchorJson,
        actionJson = actionJson, enabled = enabled, status = status,
    )

    private fun applyRow(tag: String, content: String, processes: List<BookContentProcess>) {
        val calls = mutableListOf<String>()
        val result = BookContentProcessEngine.apply(content, processes) { start, end, repl ->
            calls.add(start.toString() + ":" + end.toString() + ":" + disp(repl))
        }
        rec("s06_book_content_process_engine", tag + "=text:" + disp(result.text) + "|effective:" + result.effectiveProcesses.joinToString("+") { it.id } + "|calls:" + calls.joinToString(","))
    }

    private fun rangeRow(tag: String, content: String, anchor: TextProcessAnchor) {
        val r = BookContentProcessEngine.resolveRange(content, anchor)
        rec("s06_book_content_process_engine", tag + "=" + if (r == null) "null" else (r.first.toString() + ".." + r.last.toString()))
    }

    private fun normRow(tag: String, input: String) {
        rec("s06_book_content_process_engine", "normalize." + tag + "=" + disp(BookContentProcessEngine.normalizeProcessText(input)))
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 MatchMode
        run {
            rec("s01_match_mode", "value.DEFAULT=" + MatchMode.DEFAULT.value)
            rec("s01_match_mode", "value.EXACT=" + MatchMode.EXACT.value)
            for (v in listOf(-1, 0, 1, 2, 99)) {
                rec("s01_match_mode", "of(" + v + ")=" + MatchMode.of(v).name)
            }
        }
        // s02 BookshelfConflict
        run {
            val a = ConflictBookSummary("u1", "书一", "作者甲", "coverA", "customA", "o1", "源一", 12, "第一章")
            val b = ConflictBookSummary("u2", "书二", "", "coverB", "   ", "o2", "源二")
            val c = ConflictBookSummary("u3", "书三", "", null, null, "o3", "源三")
            val d = ConflictBookSummary("u4", "书四", "", "", null, "o4", "源四")
            val e = ConflictBookSummary("u5", "书五", "", "coverE", "", "o5", "源五")
            rec("s02_bookshelf_conflict", "a=" + summaryFields(a))
            rec("s02_bookshelf_conflict", "b=" + summaryFields(b))
            rec("s02_bookshelf_conflict", "c=" + summaryFields(c))
            rec("s02_bookshelf_conflict", "d=" + summaryFields(d))
            rec("s02_bookshelf_conflict", "e=" + summaryFields(e))
            val conflict = BookshelfConflict(a, listOf(b, c))
            rec("s02_bookshelf_conflict", "conflict.incoming=" + summaryFields(conflict.incoming))
            rec("s02_bookshelf_conflict", "conflict.candidates=" + conflict.candidates.size.toString() + ":" + conflict.candidates.joinToString(";") { summaryFields(it) })
        }
        // s03 MangaSettingsRelevance
        run {
            mangaRows("default", MangaSettingsRelevance.of(settings(), MangaProductCapabilities(true)))
            mangaRows("aiPage", MangaSettingsRelevance.of(settings(composition = MangaComposition.AI_PAGE), MangaProductCapabilities(true)))
            mangaRows("localPatchGoogle", MangaSettingsRelevance.of(
                settings(locator = MangaLocator.LOCAL, composition = MangaComposition.PATCH,
                    textEngine = MangaTranslateEngine.GOOGLE, ocrModelId = "m1"), MangaProductCapabilities(true)))
            mangaRows("cloudAiRepairFollow", MangaSettingsRelevance.of(
                settings(locator = MangaLocator.CLOUD, composition = MangaComposition.AI_REPAIR,
                    textEngine = MangaTranslateEngine.FOLLOW_SETTINGS, ocrModelId = "m1"), MangaProductCapabilities(true)))
            mangaRows("aiRegionFused", MangaSettingsRelevance.of(
                settings(composition = MangaComposition.AI_REGION), MangaProductCapabilities(true)))
            mangaRows("aiPatchOcrExplicit", MangaSettingsRelevance.of(
                settings(composition = MangaComposition.PATCH, ocrModelId = "m2"), MangaProductCapabilities(true)))
            mangaRows("localSmartFollow", MangaSettingsRelevance.of(
                settings(locator = MangaLocator.LOCAL, composition = MangaComposition.SMART,
                    textEngine = MangaTranslateEngine.FOLLOW_SETTINGS), MangaProductCapabilities(true)))
            val storedLocal = settings(locator = MangaLocator.LOCAL, inpaintEngine = MangaInpaintEngine.LAMA,
                bubbleSource = MangaBubbleSource.DEVICE)
            mangaRows("noLocalEngineDegraded", MangaSettingsRelevance.of(settings(), MangaProductCapabilities(false), storedLocal))
            val storedClean = settings(inpaintEngine = MangaInpaintEngine.BUILTIN, bubbleSource = MangaBubbleSource.AI)
            mangaRows("noLocalEngineClean", MangaSettingsRelevance.of(settings(), MangaProductCapabilities(false), storedClean))
            mangaRows("noLocalEngineDefaultStored", MangaSettingsRelevance.of(settings(), MangaProductCapabilities(false)))
            mangaRows("aiPageNoLocal", MangaSettingsRelevance.of(
                settings(composition = MangaComposition.AI_PAGE), MangaProductCapabilities(false), storedLocal))
            mangaRows("aiRegionNoLocal", MangaSettingsRelevance.of(
                settings(composition = MangaComposition.AI_REGION), MangaProductCapabilities(false), storedLocal))
        }
        // s04 HttpTtsCatalogDraft
        run {
            val empty = HttpTtsCatalogDraft()
            rec("s04_http_tts_catalog_draft", "empty=" + empty.isEmpty.toString())
            val sp1 = HttpTtsSpeakerDraft(speakerName = "speakerA", toneID = "tone1")
            rec("s04_http_tts_catalog_draft", "speakerDefault=" + disp(sp1.speakerName) + "|" + disp(sp1.toneID) + "|" + sp1.tags.joinToString("+"))
            val sp2 = HttpTtsSpeakerDraft(speakerName = "speakerB", toneID = "tone2", tags = listOf("t1", "t2"))
            rec("s04_http_tts_catalog_draft", "speakerTags=" + disp(sp2.speakerName) + "|" + disp(sp2.toneID) + "|" + sp2.tags.joinToString("+"))
            val em = HttpTtsEmotionDraft(emotionName = "开心", emotionTag = "happy")
            rec("s04_http_tts_catalog_draft", "emotion=" + disp(em.emotionName) + "|" + disp(em.emotionTag))
            val d1 = HttpTtsCatalogDraft(speakers = listOf(sp1))
            rec("s04_http_tts_catalog_draft", "draft1=" + d1.isEmpty.toString() + "|" + d1.speakers.size + "|" + d1.emotions.size)
            val d2 = HttpTtsCatalogDraft(emotions = listOf(em))
            rec("s04_http_tts_catalog_draft", "draft2=" + d2.isEmpty.toString() + "|" + d2.speakers.size + "|" + d2.emotions.size)
            val d3 = HttpTtsCatalogDraft(speakers = listOf(sp1, sp2), emotions = listOf(em, HttpTtsEmotionDraft("难过", "sad")))
            rec("s04_http_tts_catalog_draft", "draft3=" + d3.isEmpty.toString() + "|" + d3.speakers.size + "|" + d3.emotions.size)
            rec("s04_http_tts_catalog_draft", "draft3.emotion1=" + disp(d3.emotions[1].emotionName) + "|" + disp(d3.emotions[1].emotionTag))
        }
        // s05 ReadAloudSpeechModels
        run {
            val s = "s05_readaloud_speech_models"
            rec(s, "SpeechRoleType.values=" + roleValues())
            for (v in listOf("narrator", "character", "thought", "unknown", "Narrator", "bogus", "")) {
                rec(s, "SpeechRoleType.fromStorage(" + disp(v) + ")=" + SpeechRoleType.fromStorage(v).name)
            }
            rec(s, "SpeechResolutionSource.values=" + resolutionValues())
            for (v in listOf("rule", "local", "ai", "user", "fallback", "bogus", "", "Rule")) {
                rec(s, "SpeechResolutionSource.fromStorage(" + disp(v) + ")=" + SpeechResolutionSource.fromStorage(v).name)
            }
            rec(s, "SpeechAnalysisStatus.values=" + statusValues())
            for (v in listOf("pending", "running", "success", "partial", "failed", "bogus", "")) {
                rec(s, "SpeechAnalysisStatus.fromStorage(" + disp(v) + ")=" + SpeechAnalysisStatus.fromStorage(v).name)
            }
            rec(s, "SpeechAnalysisMode.values=" + modeValues())
            for (v in listOf("rule", "rule_with_ai", "ai_understanding", "bogus", "")) {
                rec(s, "SpeechAnalysisMode.fromStorage(" + disp(v) + ")=" + SpeechAnalysisMode.fromStorage(v).name)
            }
            rec(s, "ReadAloudVoice.constants=" + listOf(ReadAloudVoice.ENGINE_SYSTEM, ReadAloudVoice.ENGINE_HTTP,
                ReadAloudVoice.ENGINE_CLOUD, ReadAloudVoice.MANAGED_BY_USER, ReadAloudVoice.MANAGED_BY_CONFIGURED_TTS,
                ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG).joinToString("|"))
            val vDefault = ReadAloudVoice(id = "v1", engineType = "http", engineId = "e1", speakerId = "s1", displayName = "V1")
            rec(s, "voice.default=" + voiceFields(vDefault))
            val v2 = ReadAloudVoice(id = "v2", engineType = "http", engineId = "e1", speakerId = "s1", displayName = "V2")
            val v = v2.copy(traitsJson = "[\"a\"]", emotionCatalogJson = "[\"e\"]",
                managedBy = ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG, enabled = false, available = false,
                excluded = true, revision = 5L, createdAt = 100L, updatedAt = 200L)
            val copy = v.copy()
            val changed = v.copy(displayName = "V3")
            rec(s, "voice.copy=" + voiceFields(copy))
            rec(s, "voice.changedDisplayName=" + disp(changed.displayName))
            rec(s, "voice.copyIndependent=" + ((copy.displayName == "V2") && (changed.displayName == "V3") && (copy.excluded)))
            val sel = ReadAloudEngineSelection(engineType = "system", engineId = "e1")
            rec(s, "engineSelection.default=" + listOf(sel.engineType, sel.engineId, sel.speakerId, sel.displayName).joinToString("|"))
            val ceDefault = VoiceCatalogEntry(engineType = "http", engineId = "e1", displayName = "N1")
            rec(s, "catalogEntry.default=" + listOf(ceDefault.engineType, ceDefault.engineId, ceDefault.speakerId,
                ceDefault.displayName, ceDefault.traitsJson, ceDefault.emotionCatalogJson,
                ceDefault.sourceRevision.toString(), ceDefault.managedBy).joinToString("|"))
            val ceExplicit = VoiceCatalogEntry(engineType = "http", engineId = "e2", speakerId = "s2", displayName = "N2",
                traitsJson = "T", emotionCatalogJson = "E", sourceRevision = 9L,
                managedBy = ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG)
            rec(s, "catalogEntry.explicit=" + listOf(ceExplicit.engineType, ceExplicit.engineId, ceExplicit.speakerId,
                ceExplicit.displayName, ceExplicit.traitsJson, ceExplicit.emotionCatalogJson,
                ceExplicit.sourceRevision.toString(), ceExplicit.managedBy).joinToString("|"))
            rec(s, "bookVoiceBinding.constants=" + listOf(BookVoiceBinding.SUBJECT_CHARACTER, BookVoiceBinding.SUBJECT_NARRATOR,
                BookVoiceBinding.SUBJECT_UNKNOWN_MALE, BookVoiceBinding.SUBJECT_UNKNOWN_FEMALE,
                BookVoiceBinding.SUBJECT_MALE_LEAD, BookVoiceBinding.SUBJECT_FEMALE_LEAD,
                BookVoiceBinding.SUBJECT_MALE_SUPPORTING, BookVoiceBinding.SUBJECT_FEMALE_SUPPORTING,
                BookVoiceBinding.SUBJECT_UNKNOWN, BookVoiceBinding.SOURCE_USER, BookVoiceBinding.SOURCE_AUTO,
                BookVoiceBinding.SOURCE_IMPORT).joinToString("|"))
            val bvb = BookVoiceBinding(bookUrl = "u", subjectType = "character", subjectId = "c1", voiceId = "v1")
            rec(s, "bookVoiceBinding.default=" + listOf(bvb.bookUrl, bvb.subjectType, bvb.subjectId, bvb.voiceId,
                bvb.locked.toString(), bvb.source, pct(bvb.confidence).toString()).joinToString("|"))
            val analysis = ChapterSpeechAnalysis(id = "a1", bookUrl = "u", chapterIndex = 3, contentHash = "h",
                resolverVersion = "r", characterRevision = "c", status = SpeechAnalysisStatus.Pending)
            rec(s, "analysis.default=" + listOf(analysis.id, analysis.bookUrl, analysis.chapterIndex.toString(),
                analysis.contentHash, analysis.resolverVersion, analysis.characterRevision, analysis.status.name,
                analysis.error).joinToString("|"))
            val seg = ChapterSpeechSegment(id = "g1", analysisId = "a1", bookUrl = "u", chapterIndex = 3,
                paragraphIndex = 2, start = 4, end = 8, chapterPosition = 10, text = "正文",
                roleType = SpeechRoleType.Narrator, source = SpeechResolutionSource.Rule, createdAt = 0L, updatedAt = 0L)
            rec(s, "segment.default=" + segmentFields(seg))
            val seg2 = ChapterSpeechSegment(id = "g2", analysisId = "a1", bookUrl = "u", chapterIndex = 3,
                paragraphIndex = 2, start = 4, end = 9, chapterPosition = 10, text = "台词",
                roleType = SpeechRoleType.Character, characterId = "c1", characterName = "角色", emotion = "happy",
                voiceEffect = "fx", confidence = 0.75f, source = SpeechResolutionSource.Local, userLocked = true,
                createdAt = 0L, updatedAt = 0L)
            rec(s, "segment.explicit=" + segmentFields(seg2))
            val para = CanonicalSpeechParagraph(index = 2, text = "文本", chapterPosition = 10)
            rec(s, "paragraph=" + listOf(para.index.toString(), disp(para.text), para.chapterPosition.toString()).joinToString("|"))
            val draft = SpeechSegmentDraft(paragraphIndex = 1, start = 2, end = 5, chapterPosition = 7,
                text = "abc", roleType = SpeechRoleType.Character, confidence = 0.5f)
            rec(s, "segmentDraft.default=" + listOf(draft.paragraphIndex.toString(), draft.start.toString(),
                draft.end.toString(), draft.chapterPosition.toString(), disp(draft.text), draft.roleType.name,
                pct(draft.confidence).toString(), disp(draft.emotion), draft.source.name).joinToString("|"))
            val emptySel = SpeechVoiceSelection()
            rec(s, "voiceSelection.default=" + textOrNull(emptySel.voice?.id) + "|" + emptySel.fallbackVoices.size);
            val selExplicit = SpeechVoiceSelection(voice = v2, fallbackVoices = listOf(v2))
            rec(s, "voiceSelection.explicit=" + textOrNull(selExplicit.voice?.id) + "|" + selExplicit.fallbackVoices.size + "|" + selExplicit.fallbackVoices.joinToString("+") { it.id })
            val item = SpeechPlanItem(segment = seg, voice = v2, fallbackVoices = listOf(v2))
            rec(s, "planItem=" + listOf(seg.id, textOrNull(item.voice?.id), item.fallbackVoices.size.toString(),
                textOrNull(item.characterPerformance?.characterId), disp(item.soundEffect)).joinToString("|"))
            val profile = CharacterPerformanceProfile(characterId = "c1")
            rec(s, "performanceProfile.default=" + listOf(profile.characterId, disp(profile.role), profile.voiceGender,
                profile.voiceAgeBand, disp(profile.personality), profile.updatedAt.toString()).joinToString("|"))
            val speaker = SpeakerCharacter(id = "c1", name = "甲乙")
            rec(s, "speakerCharacter.default=" + listOf(speaker.id, disp(speaker.name), speaker.aliases.size.toString(),
                disp(speaker.role), speaker.voiceGender, speaker.voiceAgeBand, speaker.updatedAt.toString()).joinToString("|"))
            val result = ChapterSpeechAnalysisResult(analysis = analysis, segments = listOf(seg), fromCache = false,
                characterPerformances = listOf(profile))
            rec(s, "analysisResult=" + listOf(result.analysis.id, result.segments.size.toString(), result.fromCache.toString(),
                result.characterPerformances.size.toString(),
                result.characterPerformances.joinToString("+") { it.characterId }).joinToString("|"))
        }
        // s06 BookContentProcessEngine
        run {
            applyRow("emptyContent", "", listOf(proc("p1", anchorJson("a", 0), actionJson("replace", "b"))))
            applyRow("emptyProcesses", "a", emptyList())
            applyRow("replace", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("replace", "there"))))
            applyRow("delete", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("delete"))))
            applyRow("insertBefore", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("insert_before", text = "big "))))
            applyRow("insertAfter", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("insert_after", text = "!"))))
            applyRow("replaceNormalized", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("replace", "  new\n  line  "))))
            applyRow("disabled", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("replace", "X"), enabled = false)))
            applyRow("statusDisabled", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("replace", "X"), status = BookContentProcess.STATUS_DISABLED)))
            applyRow("stageStyle", "hello world", listOf(proc("p1", anchorJson("world", 6), actionJson("replace", "X"), stage = "style")))
            applyRow("noMatch", "hello world", listOf(proc("p1", anchorJson("absent", 0), actionJson("replace", "X"))))
            applyRow("nearestOccurrence", "cat dog cat bird cat", listOf(proc("p1", anchorJson("cat", 10), actionJson("replace", "X"))))
            applyRow("nullPosition", "cat dog cat bird cat", listOf(proc("p1", anchorJson("cat", null), actionJson("replace", "X"))))
            applyRow("normalizedWhitespace", "Hello   World  again", listOf(proc("p1", anchorJson("Hello World", 0), actionJson("replace", "X"))))
            applyRow("deleteMultiple", "aXbXc", listOf(proc("p1", anchorJson("X", 0), actionJson("delete")), proc("p2", anchorJson("X", 0), actionJson("delete"))))
            applyRow("sequence", "a b c", listOf(proc("p1", anchorJson("b", 2), actionJson("replace", "B")), proc("p2", anchorJson("B", 2), actionJson("insert_after", text = "!"))))
            applyRow("underline", "alpha beta", listOf(proc("p1", anchorJson("beta", 6), "", kind = BookContentProcess.KIND_USER_UNDERLINE)))
            applyRow("highlightBlank", "alpha beta", listOf(proc("p1", anchorJson("   ", 0), "", kind = BookContentProcess.KIND_USER_HIGHLIGHT)))
            applyRow("underlineUseHtml", "x <usehtml> y", listOf(proc("p1", anchorJson("zzz", 0), "", kind = BookContentProcess.KIND_USER_UNDERLINE)))
            applyRow("highlightNoMatch", "alpha beta", listOf(proc("p1", anchorJson("gamma", 5), "", kind = BookContentProcess.KIND_USER_HIGHLIGHT)))
            applyRow("badAnchorJson", "abc", listOf(proc("p1", "{oops", actionJson("replace", "X"))))
            applyRow("badActionJson", "abc", listOf(proc("p1", anchorJson("b", 1), "{oops")))
            applyRow("unknownAction", "abc", listOf(proc("p1", anchorJson("b", 1), actionJson("move", "X"))))
            applyRow("anchorWithSurroundingSpaces", "abc target def", listOf(proc("p1", anchorJson("  target  ", 0), actionJson("replace", "T"))))
            applyRow("actionReplaceEmpty", "abc", listOf(proc("p1", anchorJson("b", 0), actionJson("replace", ""))))
            applyRow("deleteWhitespaceNormalized", "a  b", listOf(proc("p1", anchorJson("a b", 0), actionJson("delete"))))
            rangeRow("resolve.hit", "foo bar foo baz foo", TextProcessAnchor(chapterIndex = 0, selectedText = "foo", chapterPosition = 9, normalizedTextHash = ""))
            rangeRow("resolve.null", "foo", TextProcessAnchor(chapterIndex = 0, selectedText = "bar", chapterPosition = null, normalizedTextHash = ""))
            rangeRow("resolve.trim", "abc target def", TextProcessAnchor(chapterIndex = 0, selectedText = "  target  ", chapterPosition = null, normalizedTextHash = ""))
            rangeRow("resolve.normalized", "Hello   World  again", TextProcessAnchor(chapterIndex = 0, selectedText = "Hello World", chapterPosition = 0, normalizedTextHash = ""))
            rangeRow("resolve.emptyText", "abc", TextProcessAnchor(chapterIndex = 0, selectedText = "   ", chapterPosition = 0, normalizedTextHash = ""))
            normRow("basic", "  a  \n  b  ")
            normRow("fullwidth", "\t a \t\n\u3000b\u3000")
            normRow("nul", "a\u0000b")
            normRow("nbsp", "\u00A0a\u00A0")
            normRow("emspace", "\u2003a\u2003")
            normRow("linesep", "\u2028a\u2028")
            normRow("trailingNewline", "\na\n")
            normRow("crlf", "a\r\nb")
            normRow("empty", "")
            normRow("spaces", "   ")
            normRow("blankLine", "a\n\nb")
            normRow("fullwidthBoth", "\u3000a\u3000")
            normRow("spaceThenNbsp", " a\u00A0")
        }
        print(render())
    }

    private fun textOrNull(value: String?): String = if (value == null) "null" else disp(value)

    private fun segmentFields(g: ChapterSpeechSegment): String = listOf(
        dispatch(g.id), g.analysisId, g.bookUrl, g.chapterIndex.toString(), g.paragraphIndex.toString(),
        g.start.toString(), g.end.toString(), g.chapterPosition.toString(), disp(g.text), g.roleType.name,
        g.characterId ?: "null", disp(g.characterName), disp(g.emotion), disp(g.voiceEffect),
        pct(g.confidence).toString(), g.source.name, g.userLocked.toString(), g.createdAt.toString(),
        g.updatedAt.toString(),
    ).joinToString("|")

    private fun dispatch(value: String): String = value
}
