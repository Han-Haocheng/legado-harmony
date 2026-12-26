import { RegexCastEffect } from './RegexCastRuleStore';

/**
 * RegexCastSplitter —— 上游 help/readaloud/cast/RegexCastSplitter.kt（152 行）逐项复刻。
 *
 * 把一段朗读文字按 RegexCastEffect 切开。纯函数，不碰数据库也不碰引擎：切完的每一块带着
 * 「这段用哪个音色念」或「这块文字不念、改放这段音频」。朗读单元按章内坐标排，
 * 切出来的块各自带绝对起点，中间被吃掉的那段文字就地留空洞。
 *
 * 匹配定位用抹平版文字（角色标记等长替换成空格）：只在标记之外找命中，但切片仍切原文，
 * 下标两边一致——与 feature/reader/core/cast/CastMarkers 在分配侧的用法同一口径。
 *
 * 形态差异：Kotlin Regex.findAll(match.range) -> JS RegExp.exec 循环（global flag）。
 */

/**
 * 上游 RegexCastSplitter.Part（data class）：切出来的一块。voiceId 非空 = 换那个音色念，
 * sound 非空 = 这一块起播时并行放音频（多条以 SOUND_SEPARATOR 分隔）。label/voiceEffect
 * 只进日志与变声链路。
 */
export class RegexCastPart {
  start: number = 0;
  text: string = '';
  voiceId: string | null = null;
  sound: string = '';
  label: string = '';
  voiceEffect: string = '';

  constructor(start: number, text: string, voiceId: string | null, sound: string,
    label: string = '', voiceEffect: string = '') {
    this.start = start;
    this.text = text;
    this.voiceId = voiceId;
    this.sound = sound;
    this.label = label;
    this.voiceEffect = voiceEffect;
  }
}

/** 上游 SplitResult（class）：parts 为空时（整段被「不念」吃掉）trailingSound 由调用方挂下一个单元。 */
export class RegexCastSplitResult {
  parts: RegexCastPart[] = [];
  trailingSound: string = '';

  constructor(parts: RegexCastPart[], trailingSound: string) {
    this.parts = parts;
    this.trailingSound = trailingSound;
  }
}

/** 上游 private class Hit：命中区间 + 规则序。 */
class RegexCastHit {
  start: number = 0;
  end: number = 0;
  rank: number = 0;
  effect: RegexCastEffect;

  constructor(start: number, end: number, rank: number, effect: RegexCastEffect) {
    this.start = start;
    this.end = end;
    this.rank = rank;
    this.effect = effect;
  }
}

/** 音效串的格式（本文件是唯一定义处）：多条音频以它分隔；解析端 takeCueSounds 同一对分隔符。 */
export const SOUND_SEPARATOR: string = '\n';
/** 一条音频的「延迟千分位」分隔符；解析端按行内第一个 # 拆分。 */
export const OFFSET_SEPARATOR: string = '#';

/** 两段音效串并成一段（去重、保持 SOUND_SEPARATOR 格式）。上游 mergeSound。 */
export function mergeSound(left: string, right: string): string {
  const merged: string[] = [];
  for (const part of left.split(SOUND_SEPARATOR)) {
    merged.push(part);
  }
  for (const part of right.split(SOUND_SEPARATOR)) {
    merged.push(part);
  }
  const distinct: string[] = [];
  for (const part of merged) {
    if (part !== '') {
      if (!distinct.includes(part)) {
        distinct.push(part);
      }
    }
  }
  return distinct.join(SOUND_SEPARATOR);
}

/**
 * 上游 object RegexCastSplitter.split(base, raw, blanked, effects)。
 * 空命中（如 a* 匹配空串）不收；同一位置只应用排序在前的那条规则；重叠的后面整条丢掉；
 * 换音色必须单独成块；音效只把命中字符抠掉、音频按命中字符在单元内的占比（千分位）延迟起播；
 * 只剩空白的块不成块（音效跟着挂到后面那块）；音频落在整段末尾没有「后面那块」时
 * 并到最后一块上。
 */
export function regexCastSplit(base: number, raw: string, blanked: string,
  effects: RegexCastEffect[]): RegexCastSplitResult {
  if (raw === '') {
    return new RegexCastSplitResult([], '');
  }
  if (effects.length === 0) {
    return new RegexCastSplitResult([new RegexCastPart(base, raw, null, '')], '');
  }
  const hits: RegexCastHit[] = [];
  for (let rank = 0; rank < effects.length; rank++) {
    const effect = effects[rank];
    const pattern = new RegExp(effect.pattern.source, effect.pattern.flags.includes('g')
      ? effect.pattern.flags : effect.pattern.flags + 'g');
    let match = pattern.exec(blanked);
    while (match !== null) {
      const from: number = match.index;
      const to: number = match.index + match[0].length;
      if (to > from) {
        hits.push(new RegexCastHit(from, to, rank, effect));
      }
      if (match[0].length === 0) {
        break;
      }
      match = pattern.exec(blanked);
    }
  }
  if (hits.length === 0) {
    return new RegexCastSplitResult([new RegexCastPart(base, raw, null, '')], '');
  }
  hits.sort((left: RegexCastHit, right: RegexCastHit) => left.start !== right.start
    ? (left.start < right.start ? -1 : 1) : (left.rank < right.rank ? -1 : (left.rank > right.rank ? 1 : 0)));
  const parts: RegexCastPart[] = [];
  const pending: string[][] = [];
  let text: string = '';
  let blockStart: number = -1;
  const append = (from: number, to: number): void => {
    if (to <= from) {
      return;
    }
    if (blockStart < 0) {
      blockStart = from;
    }
    text += raw.substring(from, to);
  };
  const close = (): void => {
    if (blockStart < 0) {
      return;
    }
    const spoken: string = text;
    if (spoken.trim() === '') {
      text = '';
      blockStart = -1;
      return;
    }
    const length: number = Math.max(spoken.length, 1);
    const soundParts: string[] = [];
    for (const entry of pending) {
      const permille = Math.min(1000, Math.max(0,
        Math.floor((Number(entry[1]) - blockStart) * 1000 / length)));
      soundParts.push(permille > 0 ? entry[0] + OFFSET_SEPARATOR + permille.toString() : entry[0]);
    }
    parts.push(new RegexCastPart(base + blockStart, spoken, null, soundParts.join(SOUND_SEPARATOR)));
    pending.length = 0;
    text = '';
    blockStart = -1;
  };
  let cursor = 0;
  for (const hit of hits) {
    if (hit.start < cursor) {
      continue;
    }
    append(cursor, hit.start);
    cursor = hit.end;
    const voiceId = hit.effect.voiceId;
    if (voiceId !== null) {
      close();
      parts.push(new RegexCastPart(base + hit.start, raw.substring(hit.start, hit.end),
        voiceId, '', hit.effect.label, hit.effect.voiceEffect));
    } else {
      if (hit.effect.soundPath !== null) {
        pending.push([hit.effect.soundPath, hit.start.toString()]);
      }
    }
  }
  append(cursor, raw.length);
  close();
  if (parts.length === 0) {
    const trailing: string[] = [];
    for (const entry of pending) {
      trailing.push(entry[0]);
    }
    return new RegexCastSplitResult([], trailing.join(SOUND_SEPARATOR));
  }
  if (pending.length > 0) {
    const trailing: string[] = [];
    for (const entry of pending) {
      trailing.push(entry[0]);
    }
    const last = parts.length - 1;
    parts[last] = new RegexCastPart(parts[last].start, parts[last].text, parts[last].voiceId,
      mergeSound(parts[last].sound, trailing.join(SOUND_SEPARATOR)),
      parts[last].label, parts[last].voiceEffect);
  }
  return new RegexCastSplitResult(parts, '');
}
