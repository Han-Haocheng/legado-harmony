// 上游 app/src/main/java/io/legado/app/lib/mobi/MobiReader.kt（232 行）逐条转写。
//
// 平台替身（B 档，登记见 cases/mobi-b5/README.md 与 docs/known-deviations.md）：
//   1. android.os.ParcelFileDescriptor -> 本地文件路径 string（pfd 参数保留原名），传给 PDBFile 的 fileIo 边界。
//      可证：record0 的 PalmDoc/MOBI/EXTH/KF8 头解析、version/boundary 分派、EXTH 类型表、语言表、charset；
//      失效：Android pfd 的描述符所有权/关闭语义。
//   2. Kotlin check/error（IllegalStateException）-> 本端 throw new Error(同文案)；错误类型名不同（日志/异常细节允许差异）。
//   3. boundary 读取失败的 catch 里上游 e.printStackTrace() -> 本端静默忽略（只影响 stderr 日志，不改返回值）。
//   4. 跨批依赖：readMobi 的 KF8/KF6 分派直接构造 KF8Book/KF6Book（B6 文件，尚未移植）；
//      产品侧按 1:1 保留 import，B6 落地前本文件不可编译（case 侧重放用仅重放用的占位子类，见 README 转写面）。

import { PDBFile } from './PDBFile';
import { MobiBook } from './MobiBook';
import { KF6Book } from './KF6Book';
import { KF8Book } from './KF8Book';
import { ExthRecordType } from './entities/ExthRecordType';
import { KF8Header } from './entities/KF8Header';
import { MobiEntryHeaders } from './entities/MobiEntryHeaders';
import { MobiHeader } from './entities/MobiHeader';
import { PalmDocHeader } from './entities/PalmDocHeader';
import { readString, readUInt16, readUInt32, readUInt8 } from './utils/ByteBufferExtensions';
import type { ByteBuffer } from './utils/ByteBuffer';
import { CharsetCodec, forName } from '../../utils/Charsets';

export class MobiReader {
  readMobi(pfd: string): MobiBook {
    const pdbFile: PDBFile = new PDBFile(pfd);
    const record0: ByteBuffer = pdbFile.getRecordData(0);

    let mobiEntryHeaders: MobiEntryHeaders = this.readMobiEntryHeaders(record0);
    const mobi: MobiHeader = mobiEntryHeaders.mobi;
    const exth: Map<string, Object> = mobiEntryHeaders.exth;
    const resourceStart: number = mobi.resourceStart;

    let isKF8: boolean = mobi.version >= 8;

    let kf8BoundaryOffset: number = 0;

    if (!isKF8) {
      const boundaryValue: Object | undefined = exth.get('boundary');
      const boundary: number | null = typeof boundaryValue === 'number' ? boundaryValue as number : null;
      if (boundary !== null && boundary !== -1) {
        try {
          const buffer: ByteBuffer = pdbFile.getRecordData(boundary);
          mobiEntryHeaders = this.readMobiEntryHeaders(buffer);
          kf8BoundaryOffset = boundary;
          isKF8 = true;
        } catch (e) {
          // 上游 e.printStackTrace()；本端静默（日志细节差异）。
        }
      }
    }

    if (isKF8) {
      return new KF8Book(pdbFile, mobiEntryHeaders, kf8BoundaryOffset, resourceStart);
    }
    return new KF6Book(pdbFile, mobiEntryHeaders, kf8BoundaryOffset, resourceStart);
  }

  private readMobiEntryHeaders(buffer: ByteBuffer): MobiEntryHeaders {
    const palmDocHeader: PalmDocHeader = this.readPalmDocHeader(buffer);
    const mobiHeader: MobiHeader = this.readMobiHeader(buffer);
    let exth: Map<string, Object>;
    if ((mobiHeader.exthFlag & 0b1000000) !== 0) {
      buffer.position(mobiHeader.length + 16);
      exth = this.readExth(buffer.slice());
    } else {
      exth = new Map<string, Object>();
    }
    let kF8Header: KF8Header | null = null;
    if (mobiHeader.version >= 8) {
      kF8Header = this.readKF8Header(buffer);
    }
    return new MobiEntryHeaders(palmDocHeader, mobiHeader, exth, kF8Header);
  }

  private readExth(buffer: ByteBuffer): Map<string, Object> {
    const magic: string = readString(buffer, 0, 4);
    if (magic !== 'EXTH') {
      throw new Error('Invalid EXTH header');
    }
    const count: number = readUInt32(buffer, 8);
    let offset: number = 12;
    const map: Map<string, Object> = new Map<string, Object>();
    for (let i = 0; i < count; i++) {
      const type: number = readUInt32(buffer, offset);
      const length: number = readUInt32(buffer, offset + 4);
      const exthRecordType: ExthRecordType | undefined = MobiReader.exthRecordTypeMap.get(type);
      if (exthRecordType !== undefined) {
        const name: string = exthRecordType.name;
        let data: Object;
        if (exthRecordType.type === 'uint') {
          data = readUInt32(buffer, offset + 8);
        } else {
          data = readString(buffer, offset + 8, length - 8);
        }
        if (exthRecordType.many) {
          let existing: Object | undefined = map.get(name);
          if (existing === undefined) {
            const created: Array<string> = [];
            map.set(name, created);
            existing = created;
          }
          const array: Array<string> = existing as Array<string>;
          array.push(data as string);
        } else {
          map.set(name, data);
        }
      }
      offset += length;
    }
    return map;
  }

  private readPalmDocHeader(content: ByteBuffer): PalmDocHeader {
    const compression: number = readUInt16(content, 0);
    const numTextRecords: number = readUInt16(content, 8);
    const recordSize: number = readUInt16(content, 10);
    const encryption: number = readUInt16(content, 12);

    return new PalmDocHeader(compression, numTextRecords, recordSize, encryption);
  }

  private readMobiHeader(content: ByteBuffer): MobiHeader {
    const identifier: string = readString(content, 16, 4);

    if (identifier !== 'MOBI') {
      throw new Error('Missing MOBI header');
    }

    const length: number = readUInt32(content, 20);
    const type: number = readUInt32(content, 24);
    const encoding: number = readUInt32(content, 28);
    const uid: number = readUInt32(content, 32);
    const version: number = readUInt32(content, 36);
    const titleOffset: number = readUInt32(content, 84);
    const titleLength: number = readUInt32(content, 88);
    const localeRegion: number = readUInt8(content, 94);
    const localeLanguage: number = readUInt8(content, 95);
    const resourceStar: number = readUInt32(content, 108);
    const huffcdic: number = readUInt32(content, 112);
    const numHuffcdic: number = readUInt32(content, 116);
    const exthFlag: number = readUInt32(content, 128);
    const trailingFlags: number = readUInt32(content, 240);
    const indx: number = readUInt32(content, 244);
    let charset: CharsetCodec;
    if (encoding === 65001) {
      charset = forName('UTF-8');
    } else if (encoding === 1252) {
      charset = forName('windows-1252');
    } else {
      throw new Error('unknown charset ' + encoding);
    }
    const title: string = readString(content, titleOffset, titleLength, charset);

    const lang: Array<string | null> | undefined = MobiReader.mobiLangMap.get(localeLanguage);
    let language: string = '';
    if (lang !== undefined) {
      const index: number = localeRegion >> 2;
      const candidate: string | null = index >= 0 && index < lang.length ? lang[index] : null;
      if (candidate !== null) {
        language = candidate;
      } else if (lang.length > 0 && lang[0] !== null) {
        language = lang[0] as string;
      }
    }

    return new MobiHeader(
      identifier, length, type, encoding, uid, version, titleOffset, titleLength,
      localeRegion, localeLanguage, resourceStar, huffcdic, numHuffcdic, exthFlag,
      trailingFlags, indx, title, language
    );
  }

  private readKF8Header(content: ByteBuffer): KF8Header {
    const fdst: number = readUInt32(content, 192);
    const numFdst: number = readUInt32(content, 196);
    const frag: number = readUInt32(content, 248);
    const skel: number = readUInt32(content, 252);
    const guide: number = readUInt32(content, 260);

    return new KF8Header(fdst, numFdst, frag, skel, guide);
  }

  static readonly exthRecordTypeMap: Map<number, ExthRecordType> = new Map<number, ExthRecordType>([
    [100, new ExthRecordType('creator', 'string', true)],
    [101, new ExthRecordType('publisher')],
    [103, new ExthRecordType('description')],
    [104, new ExthRecordType('isbn')],
    [105, new ExthRecordType('subject', 'string', true)],
    [106, new ExthRecordType('date')],
    [108, new ExthRecordType('contributor', 'string', true)],
    [109, new ExthRecordType('rights')],
    [110, new ExthRecordType('subjectCode', 'string', true)],
    [112, new ExthRecordType('source', 'string', true)],
    [113, new ExthRecordType('asin')],
    [121, new ExthRecordType('boundary', 'uint')],
    [122, new ExthRecordType('fixedLayout')],
    [125, new ExthRecordType('numResources', 'uint')],
    [126, new ExthRecordType('originalResolution')],
    [127, new ExthRecordType('zeroGutter')],
    [128, new ExthRecordType('zeroMargin')],
    [129, new ExthRecordType('coverURI')],
    [132, new ExthRecordType('regionMagnification')],
    [201, new ExthRecordType('coverOffset', 'uint')],
    [202, new ExthRecordType('thumbnailOffset', 'uint')],
    [204, new ExthRecordType('creatorSoftware', 'uint')],
    [503, new ExthRecordType('title')],
    [524, new ExthRecordType('language', 'string', true)],
    [527, new ExthRecordType('pageProgressionDirection')],
  ]);

  static readonly mobiLangMap: Map<number, Array<string | null>> = new Map<number, Array<string | null>>([
    [1, ['ar', 'ar-SA', 'ar-IQ', 'ar-EG', 'ar-LY', 'ar-DZ', 'ar-MA', 'ar-TN', 'ar-OM',
      'ar-YE', 'ar-SY', 'ar-JO', 'ar-LB', 'ar-KW', 'ar-AE', 'ar-BH', 'ar-QA']],
    [2, ['bg']], [3, ['ca']],
    [4, ['zh', 'zh-TW', 'zh-CN', 'zh-HK', 'zh-SG']],
    [5, ['cs']], [6, ['da']],
    [7, ['de', 'de-DE', 'de-CH', 'de-AT', 'de-LU', 'de-LI']], [8, ['el']],
    [9, ['en', 'en-US', 'en-GB', 'en-AU', 'en-CA', 'en-NZ', 'en-IE', 'en-ZA',
      'en-JM', null, 'en-BZ', 'en-TT', 'en-ZW', 'en-PH']],
    [10, ['es', 'es-ES', 'es-MX', null, 'es-GT', 'es-CR', 'es-PA', 'es-DO',
      'es-VE', 'es-CO', 'es-PE', 'es-AR', 'es-EC', 'es-CL', 'es-UY', 'es-PY',
      'es-BO', 'es-SV', 'es-HN', 'es-NI', 'es-PR']],
    [11, ['fi']],
    [12, ['fr', 'fr-FR', 'fr-BE', 'fr-CA', 'fr-CH', 'fr-LU', 'fr-MC']],
    [13, ['he']], [14, ['hu']], [15, ['is']],
    [16, ['it', 'it-IT', 'it-CH']], [17, ['ja']], [18, ['ko']],
    [19, ['nl', 'nl-NL', 'nl-BE']], [20, ['no', 'nb', 'nn']],
    [21, ['pl']], [22, ['pt', 'pt-BR', 'pt-PT']], [23, ['rm']], [24, ['ro']], [25, ['ru']],
    [26, ['hr', null, 'sr']],
    [27, ['sk']], [28, ['sq']], [29, ['sv', 'sv-SE', 'sv-FI']], [30, ['th']], [31, ['tr']],
    [32, ['ur']], [33, ['id']],
    [34, ['uk']], [35, ['be']], [36, ['sl']], [37, ['et']], [38, ['lv']], [39, ['lt']],
    [41, ['fa']], [42, ['vi']],
    [43, ['hy']], [44, ['az']], [45, ['eu']], [46, ['hsb']], [47, ['mk']], [48, ['st']],
    [49, ['ts']], [50, ['tn']],
    [52, ['xh']], [53, ['zu']], [54, ['af']], [55, ['ka']], [56, ['fo']], [57, ['hi']],
    [58, ['mt']], [59, ['se']],
    [62, ['ms']], [63, ['kk']], [65, ['sw']],
    [67, ['uz', null, 'uz-UZ']], [68, ['tt']], [69, ['bn']],
    [70, ['pa']], [71, ['gu']], [72, ['or']], [73, ['ta']], [74, ['te']], [75, ['kn']],
    [76, ['ml']], [77, ['as']],
    [78, ['mr']], [79, ['sa']], [82, ['cy', 'cy-GB']],
    [83, ['gl', 'gl-ES']], [87, ['kok']], [97, ['ne']],
    [98, ['fy']]
  ]);
}
