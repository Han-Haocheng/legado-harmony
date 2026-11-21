import { CharsetMatch } from './CharsetMatch';
import { CharsetRecognizer } from './CharsetRecognizer';
import type { DetectorView } from './DetectorView';
import {
  BYTE_MAP_8859_1,
  NGRAMS_8859_1_LANGS,
  NGRAMS_8859_1_DATA,
  BYTE_MAP_8859_2,
  NGRAMS_8859_2_LANGS,
  NGRAMS_8859_2_DATA,
  BYTE_MAP_8859_5,
  NGRAMS_8859_5_RU,
  BYTE_MAP_8859_6,
  NGRAMS_8859_6_AR,
  BYTE_MAP_8859_7,
  NGRAMS_8859_7_EL,
  BYTE_MAP_8859_8,
  NGRAMS_8859_8_I_HE,
  NGRAMS_8859_8_HE,
  BYTE_MAP_8859_9,
  NGRAMS_8859_9_TR,
  BYTE_MAP_WINDOWS_1251,
  NGRAMS_WINDOWS_1251,
  BYTE_MAP_WINDOWS_1256,
  NGRAMS_WINDOWS_1256,
  BYTE_MAP_KOI8_R,
  NGRAMS_KOI8_R,
  BYTE_MAP_IBM424_HE,
  NGRAMS_IBM424_HE_RTL,
  NGRAMS_IBM424_HE_LTR,
  BYTE_MAP_IBM420_AR,
  NGRAMS_IBM420_AR_RTL,
  NGRAMS_IBM420_AR_LTR,
  UNSHAPE_MAP_IBM420,
} from './Tables';

/**
 * This class recognizes single-byte encodings. Because the encoding scheme is so
 * simple, language statistics are used to do the matching.
 */
export abstract class CharsetRecog_sbcs extends CharsetRecognizer {
  abstract getName(): string;

  static readonly N_GRAM_MASK: number = 0xffffff;

  intMatchNgrams(det: DetectorView, ngrams: number[], byteMap: number[]): number {
    return this.intMatchNgramsWithSpace(det, ngrams, byteMap, 0x20);
  }

  intMatchNgramsWithSpace(det: DetectorView, ngrams: number[], byteMap: number[], spaceChar: number): number {
    const parser: NGramParser = new NGramParser(ngrams, byteMap);
    return parser.parse(det, spaceChar);
  }

  intMatchIBM420(det: DetectorView, ngrams: number[], byteMap: number[], spaceChar: number): number {
    const parser: NGramParser_IBM420 = new NGramParser_IBM420(ngrams, byteMap);
    return parser.parse(det, spaceChar);
  }
}

export class NGramParser {
  protected byteIndex: number = 0;
  private ngram: number = 0;
  private readonly ngramList: number[];
  protected byteMap: number[];
  private ngramCount: number = 0;
  private hitCount: number = 0;
  protected spaceChar: number = 0;

  constructor(theNgramList: number[], theByteMap: number[]) {
    this.ngramList = theNgramList;
    this.byteMap = theByteMap;
    this.ngram = 0;
    this.ngramCount = 0;
    this.hitCount = 0;
  }

  /*
   * Binary search for value in table, which must have exactly 64 entries.
   */
  static search(table: number[], value: number): number {
    let index: number = 0;

    if (table[index + 32] <= value) {
      index += 32;
    }

    if (table[index + 16] <= value) {
      index += 16;
    }

    if (table[index + 8] <= value) {
      index += 8;
    }

    if (table[index + 4] <= value) {
      index += 4;
    }

    if (table[index + 2] <= value) {
      index += 2;
    }

    if (table[index + 1] <= value) {
      index += 1;
    }

    if (table[index] > value) {
      index -= 1;
    }

    if (index < 0 || table[index] !== value) {
      return -1;
    }

    return index;
  }

  private lookup(thisNgram: number): void {
    this.ngramCount += 1;

    if (NGramParser.search(this.ngramList, thisNgram) >= 0) {
      this.hitCount += 1;
    }
  }

  protected addByte(b: number): void {
    this.ngram = ((this.ngram << 8) + (b & 0xff)) & CharsetRecog_sbcs.N_GRAM_MASK;
    this.lookup(this.ngram);
  }

  private nextByteBase(det: DetectorView): number {
    if (this.byteIndex >= det.fInputLen) {
      return -1;
    }

    return det.fInputBytes[this.byteIndex++] & 0xff;
  }

  protected parseCharacters(det: DetectorView): void {
    let b: number;
    let ignoreSpace: boolean = false;

    while ((b = this.nextByteBase(det)) >= 0) {
      const mb: number = this.byteMap[b];

      // TODO: 0x20 might not be a space in all character sets...
      if (mb !== 0) {
        if (!(mb === this.spaceChar && ignoreSpace)) {
          this.addByte(mb);
        }

        ignoreSpace = mb === this.spaceChar;
      }
    }
  }

  parse(det: DetectorView, spaceCh: number = 0x20): number {
    this.spaceChar = spaceCh;

    this.parseCharacters(det);

    // TODO: Is this OK? The buffer could have ended in the middle of a word...
    this.addByte(this.spaceChar);

    const rawPercent: number = this.hitCount / this.ngramCount;

    // TODO - This is a bit of a hack to take care of a case
    // were we were getting a confidence of 135...
    if (rawPercent > 0.33) {
      return 98;
    }

    return Math.trunc(rawPercent * 300.0);
  }
}

export class NGramParser_IBM420 extends NGramParser {
  private alef: number = 0x00;

  constructor(theNgramList: number[], theByteMap: number[]) {
    super(theNgramList, theByteMap);
  }

  private isLamAlef(b: number): number {
    if (b === -78 || b === -77) {
      return 0x47;
    } else if (b === -76 || b === -75) {
      return 0x49;
    } else if (b === -72 || b === -71) {
      return 0x56;
    } else {
      return 0x00;
    }
  }

  /*
   * Arabic shaping needs to be done manually. Cannot call ArabicShaping class
   * because CharsetDetector is dealing with bytes not Unicode code points. We could
   * convert the bytes to Unicode code points but that would leave us dependent
   * on CharsetICU which we try to avoid. IBM420 converter amongst different versions
   * of JDK can produce different results and therefore is also avoided.
   */
  private nextByteIBM420(det: DetectorView): number {
    if (this.byteIndex >= det.fInputLen || det.fInputBytes[this.byteIndex] === 0) {
      return -1;
    }
    let next: number;

    this.alef = this.isLamAlef(det.fInputBytes[this.byteIndex]);
    if (this.alef !== 0x00) {
      next = 0xb1 & 0xff;
    } else {
      next = UNSHAPE_MAP_IBM420[det.fInputBytes[this.byteIndex] & 0xff] & 0xff;
    }

    this.byteIndex++;

    return next;
  }

  protected parseCharacters(det: DetectorView): void {
    let b: number;
    let ignoreSpace: boolean = false;

    while ((b = this.nextByteIBM420(det)) >= 0) {
      let mb: number = this.byteMap[b];

      // TODO: 0x20 might not be a space in all character sets...
      if (mb !== 0) {
        if (!(mb === this.spaceChar && ignoreSpace)) {
          this.addByte(mb);
        }

        ignoreSpace = mb === this.spaceChar;
      }
      if (this.alef !== 0x00) {
        mb = this.byteMap[this.alef & 0xff];

        // TODO: 0x20 might not be a space in all character sets...
        if (mb !== 0) {
          if (!(mb === this.spaceChar && ignoreSpace)) {
            this.addByte(mb);
          }

          ignoreSpace = mb === this.spaceChar;
        }
      }
    }
  }
}

export class CharsetRecog_8859_1 extends CharsetRecog_sbcs {
  match(det: DetectorView): CharsetMatch | null {
    const name: string = det.fC1Bytes ? 'windows-1252' : 'ISO-8859-1';
    let bestConfidenceSoFar: number = -1;
    let lang: string | null = null;
    for (let i = 0; i < NGRAMS_8859_1_LANGS.length; i++) {
      const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_1_DATA[i], BYTE_MAP_8859_1);
      if (confidence > bestConfidenceSoFar) {
        bestConfidenceSoFar = confidence;
        lang = NGRAMS_8859_1_LANGS[i];
      }
    }
    return bestConfidenceSoFar <= 0 ? null : new CharsetMatch(det, this, bestConfidenceSoFar, name, lang);
  }

  getName(): string {
    return 'ISO-8859-1';
  }
}

export class CharsetRecog_8859_2 extends CharsetRecog_sbcs {
  match(det: DetectorView): CharsetMatch | null {
    const name: string = det.fC1Bytes ? 'windows-1250' : 'ISO-8859-2';
    let bestConfidenceSoFar: number = -1;
    let lang: string | null = null;
    for (let i = 0; i < NGRAMS_8859_2_LANGS.length; i++) {
      const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_2_DATA[i], BYTE_MAP_8859_2);
      if (confidence > bestConfidenceSoFar) {
        bestConfidenceSoFar = confidence;
        lang = NGRAMS_8859_2_LANGS[i];
      }
    }
    return bestConfidenceSoFar <= 0 ? null : new CharsetMatch(det, this, bestConfidenceSoFar, name, lang);
  }

  getName(): string {
    return 'ISO-8859-2';
  }
}

export abstract class CharsetRecog_8859_5 extends CharsetRecog_sbcs {
  getName(): string {
    return 'ISO-8859-5';
  }
}

export class CharsetRecog_8859_5_ru extends CharsetRecog_8859_5 {
  getLanguage(): string | null {
    return 'ru';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_5_RU, BYTE_MAP_8859_5);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export abstract class CharsetRecog_8859_6 extends CharsetRecog_sbcs {
  getName(): string {
    return 'ISO-8859-6';
  }
}

export class CharsetRecog_8859_6_ar extends CharsetRecog_8859_6 {
  getLanguage(): string | null {
    return 'ar';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_6_AR, BYTE_MAP_8859_6);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export abstract class CharsetRecog_8859_7 extends CharsetRecog_sbcs {
  getName(): string {
    return 'ISO-8859-7';
  }
}

export class CharsetRecog_8859_7_el extends CharsetRecog_8859_7 {
  getLanguage(): string | null {
    return 'el';
  }

  match(det: DetectorView): CharsetMatch | null {
    const name: string = det.fC1Bytes ? 'windows-1253' : 'ISO-8859-7';
    const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_7_EL, BYTE_MAP_8859_7);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence, name, 'el');
  }
}

export abstract class CharsetRecog_8859_8 extends CharsetRecog_sbcs {
  getName(): string {
    return 'ISO-8859-8';
  }
}

export class CharsetRecog_8859_8_I_he extends CharsetRecog_8859_8 {
  getName(): string {
    return 'ISO-8859-8-I';
  }

  getLanguage(): string | null {
    return 'he';
  }

  match(det: DetectorView): CharsetMatch | null {
    const name: string = det.fC1Bytes ? 'windows-1255' : 'ISO-8859-8-I';
    const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_8_I_HE, BYTE_MAP_8859_8);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence, name, 'he');
  }
}

export class CharsetRecog_8859_8_he extends CharsetRecog_8859_8 {
  getLanguage(): string | null {
    return 'he';
  }

  match(det: DetectorView): CharsetMatch | null {
    const name: string = det.fC1Bytes ? 'windows-1255' : 'ISO-8859-8';
    const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_8_HE, BYTE_MAP_8859_8);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence, name, 'he');
  }
}

export abstract class CharsetRecog_8859_9 extends CharsetRecog_sbcs {
  getName(): string {
    return 'ISO-8859-9';
  }
}

export class CharsetRecog_8859_9_tr extends CharsetRecog_8859_9 {
  getLanguage(): string | null {
    return 'tr';
  }

  match(det: DetectorView): CharsetMatch | null {
    const name: string = det.fC1Bytes ? 'windows-1254' : 'ISO-8859-9';
    const confidence: number = this.intMatchNgrams(det, NGRAMS_8859_9_TR, BYTE_MAP_8859_9);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence, name, 'tr');
  }
}

export class CharsetRecog_windows_1251 extends CharsetRecog_sbcs {
  getLanguage(): string | null {
    return 'ru';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchNgrams(det, NGRAMS_WINDOWS_1251, BYTE_MAP_WINDOWS_1251);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getName(): string {
    return 'windows-1251';
  }
}

export class CharsetRecog_windows_1256 extends CharsetRecog_sbcs {
  getLanguage(): string | null {
    return 'ar';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchNgrams(det, NGRAMS_WINDOWS_1256, BYTE_MAP_WINDOWS_1256);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getName(): string {
    return 'windows-1256';
  }
}

export class CharsetRecog_KOI8_R extends CharsetRecog_sbcs {
  getLanguage(): string | null {
    return 'ru';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchNgrams(det, NGRAMS_KOI8_R, BYTE_MAP_KOI8_R);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getName(): string {
    return 'KOI8-R';
  }
}

export abstract class CharsetRecog_IBM424_he extends CharsetRecog_sbcs {
  getLanguage(): string | null {
    return 'he';
  }
}

export class CharsetRecog_IBM424_he_rtl extends CharsetRecog_IBM424_he {
  getName(): string {
    return 'IBM424_rtl';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchNgramsWithSpace(det, NGRAMS_IBM424_HE_RTL, BYTE_MAP_IBM424_HE, 0x40);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export class CharsetRecog_IBM424_he_ltr extends CharsetRecog_IBM424_he {
  getName(): string {
    return 'IBM424_ltr';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchNgramsWithSpace(det, NGRAMS_IBM424_HE_LTR, BYTE_MAP_IBM424_HE, 0x40);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export abstract class CharsetRecog_IBM420_ar extends CharsetRecog_sbcs {
  getLanguage(): string | null {
    return 'ar';
  }
}

export class CharsetRecog_IBM420_ar_rtl extends CharsetRecog_IBM420_ar {
  getName(): string {
    return 'IBM420_rtl';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchIBM420(det, NGRAMS_IBM420_AR_RTL, BYTE_MAP_IBM420_AR, 0x40);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export class CharsetRecog_IBM420_ar_ltr extends CharsetRecog_IBM420_ar {
  getName(): string {
    return 'IBM420_ltr';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.intMatchIBM420(det, NGRAMS_IBM420_AR_LTR, BYTE_MAP_IBM420_AR, 0x40);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}
