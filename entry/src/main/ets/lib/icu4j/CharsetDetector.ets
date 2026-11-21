import { CharsetMatch } from './CharsetMatch';
import { CharsetRecognizer } from './CharsetRecognizer';
import type { DetectorView } from './DetectorView';
import { CharsetRecog_UTF8 } from './CharsetRecog_UTF8';
import {
  CharsetRecog_UTF_16_BE,
  CharsetRecog_UTF_16_LE,
  CharsetRecog_UTF_32_BE,
  CharsetRecog_UTF_32_LE,
} from './CharsetRecog_Unicode';
import { CharsetRecog_sjis, CharsetRecog_big5, CharsetRecog_euc_jp, CharsetRecog_euc_kr, CharsetRecog_gb_18030 } from './CharsetRecog_mbcs';
import { CharsetRecog_2022JP, CharsetRecog_2022CN, CharsetRecog_2022KR } from './CharsetRecog_2022';
import {
  CharsetRecog_8859_1,
  CharsetRecog_8859_2,
  CharsetRecog_8859_5_ru,
  CharsetRecog_8859_6_ar,
  CharsetRecog_8859_7_el,
  CharsetRecog_8859_8_I_he,
  CharsetRecog_8859_8_he,
  CharsetRecog_windows_1251,
  CharsetRecog_windows_1256,
  CharsetRecog_KOI8_R,
  CharsetRecog_8859_9_tr,
  CharsetRecog_IBM424_he_rtl,
  CharsetRecog_IBM424_he_ltr,
  CharsetRecog_IBM420_ar_rtl,
  CharsetRecog_IBM420_ar_ltr,
} from './CharsetRecog_sbcs';

// Java: private static class CSRecognizerInfo
class CSRecognizerInfo {
  readonly recognizer: CharsetRecognizer;
  readonly isDefaultEnabled: boolean;

  constructor(recognizer: CharsetRecognizer, isDefaultEnabled: boolean) {
    this.recognizer = recognizer;
    this.isDefaultEnabled = isDefaultEnabled;
  }
}

/**
 * <code>CharsetDetector</code> provides a facility for detecting the
 * charset or encoding of character data in an unknown format.
 * ...
 * 边界：setText(ParcelFileDescriptor)/setText(InputStream)/getReader 已移除，
 * 只保留 byte[] 入口（见 manual-extractions.json）。
 */
export class CharsetDetector implements DetectorView {
  private static readonly kBufSize: number = 8000;

  /*
   * List of recognizers for all charsets known to the implementation.
   * 顺序必须与上游 ALL_CS_RECOGNIZERS 完全一致：confidence 相同时，
   * detectAll 先稳定升序 sort 再 reverse，平局顺序由这个表决定。
   */
  private static readonly ALL_CS_RECOGNIZERS: CSRecognizerInfo[] = [
    new CSRecognizerInfo(new CharsetRecog_UTF8(), true),
    new CSRecognizerInfo(new CharsetRecog_UTF_16_BE(), true),
    new CSRecognizerInfo(new CharsetRecog_UTF_16_LE(), true),
    new CSRecognizerInfo(new CharsetRecog_UTF_32_BE(), true),
    new CSRecognizerInfo(new CharsetRecog_UTF_32_LE(), true),

    new CSRecognizerInfo(new CharsetRecog_sjis(), true),
    new CSRecognizerInfo(new CharsetRecog_2022JP(), true),
    new CSRecognizerInfo(new CharsetRecog_2022CN(), true),
    new CSRecognizerInfo(new CharsetRecog_2022KR(), true),
    new CSRecognizerInfo(new CharsetRecog_gb_18030(), true),
    new CSRecognizerInfo(new CharsetRecog_euc_jp(), true),
    new CSRecognizerInfo(new CharsetRecog_euc_kr(), true),
    new CSRecognizerInfo(new CharsetRecog_big5(), true),

    new CSRecognizerInfo(new CharsetRecog_8859_1(), true),
    new CSRecognizerInfo(new CharsetRecog_8859_2(), true),
    new CSRecognizerInfo(new CharsetRecog_8859_5_ru(), true),
    new CSRecognizerInfo(new CharsetRecog_8859_6_ar(), true),
    new CSRecognizerInfo(new CharsetRecog_8859_7_el(), true),
    new CSRecognizerInfo(new CharsetRecog_8859_8_I_he(), true),
    new CSRecognizerInfo(new CharsetRecog_8859_8_he(), true),
    new CSRecognizerInfo(new CharsetRecog_windows_1251(), true),
    new CSRecognizerInfo(new CharsetRecog_windows_1256(), true),
    new CSRecognizerInfo(new CharsetRecog_KOI8_R(), true),
    new CSRecognizerInfo(new CharsetRecog_8859_9_tr(), true),

    // IBM 420/424 recognizers are disabled by default
    new CSRecognizerInfo(new CharsetRecog_IBM424_he_rtl(), false),
    new CSRecognizerInfo(new CharsetRecog_IBM424_he_ltr(), false),
    new CSRecognizerInfo(new CharsetRecog_IBM420_ar_rtl(), false),
    new CSRecognizerInfo(new CharsetRecog_IBM420_ar_ltr(), false),
  ];

  fInputBytes: number[] = new Array<number>(CharsetDetector.kBufSize).fill(0);
  fInputLen: number = 0;
  fByteStats: number[] = new Array<number>(256).fill(0);
  fC1Bytes: boolean = false;
  fDeclaredEncoding: string | null = null;
  fRawInput: number[] = [];
  fRawLength: number = 0;

  private fStripTags: boolean = false;
  private fEnabledRecognizers: boolean[] | null = null;

  constructor() {}

  setDeclaredEncoding(encoding: string): CharsetDetector {
    this.fDeclaredEncoding = encoding;
    return this;
  }

  setText(inBytes: number[]): CharsetDetector {
    this.fRawInput = inBytes;
    this.fRawLength = inBytes.length;

    return this;
  }

  detect(): CharsetMatch | null {
    const matches: CharsetMatch[] = this.detectAll();

    if (matches.length === 0) {
      return null;
    }

    return matches[0];
  }

  detectAll(): CharsetMatch[] {
    const matches: CharsetMatch[] = [];

    this.MungeInput(); // Strip html markup, collect byte stats.

    //  Iterate over all possible charsets, remember all that
    //    give a match quality > 0.
    for (let i = 0; i < CharsetDetector.ALL_CS_RECOGNIZERS.length; i++) {
      const rcinfo: CSRecognizerInfo = CharsetDetector.ALL_CS_RECOGNIZERS[i];
      const active: boolean = this.fEnabledRecognizers !== null ? this.fEnabledRecognizers[i] : rcinfo.isDefaultEnabled;
      if (active) {
        const m: CharsetMatch | null = rcinfo.recognizer.match(this);
        if (m !== null) {
          matches.push(m);
        }
      }
    }
    // Java: Collections.sort(matches)（稳定升序）→ Collections.reverse(matches)。
    // 不能用「降序 sort」代替：平局项的顺序会反过来。
    matches.sort((a: CharsetMatch, b: CharsetMatch): number => a.compareTo(b));
    matches.reverse();
    return matches;
  }

  static getAllDetectableCharsets(): string[] {
    const allCharsetNames: string[] = new Array<string>(CharsetDetector.ALL_CS_RECOGNIZERS.length);
    for (let i = 0; i < allCharsetNames.length; i++) {
      allCharsetNames[i] = CharsetDetector.ALL_CS_RECOGNIZERS[i].recognizer.getName();
    }
    return allCharsetNames;
  }

  inputFilterEnabled(): boolean {
    return this.fStripTags;
  }

  enableInputFilter(filter: boolean): boolean {
    const previous: boolean = this.fStripTags;

    this.fStripTags = filter;

    return previous;
  }

  /*
   *  MungeInput - after getting a set of raw input data to be analyzed, preprocess
   *               it by removing what appears to be html markup.
   */
  private MungeInput(): void {
    let srci: number;
    let dsti: number = 0;
    let b: number;
    let inMarkup: boolean = false;
    let openTags: number = 0;
    let badTags: number = 0;

    //
    //  html / xml markup stripping.
    //     quick and dirty, not 100% accurate, but hopefully good enough, statistically.
    //     discard everything within < brackets >
    //     Count how many total '<' and illegal (nested) '<' occur, so we can make some
    //     guess as to whether the input was actually marked up at all.
    if (this.fStripTags) {
      for (srci = 0; srci < this.fRawLength && dsti < this.fInputBytes.length; srci++) {
        b = this.fRawInput[srci];
        if (b === 0x3c) {
          if (inMarkup) {
            badTags++;
          }
          inMarkup = true;
          openTags++;
        }

        if (!inMarkup) {
          this.fInputBytes[dsti++] = b;
        }

        if (b === 0x3e) {
          inMarkup = false;
        }
      }

      this.fInputLen = dsti;
    }

    //
    //  If it looks like this input wasn't marked up, or if it looks like it's
    //    essentially nothing but markup abandon the markup stripping.
    //    Detection will have to work on the unstripped input.
    //
    if (
      openTags < 5 ||
      Math.trunc(openTags / 5) < badTags ||
      (this.fInputLen < 100 && this.fRawLength > 600)
    ) {
      let limit: number = this.fRawLength;

      if (limit > CharsetDetector.kBufSize) {
        limit = CharsetDetector.kBufSize;
      }

      for (srci = 0; srci < limit; srci++) {
        this.fInputBytes[srci] = this.fRawInput[srci];
      }
      this.fInputLen = srci;
    }

    //
    // Tally up the byte occurence statistics.
    //   These are available for use by the various detectors.
    //
    for (let i = 0; i < this.fByteStats.length; i++) {
      this.fByteStats[i] = 0;
    }
    for (srci = 0; srci < this.fInputLen; srci++) {
      const val: number = this.fInputBytes[srci] & 0x00ff;
      this.fByteStats[val]++;
    }

    this.fC1Bytes = false;
    for (let i = 0x80; i <= 0x9f; i += 1) {
      if (this.fByteStats[i] !== 0) {
        this.fC1Bytes = true;
        break;
      }
    }
  }

  getDetectableCharsets(): string[] {
    const csnames: string[] = [];
    for (let i = 0; i < CharsetDetector.ALL_CS_RECOGNIZERS.length; i++) {
      const rcinfo: CSRecognizerInfo = CharsetDetector.ALL_CS_RECOGNIZERS[i];
      const active: boolean =
        this.fEnabledRecognizers === null ? rcinfo.isDefaultEnabled : this.fEnabledRecognizers[i];
      if (active) {
        csnames.push(rcinfo.recognizer.getName());
      }
    }
    return csnames;
  }

  setDetectableCharset(encoding: string, enabled: boolean): CharsetDetector {
    let modIdx: number = -1;
    let isDefaultVal: boolean = false;
    for (let i = 0; i < CharsetDetector.ALL_CS_RECOGNIZERS.length; i++) {
      const csrinfo: CSRecognizerInfo = CharsetDetector.ALL_CS_RECOGNIZERS[i];
      if (csrinfo.recognizer.getName() === encoding) {
        modIdx = i;
        isDefaultVal = csrinfo.isDefaultEnabled === enabled;
        break;
      }
    }
    if (modIdx < 0) {
      // No matching encoding found
      throw new Error('Invalid encoding: ' + '"' + encoding + '"');
    }

    if (this.fEnabledRecognizers === null && !isDefaultVal) {
      // Create an array storing the non default setting
      this.fEnabledRecognizers = new Array<boolean>(CharsetDetector.ALL_CS_RECOGNIZERS.length);

      // Initialize the array with default info
      for (let i = 0; i < CharsetDetector.ALL_CS_RECOGNIZERS.length; i++) {
        this.fEnabledRecognizers[i] = CharsetDetector.ALL_CS_RECOGNIZERS[i].isDefaultEnabled;
      }
    }

    if (this.fEnabledRecognizers !== null) {
      this.fEnabledRecognizers[modIdx] = enabled;
    }

    return this;
  }
}
