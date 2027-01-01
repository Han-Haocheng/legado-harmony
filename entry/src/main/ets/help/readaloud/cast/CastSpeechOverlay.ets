import { CastCharacter } from '../../../data/entities/CastCharacter';
import { ChapterRoleAssignmentDao } from '../../../data/dao/ChapterRoleAssignmentDao';
import { BookDao } from '../../../data/dao/BookDao';
import { CastMarkers, CastQuoteTracker } from '../../../feature/reader/core/cast/CastMarkers';
import { CastSyntaxStore } from '../../../feature/reader/core/cast/CastSyntaxStore';
import { CastAssignmentStore } from './CastAssignmentStore';
import { CastVoicePicker } from './CastVoicePicker';
import { CastProfileMirror } from './CastProfileMirror';
import { RegexCastRuleStore, RegexCastEffect } from './RegexCastRuleStore';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { RegexCastPart, regexCastSplit, mergeSound } from './RegexCastSplitter';
import { ReadAloudVoice, CanonicalSpeechParagraph, SpeechPlanItem, SpeechRoleType, ChapterSpeechSegment } from '../../../model/audio/ReadAloudTypes';
import { BookVoiceBinding } from '../../../domain/model/readaloud/BookVoiceBinding';
import { Logger } from '../../../utils/AppLog';

/**
 * CastSpeechOverlay —— 上游 help/readaloud/cast/CastSpeechOverlay.kt（471 行，object）逐项复刻。
 * 多角色朗读的分配覆盖层：已分配的引号段用那个角色的音色读，其余一律旁白。
 *
 * 归属权威是分配表（chapter_role_assignments）注入正文的标记；官方链路负责切分，
 * 这里只把「谁念哪一段」换成用户的分配。
 *
 * 开关口径：「多角色朗读」决定分配发不发生效；「多角色分配」决定正文里有没有标记。
 * 本层只读标记、绝不自己补标记。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb + Koin -> 构造注入；
 * ReadAloudVoiceGateway（上游 domain/gateway）-> OverlayVoicePort（getEnabledVoices/
 * getBinding 窄接口；产品 gateway 面 import 属接线卡）；ReadConfig.useMultiSpeaker ->
 * OverlayGatePort；isBlankReadAloudUnit（feature/reader/core/readaloud 未移植）->
 * 本文件 isBlankReadAloudUnit 同表达式（CastMarkers.strip().isBlank()）；
 * SpeechPlanItem/ChapterSpeechSegment 的 data class copy -> 手写 copyOf。
 */

/** 上游 ReadAloudVoiceGateway.getBinding 的窄返回：绑定只取音色 id。 */
export interface OverlayVoiceBinding {
  voiceId: string;
}

/** 平台替身：上游 ReadAloudVoiceGateway 的朗读侧窄接口。 */
export interface OverlayVoicePort {
  /** 启用的音色（id → ReadAloudVoice）。 */
  getEnabledVoices(): Promise<ReadAloudVoice[]>;
  /** 主体（旁白/角色）的绑定音色；无绑定 null。 */
  getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<OverlayVoiceBinding | null>;
}

/** 平台替身：上游 ReadConfig.useMultiSpeaker 开关。 */
export interface OverlayGatePort {
  useMultiSpeaker(): boolean;
}

/** 上游 Span（internal data class）：一段已分配对话的朗读范围。 */
export class OverlaySpan {
  start: number = 0;
  end: number = 0;
  name: string = '';
  pool: string = '';
  ordinal: number = -1;
  effect: string = '';
}

/** 上游 Piece（internal data class）：单元内一段同一说话人的范围。 */
export class OverlayPiece {
  start: number = 0;
  text: string = '';
  span: OverlaySpan | null = null;
}

/** 上游 Open（private class）：栈里一对未闭合引号。 */
class OverlayOpen {
  close: string = '';
  at: number = 0;
  markerParagraph: number | null = null;
  markerIndex: number | null = null;
  ordinal: number = -1;
}

/** 上游 ANCHOR/Piece 内部结构：piecesOf 的返回块。 */
class WorkPiece {
  start: number = 0;
  text: string = '';
  span: OverlaySpan | null = null;
}

/** 上游 apply 内闭包计数器（闭包捕获重赋值 → 显式类字段）。 */
class OverlayCounters {
  voiced: number = 0;
  regexVoiced: number = 0;
  regexMuted: number = 0;
  sample: string = '';
}

/** 上游 isBlankReadAloudUnit（ReaderReadAloudChapter.kt:182，扩展函数）：strip 后全空。 */
export function isBlankReadAloudUnit(text: string): boolean {
  return CastMarkers.strip(text).trim() === '';
}

export class CastSpeechOverlay {
  private readonly chapterRoleAssignmentDao: ChapterRoleAssignmentDao;
  private readonly bookDao: BookDao;
  private readonly castCharacterDao: CastCharacterDao;
  private readonly voicePicker: CastVoicePicker;
  private readonly regexCastRuleStore: RegexCastRuleStore;
  private readonly voicePort: OverlayVoicePort;
  private readonly gate: OverlayGatePort;

  constructor(chapterRoleAssignmentDao: ChapterRoleAssignmentDao, bookDao: BookDao,
    castCharacterDao: CastCharacterDao, voicePicker: CastVoicePicker,
    regexCastRuleStore: RegexCastRuleStore, voicePort: OverlayVoicePort, gate: OverlayGatePort) {
    this.chapterRoleAssignmentDao = chapterRoleAssignmentDao;
    this.bookDao = bookDao;
    this.castCharacterDao = castCharacterDao;
    this.voicePicker = voicePicker;
    this.regexCastRuleStore = regexCastRuleStore;
    this.voicePort = voicePort;
    this.gate = gate;
  }

  /**
   * 上游 apply(bookUrl, chapterIndex, paragraphs, plan)：把计划按分配/正则角色重写。
   * 返回重写后的播放队列（不发声单元已按同一口径丢掉）。
   */
  async apply(bookUrl: string, chapterIndex: number,
    paragraphs: CanonicalSpeechParagraph[], plan: SpeechPlanItem[]): Promise<SpeechPlanItem[]> {
    if (plan.length === 0) return plan;
    // 正则角色独立于多角色分配：不认引号、不查分配表，「多角色朗读」关着时也生效
    let effects: RegexCastEffect[] = [];
    try {
      const book = await this.bookDao.getBook(bookUrl);
      if (book !== null) { effects = await this.regexCastRuleStore.effectsFor(book); }
    } catch (error) { effects = []; }
    const multiRole = this.gate.useMultiSpeaker();
    if (!multiRole && effects.length === 0) { return CastSpeechOverlay.dropSilentUnits(plan)[0]; }
    // 段级变声器按引号序号存在分配表里
    let effectsOfQuote = new Map<number, string>();
    if (paragraphs.length > 0 && multiRole) {
      const rows = await this.chapterRoleAssignmentDao.getForChapter(bookUrl, chapterIndex);
      for (const row of rows) {
        if (row.voiceEffect !== '') { effectsOfQuote.set(row.quoteOrdinal, row.voiceEffect); }
      }
    }
    const spans = multiRole ? CastSpeechOverlay.spansOf(paragraphs, effectsOfQuote) : [];
    if (spans.length === 0 && effects.length === 0) {
      const pair = CastSpeechOverlay.dropSilentUnits(plan);
      Logger.warn('多角色朗读: 第' + (chapterIndex + 1) + '章正文里没有角色标记（未开「多角色分配」或本章未分配），整章按旁白读；丢掉 ' + pair[1] + ' 个不发声单元');
      return pair[0];
    }
    let voices: Map<string, ReadAloudVoice> = new Map();
    try {
      const enabled = await this.voicePort.getEnabledVoices();
      voices = new Map<string, ReadAloudVoice>();
      for (const voice of enabled) { voices.set(voice.id, voice); }
    } catch (error) { return CastSpeechOverlay.dropSilentUnits(plan)[0]; }
    const characters = await this.castCharacterDao.getByBook(bookUrl);
    const narrator = await this.bindingVoice(bookUrl, BookVoiceBinding.SUBJECT_NARRATOR, voices);
    const picked = new Map<string, CastCharacter>();
    const counters = new OverlayCounters();
    const result: SpeechPlanItem[] = [];
    let carrySound = '';
    for (const item of plan) {
      for (const piece of CastSpeechOverlay.piecesOf(item, spans)) {
        const parts = effects.length === 0
          ? [new RegexCastPart(piece.start, piece.text, null, '')]
          : (() => {
            const split = regexCastSplit(piece.start, piece.text, CastMarkers.blank(piece.text), effects);
            carrySound = mergeSound(carrySound, split.trailingSound);
            return split.parts;
          })();
        for (const part of parts) {
          const built = await this.speechFor(item, part, piece.span, multiRole, voices, narrator,
            characters, picked, counters, bookUrl);
          if (part.voiceId !== null && voices.has(part.voiceId)) { counters.regexVoiced += 1; }
          if (part.sound !== '') { counters.regexMuted += 1; }
          result.push(built);
        }
      }
    }
    if (carrySound !== '' && result.length > 0) {
      // 章末只剩音效、后面没有单元可挂：并到最后一个朗读单元上
      const last = result.length - 1;
      const copy = CastSpeechOverlay.copyPlanItem(result[last]);
      copy.soundEffect = mergeSound(copy.soundEffect, carrySound);
      result[last] = copy;
    }
    const finalPair = CastSpeechOverlay.dropSilentUnits(result);
    Logger.warn('多角色朗读: 本章 ' + plan.length + ' 个朗读单元，' + counters.voiced + ' 段用角色音' +
      (effects.length === 0 ? '' : '；正则角色顶音色 ' + counters.regexVoiced + ' 段、吞字放音效 ' + counters.regexMuted + ' 段') +
      '；丢掉 ' + finalPair[1] + ' 个不发声单元（整段只剩空白，无声占位）；' + counters.sample);
    return finalPair[0];
  }
  /**
   * 上游 speechFor(item, part, span)（private，闭包改写为 counters 参数）：
   * 一个切块 → 一个朗读单元。音色优先级：正则角色 > 分配表角色 > 旁白。
   */
  private async speechFor(item: SpeechPlanItem, part: RegexCastPart, span: OverlaySpan | null,
    multiRole: boolean, voices: Map<string, ReadAloudVoice>, narrator: ReadAloudVoice | null,
    characters: CastCharacter[], picked: Map<string, CastCharacter>, counters: OverlayCounters, bookUrl: string): Promise<SpeechPlanItem> {
    const delta = part.start - item.segment.chapterPosition;
    const spoken = part.text;
    // 规则指定的音色没了：只有多角色朗读开着才退回旁白
    let regexVoice: ReadAloudVoice | null = null;
    if (part.voiceId !== null) {
      const found = voices.get(part.voiceId);
      if (found !== undefined) {
        regexVoice = found;
      } else {
        regexVoice = multiRole ? narrator : null;
        Logger.warn('正则角色「' + part.label + '」的音色 ' + part.voiceId + ' 不在启用的音色表里，这段按原声读');
      }
    }
    let character: CastCharacter | null = null;
    if (span !== null) { character = CastSpeechOverlay.match(characters, span.name, span.pool); }
    // 播放单元里保留标记原文：偏移按含标记的正文算
    const segment = CastSpeechOverlay.copySegment(item.segment);
    segment.text = spoken;
    segment.start = item.segment.start + delta;
    segment.end = item.segment.start + delta + spoken.length;
    segment.chapterPosition = part.start;
    let built: SpeechPlanItem;
    if (!multiRole) {
      // 没开多角色朗读：官方解析出来的音色就是这句的声音
      built = CastSpeechOverlay.copyPlanItem(item);
      built.segment = segment;
      built.voice = regexVoice !== null ? regexVoice : item.voice;
    } else if (character === null) {
      built = CastSpeechOverlay.copyPlanItem(item);
      built.segment = segment;
      built.segment.roleType = SpeechRoleType.Narrator;
      built.segment.characterId = null;
      built.segment.characterName = '';
      built.segment.voiceEffect = span !== null ? span.effect : '';
      built.voice = regexVoice !== null ? regexVoice : narrator;
      built.fallbackVoices = [];
      built.characterPerformance = null;
    } else {
      let resolved = picked.get(character.id);
      if (resolved === undefined) {
        resolved = await this.voicePicker.ensureVoice(character);
        picked.set(character.id, resolved);
      }
      let characterVoice: ReadAloudVoice | undefined = voices.get(resolved.voiceId);
      if (characterVoice === undefined) {
        const bound = await this.bindingVoice(bookUrl, resolved.id, voices);
        if (bound !== null) {
          characterVoice = bound;
        }
      }
      if (characterVoice === undefined) {
        Logger.warn('多角色朗读: 角色「' + resolved.name + '」的音色 ' + resolved.voiceId + ' 不在启用的音色表里，这句按旁白读');
      } else {
        counters.voiced += 1;
        if (counters.sample === '') {
          counters.sample = resolved.name + '=' + characterVoice.displayName + '/' + characterVoice.engineType +
            '/' + characterVoice.engineId + ' speaker=' + (characterVoice.speakerId !== '' ? characterVoice.speakerId : '空') +
            ' 旁白=' + (narrator !== null ? narrator.displayName : '无') + '/' + (narrator !== null ? narrator.engineType : '-');
        }
      }
      built = CastSpeechOverlay.copyPlanItem(item);
      built.segment = segment;
      built.segment.roleType = SpeechRoleType.Character;
      built.segment.characterId = resolved.id;
      built.segment.characterName = resolved.name;
      built.segment.voiceEffect = span !== null ? span.effect : '';
      built.voice = regexVoice !== null ? regexVoice : (characterVoice !== undefined ? characterVoice : narrator);
      const fallback: ReadAloudVoice[] = [];
      const primary = regexVoice !== null ? regexVoice : (characterVoice !== undefined ? characterVoice : null);
      if (narrator !== null && (primary === null || narrator.id !== primary.id)) { fallback.push(narrator); }
      built.fallbackVoices = fallback;
      built.characterPerformance = item.characterPerformance !== null && item.characterPerformance.characterId === resolved.id
        ? item.characterPerformance : null;
    }
    // 音效串整条透传；变声器跟着这一单元走。优先级：正则角色 > 分配表 span.effect。
    // 音色没顶上（退回原声）时连变声一起丢。
    const regexEffect = part.voiceEffect !== '' && part.voiceId !== null && voices.has(part.voiceId)
      ? part.voiceEffect : '';
    const final = CastSpeechOverlay.copyPlanItem(built);
    final.soundEffect = part.sound;
    if (regexEffect !== '') {
      final.segment = CastSpeechOverlay.copySegment(built.segment);
      final.segment.voiceEffect = regexEffect;
    }
    return final;
  }

  /** 上游 match(name, pool)（private）：同名+同池优先，退同名。 */
  private static match(characters: CastCharacter[], name: string, pool: string): CastCharacter | null {
    for (const row of characters) {
      if (row.name === name && row.poolLabel === pool) return row;
    }
    for (const row of characters) {
      if (row.name === name) return row;
    }
    return null;
  }

  /** 上游 bindingVoice(bookUrl, subjectId, voices)（private）：配音页绑定的音色。 */
  private async bindingVoice(bookUrl: string, subjectId: string,
    voices: Map<string, ReadAloudVoice>): Promise<ReadAloudVoice | null> {
    const subjectType = subjectId === BookVoiceBinding.SUBJECT_NARRATOR
      ? BookVoiceBinding.SUBJECT_NARRATOR
      : BookVoiceBinding.SUBJECT_CHARACTER;
    const binding = await this.voicePort.getBinding(bookUrl, subjectType, subjectId);
    if (binding === null) return null;
    return voices.get(binding.voiceId) ?? null;
  }

  /**
   * 上游 dropSilentUnits(items)（internal）：丢掉「一个字符都没有」的单元，返回（留下的，丢的数）。
   * 单元身上挂的音效不丢：并给下一个单元（章末则并回最后一个）。
   */
  static dropSilentUnits(items: SpeechPlanItem[]): [SpeechPlanItem[], number] {
    const kept: SpeechPlanItem[] = [];
    let blankSound = '';
    let dropped = 0;
    for (const item of items) {
      if (isBlankReadAloudUnit(item.segment.text)) {
        blankSound = mergeSound(blankSound, item.soundEffect);
        dropped += 1;
        continue;
      }
      if (blankSound === '') {
        kept.push(item);
      } else {
        const copy = CastSpeechOverlay.copyPlanItem(item);
        copy.soundEffect = mergeSound(blankSound, item.soundEffect);
        kept.push(copy);
      }
      blankSound = '';
    }
    if (blankSound !== '' && kept.length > 0) {
      const last = kept.length - 1;
      const copy = CastSpeechOverlay.copyPlanItem(kept[last]);
      copy.soundEffect = mergeSound(copy.soundEffect, blankSound);
      kept[last] = copy;
    }
    return [kept, dropped];
  }

  /**
   * 上游 piecesOf(item, spans)（internal）：按「谁在说」切成连续片段。
   * 台词边界切开；同角色相邻片段合并；只剩标点/空白（含只有标记）的碎片不值得单独成句。
   */
  static piecesOf(item: SpeechPlanItem, spans: OverlaySpan[]): OverlayPiece[] {
    const raw = item.segment.text;
    // 抹平版只用来判「这块除了标记还剩不剩下可念的字」
    const blanked = CastMarkers.blank(raw);
    const base = item.segment.chapterPosition;
    const end = base + raw.length;
    const own = spans.filter((s) => s.start < end && s.end > base).sort((a, b) => a.start - b.start);
    if (own.length === 0) {
      const piece = new OverlayPiece();
      piece.start = base;
      piece.text = raw;
      piece.span = null;
      return [piece];
    }
    const cutSet = new Set<number>();
    cutSet.add(base);
    for (const span of own) {
      cutSet.add(Math.min(Math.max(span.start, base), end));
      cutSet.add(Math.min(Math.max(span.end, base), end));
    }
    cutSet.add(end);
    const cuts = Array.from(cutSet).sort((a, b) => a - b);
    const pieces: WorkPiece[] = [];
    for (let index = 1; index < cuts.length; index++) {
      const from = cuts[index - 1];
      const to = cuts[index];
      if (to <= from) continue;
      // 取起点最靠后的那条：嵌套引号都分配过时，念的是里层那个角色
      let span: OverlaySpan | null = null;
      for (const candidate of own) {
        if (candidate.start <= from && from < candidate.end) {
          if (span === null || candidate.start > span.start) span = candidate;
        }
      }
      const slice = raw.substring(from - base, to - base);
      const tail = pieces.length - 1;
      if (tail >= 0 && pieces[tail].span === span) {
        pieces[tail] = { start: pieces[tail].start, text: pieces[tail].text + slice, span };
      } else {
        pieces.push({ start: from, text: slice, span });
      }
    }
    // 只剩标点/空白（含只有标记）的碎片不值得单独成一句
    const filtered = pieces.filter((piece) => {
      const section = blanked.substring(piece.start - base, piece.start - base + piece.text.length);
      return section.trim() !== '';
    });
    if (filtered.length === 0) {
      const piece = new OverlayPiece();
      piece.start = base;
      piece.text = raw;
      piece.span = null;
      return [piece];
    }
    return filtered.map((piece) => {
      const out = new OverlayPiece();
      out.start = piece.start;
      out.text = piece.text;
      out.span = piece.span;
      return out;
    });
  }

  /**
   * 上游 spansOf(paragraphs, effectsOfQuote)（internal）：从带标记的正文量出每段已分配对话的范围。
   * 范围按引号配对算，跨单元共用一个引号栈；收尾引号缺失时读到该单元末尾。
   */
  static spansOf(paragraphs: CanonicalSpeechParagraph[], effectsOfQuote: Map<number, string> = new Map()): OverlaySpan[] {
    const markers = paragraphs.map((p) => CastMarkers.findMarkers(p.text));
    const claimed = markers.map((m) => new Array<boolean>(m.length).fill(false));
    const spans: OverlaySpan[] = [];
    // 与注入/胶囊同一套锚点计数
    const tracker = new CastQuoteTracker();
    const stack: OverlayOpen[] = [];
    for (let paragraphIndex = 0; paragraphIndex < paragraphs.length; paragraphIndex++) {
      const paragraph = paragraphs[paragraphIndex];
      const text = paragraph.text;
      if (text === '') continue;
      const base = paragraph.chapterPosition;
      const own = markers[paragraphIndex];
      for (let offset = 0; offset < text.length; offset++) {
        const ch = text.charAt(offset);
        const isAnchor = tracker.feed(ch);
        // 收口判据与 CastQuoteTracker.feed 同规则：栈顶等这个闭号就收
        const top = stack.length > 0 ? stack[stack.length - 1] : null;
        let closingAt = -1;
        if (top !== null && ch === top.close) {
          closingAt = stack.length - 1;
        } else if (CastMarkers.CloseOnlyQuotes.has(ch)) {
          for (let i = stack.length - 1; i >= 0; i--) {
            if (stack[i].close === ch) { closingAt = i; break; }
          }
        }
        if (closingAt >= 0) {
          while (stack.length - 1 > closingAt) { stack.pop(); }
          const closing = stack.pop() as OverlayOpen;
          if (closing.markerParagraph !== null && closing.markerIndex !== null) {
            const mp = closing.markerParagraph;
            const mi = closing.markerIndex;
            claimed[mp][mi] = true;
            const marker = markers[mp][mi];
            const span = new OverlaySpan();
            span.start = closing.at;
            // 闭引号算进台词里
            span.end = base + offset + 1;
            span.name = marker.name;
            span.pool = marker.voicePoolLabel;
            span.ordinal = closing.ordinal;
            span.effect = effectsOfQuote.get(closing.ordinal) ?? '';
            spans.push(span);
          }
          continue;
        }
        for (const pair of CastMarkers.QuotePairs) {
          if (ch === pair.open) {
            const open = new OverlayOpen();
            open.close = pair.close;
            open.at = base + offset;
            open.ordinal = isAnchor ? tracker.lastCastOrdinal : -1;
            let markerIndex = -1;
            for (let mi = 0; mi < own.length; mi++) {
              if (own[mi].start === offset + 1) { markerIndex = mi; break; }
            }
            if (markerIndex >= 0) {
              open.markerParagraph = paragraphIndex;
              open.markerIndex = markerIndex;
            }
            stack.push(open);
            break;
          }
        }
      }
    }
    // 到章末仍没配到闭引号的：从开引号读到它所在单元的末尾
    for (const open of stack) {
      if (open.markerParagraph === null || open.markerIndex === null) continue;
      if (!claimed[open.markerParagraph][open.markerIndex]) {
        claimed[open.markerParagraph][open.markerIndex] = true;
        const marker = markers[open.markerParagraph][open.markerIndex];
        const text = paragraphs[open.markerParagraph].text;
        const span = new OverlaySpan();
        span.start = open.at;
        span.end = paragraphs[open.markerParagraph].chapterPosition + text.length;
        span.name = marker.name;
        span.pool = marker.voicePoolLabel;
        span.ordinal = open.ordinal;
        span.effect = effectsOfQuote.get(open.ordinal) ?? '';
        spans.push(span);
      }
    }
    for (let paragraphIndex = 0; paragraphIndex < markers.length; paragraphIndex++) {
      const base = paragraphs[paragraphIndex].chapterPosition;
      const own = markers[paragraphIndex];
      for (let index = 0; index < own.length; index++) {
        if (!claimed[paragraphIndex][index]) {
          const marker = own[index];
          const span = new OverlaySpan();
          span.start = base + marker.start;
          span.end = base + paragraphs[paragraphIndex].text.length;
          span.name = marker.name;
          span.pool = marker.voicePoolLabel;
          spans.push(span);
        }
      }
    }
    return spans;
  }

  /** SpeechPlanItem 深拷贝（上游 data class copy 的投影；segment 一并拷）。 */
  static copyPlanItem(item: SpeechPlanItem): SpeechPlanItem {
    const out = new SpeechPlanItem();
    out.segment = CastSpeechOverlay.copySegment(item.segment);
    out.voice = item.voice;
    out.fallbackVoices = item.fallbackVoices.slice();
    out.characterPerformance = item.characterPerformance;
    out.soundEffect = item.soundEffect;
    return out;
  }

  /** ChapterSpeechSegment 深拷贝（上游 data class copy 的投影）。 */
  static copySegment(segment: ChapterSpeechSegment): ChapterSpeechSegment {
    const out = new ChapterSpeechSegment();
    out.id = segment.id;
    out.analysisId = segment.analysisId;
    out.bookUrl = segment.bookUrl;
    out.chapterIndex = segment.chapterIndex;
    out.paragraphIndex = segment.paragraphIndex;
    out.start = segment.start;
    out.end = segment.end;
    out.chapterPosition = segment.chapterPosition;
    out.text = segment.text;
    out.roleType = segment.roleType;
    out.characterId = segment.characterId;
    out.characterName = segment.characterName;
    out.emotion = segment.emotion;
    out.voiceEffect = segment.voiceEffect;
    out.confidence = segment.confidence;
    out.source = segment.source;
    out.userLocked = segment.userLocked;
    out.createdAt = segment.createdAt;
    out.updatedAt = segment.updatedAt;
    return out;
  }
}
