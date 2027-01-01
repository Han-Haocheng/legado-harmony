// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/commons/io/XmlStreamReader.java
// （pin 2e2c63c3a7d2，818 行）。TS 侧把 Java 的重载构造器合并为按实参类型分派的一个构造器；
// package-private 静态/实例方法在 TS 侧为 public（供 replay 直接对拍），见 README「转写面」。

import type { InputStream, Reader } from "./javaIo.ts";
import {
  BufferedInputStream,
  HttpURLConnection,
  InputStreamReader,
  IOException,
  NullPointerException,
  URL,
  URLConnection,
  charsToString,
  decodeBytes,
  isSupportedCharset,
} from "./javaIo.ts";
import { BOMInputStream } from "./epubBomProxy.ts";
import {
  ByteOrderMark,
  UTF_16BE,
  UTF_16LE,
  UTF_32BE,
  UTF_32LE,
  UTF_8,
} from "./byteOrderMark.ts";
import { XmlStreamReaderException } from "./ioUtil.ts";

export class XmlStreamReader implements Reader {
  private static readonly BUFFER_SIZE: number = 8192;
  private static readonly UTF_8: string = "UTF-8";
  private static readonly US_ASCII: string = "US-ASCII";
  private static readonly UTF_16BE: string = "UTF-16BE";
  private static readonly UTF_16LE: string = "UTF-16LE";
  private static readonly UTF_32BE: string = "UTF-32BE";
  private static readonly UTF_32LE: string = "UTF-32LE";
  private static readonly UTF_16: string = "UTF-16";
  private static readonly UTF_32: string = "UTF-32";
  private static readonly EBCDIC: string = "CP1047";

  private static readonly BOMS: ByteOrderMark[] = [UTF_8, UTF_16BE, UTF_16LE, UTF_32BE, UTF_32LE];

  // UTF_16LE 与 UTF_32LE 的前两字节相同，猜测表顺序敏感。
  private static readonly XML_GUESS_BYTES: ByteOrderMark[] = [
    new ByteOrderMark("UTF-8", [0x3c, 0x3f, 0x78, 0x6d]),
    new ByteOrderMark("UTF-16BE", [0x00, 0x3c, 0x00, 0x3f]),
    new ByteOrderMark("UTF-16LE", [0x3c, 0x00, 0x3f, 0x00]),
    new ByteOrderMark("UTF-32BE", [0x00, 0x00, 0x00, 0x3c, 0x00, 0x00, 0x00, 0x3f, 0x00, 0x00, 0x00, 0x78, 0x00, 0x00, 0x00, 0x6d]),
    new ByteOrderMark("UTF-32LE", [0x3c, 0x00, 0x00, 0x00, 0x3f, 0x00, 0x00, 0x00, 0x78, 0x00, 0x00, 0x00, 0x6d, 0x00, 0x00, 0x00]),
    new ByteOrderMark("CP1047", [0x4c, 0x6f, 0xa7, 0x94]),
  ];

  private static readonly RAW_EX_1: string = "Invalid encoding, BOM [{0}] XML guess [{1}] XML prolog [{2}] encoding mismatch";
  private static readonly RAW_EX_2: string = "Invalid encoding, BOM [{0}] XML guess [{1}] XML prolog [{2}] unknown BOM";
  private static readonly HTTP_EX_1: string = "Invalid encoding, CT-MIME [{0}] CT-Enc [{1}] BOM [{2}] XML guess [{3}] XML prolog [{4}], BOM must be NULL";
  private static readonly HTTP_EX_2: string = "Invalid encoding, CT-MIME [{0}] CT-Enc [{1}] BOM [{2}] XML guess [{3}] XML prolog [{4}], encoding mismatch";
  private static readonly HTTP_EX_3: string = "Invalid encoding, CT-MIME [{0}] CT-Enc [{1}] BOM [{2}] XML guess [{3}] XML prolog [{4}], Invalid MIME";

  private reader: InputStreamReader | null = null;
  private encoding: string = "";
  private defaultEncoding: string | null = null;

  /** Java 重载构造器按实参类型合并：(in)/(in,lenient)/(in,lenient,def)/(url)/(conn,def)/(in,ct)/(in,ct,lenient)/(in,ct,lenient,def)。 */
  public constructor(first: InputStream | URL | URLConnection, b?: boolean | string | null,
                      c?: boolean | string | null, d?: string | null) {
    if (first instanceof URL) {
      this.initConnection(first.openConnection(), null);
      return;
    }
    if (first instanceof URLConnection) {
      const defEnc: string | null = typeof b === "string" ? b : null;
      this.initConnection(first, defEnc);
      return;
    }
    const inputStream: InputStream = first;
    if (typeof b === "string") {
      const lenient: boolean = typeof c === "boolean" ? c : true;
      const defEnc2: string | null = typeof d === "string" ? d : null;
      this.initHttpStream(inputStream, b, lenient, defEnc2);
      return;
    }
    if (typeof b === "boolean") {
      const defEnc3: string | null = typeof c === "string" ? c : null;
      this.initRawStream(inputStream, b, defEnc3);
      return;
    }
    this.initRawStream(inputStream, true, null);
  }

  private initRawStream(inputStream: InputStream, lenient: boolean, defaultEncoding: string | null): void {
    if (inputStream === null || inputStream === undefined) {
      throw new NullPointerException("inputStream");
    }
    this.defaultEncoding = defaultEncoding;
    const bom: BOMInputStream = new BOMInputStream(new BufferedInputStream(inputStream, XmlStreamReader.BUFFER_SIZE), false, XmlStreamReader.BOMS);
    const pis: BOMInputStream = new BOMInputStream(bom, true, XmlStreamReader.XML_GUESS_BYTES);
    this.encoding = this.doRawStream(bom, pis, lenient);
    this.reader = new InputStreamReader(pis, this.encoding);
  }

  private initConnection(conn: URLConnection | null, defaultEncoding: string | null): void {
    if (conn === null || conn === undefined) {
      throw new NullPointerException("conm");
    }
    this.defaultEncoding = defaultEncoding;
    const lenient: boolean = true;
    const contentType: string | null = conn.getContentType();
    const inputStream: InputStream = conn.getInputStream();
    const bom: BOMInputStream = new BOMInputStream(new BufferedInputStream(inputStream, XmlStreamReader.BUFFER_SIZE), false, XmlStreamReader.BOMS);
    const pis: BOMInputStream = new BOMInputStream(bom, true, XmlStreamReader.XML_GUESS_BYTES);
    if (conn instanceof HttpURLConnection || contentType !== null) {
      this.encoding = this.processHttpStream(bom, pis, contentType, lenient);
    } else {
      this.encoding = this.doRawStream(bom, pis, lenient);
    }
    this.reader = new InputStreamReader(pis, this.encoding);
  }

  private initHttpStream(inputStream: InputStream, httpContentType: string | null, lenient: boolean,
                         defaultEncoding: string | null): void {
    if (inputStream === null || inputStream === undefined) {
      throw new NullPointerException("inputStream");
    }
    this.defaultEncoding = defaultEncoding;
    const bom: BOMInputStream = new BOMInputStream(new BufferedInputStream(inputStream, XmlStreamReader.BUFFER_SIZE), false, XmlStreamReader.BOMS);
    const pis: BOMInputStream = new BOMInputStream(bom, true, XmlStreamReader.XML_GUESS_BYTES);
    this.encoding = this.processHttpStream(bom, pis, httpContentType, lenient);
    this.reader = new InputStreamReader(pis, this.encoding);
  }

  public getDefaultEncoding(): string | null {
    return this.defaultEncoding;
  }

  public getEncoding(): string {
    return this.encoding;
  }

  public read(buf?: number[], off: number = 0, len: number = -1): number {
    const r: InputStreamReader | null = this.reader;
    if (r === null) {
      throw new IOException("Stream closed");
    }
    if (buf === undefined) {
      return r.read();
    }
    return r.read(buf, off, len);
  }

  public close(): void {
    const r: InputStreamReader | null = this.reader;
    if (r !== null) {
      r.close();
    }
  }

  private doRawStream(bom: BOMInputStream, pis: BOMInputStream, lenient: boolean): string {
    const bomEnc: string | null = bom.getBOMCharsetName();
    const xmlGuessEnc: string | null = pis.getBOMCharsetName();
    const xmlEnc: string | null = XmlStreamReader.getXmlProlog(pis, xmlGuessEnc);
    try {
      return this.calculateRawEncoding(bomEnc, xmlGuessEnc, xmlEnc);
    } catch (error) {
      if (error instanceof XmlStreamReaderException) {
        if (lenient) {
          return this.doLenientDetection(null, error);
        }
      }
      throw error;
    }
  }

  private processHttpStream(bom: BOMInputStream, pis: BOMInputStream, httpContentType: string | null,
                             lenient: boolean): string {
    const bomEnc: string | null = bom.getBOMCharsetName();
    const xmlGuessEnc: string | null = pis.getBOMCharsetName();
    const xmlEnc: string | null = XmlStreamReader.getXmlProlog(pis, xmlGuessEnc);
    try {
      return this.calculateHttpEncoding(httpContentType, bomEnc, xmlGuessEnc, xmlEnc, lenient);
    } catch (error) {
      if (error instanceof XmlStreamReaderException) {
        if (lenient) {
          return this.doLenientDetection(httpContentType, error);
        }
      }
      throw error;
    }
  }

  private doLenientDetection(httpContentType: string | null, ex: XmlStreamReaderException): string {
    let ct: string | null = httpContentType;
    let e: XmlStreamReaderException = ex;
    if (ct !== null && ct.startsWith("text/html")) {
      ct = ct.substring("text/html".length);
      ct = "text/xml" + ct;
      try {
        return this.calculateHttpEncoding(ct, e.getBomEncoding(), e.getXmlGuessEncoding(), e.getXmlEncoding(), true);
      } catch (error) {
        e = error as XmlStreamReaderException;
      }
    }
    let encoding: string | null = e.getXmlEncoding();
    if (encoding === null) {
      encoding = e.getContentTypeEncoding();
    }
    if (encoding === null) {
      encoding = this.defaultEncoding === null ? XmlStreamReader.UTF_8 : this.defaultEncoding;
    }
    return encoding;
  }

  public calculateRawEncoding(bomEnc: string | null, xmlGuessEnc: string | null, xmlEnc: string | null): string {
    if (bomEnc === null) {
      if (xmlGuessEnc === null || xmlEnc === null) {
        return this.defaultEncoding === null ? XmlStreamReader.UTF_8 : this.defaultEncoding;
      }
      if (xmlEnc === XmlStreamReader.UTF_16 && (xmlGuessEnc === XmlStreamReader.UTF_16BE || xmlGuessEnc === XmlStreamReader.UTF_16LE)) {
        return xmlGuessEnc;
      }
      return xmlEnc;
    }
    if (bomEnc === XmlStreamReader.UTF_8) {
      if (xmlGuessEnc !== null && xmlGuessEnc !== XmlStreamReader.UTF_8) {
        const msg: string = fmt(XmlStreamReader.RAW_EX_1, [bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, bomEnc, xmlGuessEnc, xmlEnc);
      }
      if (xmlEnc !== null && xmlEnc !== XmlStreamReader.UTF_8) {
        const msg: string = fmt(XmlStreamReader.RAW_EX_1, [bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, bomEnc, xmlGuessEnc, xmlEnc);
      }
      return bomEnc;
    }
    if (bomEnc === XmlStreamReader.UTF_16BE || bomEnc === XmlStreamReader.UTF_16LE) {
      if (xmlGuessEnc !== null && xmlGuessEnc !== bomEnc) {
        const msg: string = fmt(XmlStreamReader.RAW_EX_1, [bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, bomEnc, xmlGuessEnc, xmlEnc);
      }
      if (xmlEnc !== null && xmlEnc !== XmlStreamReader.UTF_16 && xmlEnc !== bomEnc) {
        const msg: string = fmt(XmlStreamReader.RAW_EX_1, [bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, bomEnc, xmlGuessEnc, xmlEnc);
      }
      return bomEnc;
    }
    if (bomEnc === XmlStreamReader.UTF_32BE || bomEnc === XmlStreamReader.UTF_32LE) {
      if (xmlGuessEnc !== null && xmlGuessEnc !== bomEnc) {
        const msg: string = fmt(XmlStreamReader.RAW_EX_1, [bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, bomEnc, xmlGuessEnc, xmlEnc);
      }
      if (xmlEnc !== null && xmlEnc !== XmlStreamReader.UTF_32 && xmlEnc !== bomEnc) {
        const msg: string = fmt(XmlStreamReader.RAW_EX_1, [bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, bomEnc, xmlGuessEnc, xmlEnc);
      }
      return bomEnc;
    }
    const msg: string = fmt(XmlStreamReader.RAW_EX_2, [bomEnc, xmlGuessEnc, xmlEnc]);
    throw new XmlStreamReaderException(msg, bomEnc, xmlGuessEnc, xmlEnc);
  }

  public calculateHttpEncoding(httpContentType: string | null, bomEnc: string | null, xmlGuessEnc: string | null,
                               xmlEnc: string | null, lenient: boolean): string {
    if (lenient && xmlEnc !== null) {
      return xmlEnc;
    }
    const cTMime: string | null = XmlStreamReader.getContentTypeMime(httpContentType);
    const cTEnc: string | null = XmlStreamReader.getContentTypeEncoding(httpContentType);
    const appXml: boolean = XmlStreamReader.isAppXml(cTMime);
    const textXml: boolean = XmlStreamReader.isTextXml(cTMime);
    if (!appXml && !textXml) {
      const msg: string = fmt(XmlStreamReader.HTTP_EX_3, [cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc]);
      throw new XmlStreamReaderException(msg, cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc);
    }
    if (cTEnc === null) {
      if (appXml) {
        return this.calculateRawEncoding(bomEnc, xmlGuessEnc, xmlEnc);
      }
      return this.defaultEncoding === null ? XmlStreamReader.US_ASCII : this.defaultEncoding;
    }
    if (cTEnc === XmlStreamReader.UTF_16BE || cTEnc === XmlStreamReader.UTF_16LE) {
      if (bomEnc !== null) {
        const msg: string = fmt(XmlStreamReader.HTTP_EX_1, [cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc);
      }
      return cTEnc;
    }
    if (cTEnc === XmlStreamReader.UTF_16) {
      if (bomEnc !== null && bomEnc.startsWith(XmlStreamReader.UTF_16)) {
        return bomEnc;
      }
      const msg: string = fmt(XmlStreamReader.HTTP_EX_2, [cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc]);
      throw new XmlStreamReaderException(msg, cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc);
    }
    if (cTEnc === XmlStreamReader.UTF_32BE || cTEnc === XmlStreamReader.UTF_32LE) {
      if (bomEnc !== null) {
        const msg: string = fmt(XmlStreamReader.HTTP_EX_1, [cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc]);
        throw new XmlStreamReaderException(msg, cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc);
      }
      return cTEnc;
    }
    if (cTEnc === XmlStreamReader.UTF_32) {
      if (bomEnc !== null && bomEnc.startsWith(XmlStreamReader.UTF_32)) {
        return bomEnc;
      }
      const msg: string = fmt(XmlStreamReader.HTTP_EX_2, [cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc]);
      throw new XmlStreamReaderException(msg, cTMime, cTEnc, bomEnc, xmlGuessEnc, xmlEnc);
    }
    return cTEnc;
  }

  public static getContentTypeMime(httpContentType: string | null): string | null {
    let mime: string | null = null;
    if (httpContentType !== null) {
      const i: number = httpContentType.indexOf(";");
      if (i >= 0) {
        mime = httpContentType.substring(0, i);
      } else {
        mime = httpContentType;
      }
      mime = mime.trim();
    }
    return mime;
  }

  // 上游 Java 写法 ([.[^; "']]*) 是 Java 字符类并集（. 与 [^; "']），等价于 [^; "']*。
  private static readonly CHARSET_PATTERN: RegExp = /charset=["']?([^; "']*)["']?/;

  public static getContentTypeEncoding(httpContentType: string | null): string | null {
    let encoding: string | null = null;
    if (httpContentType !== null) {
      const i: number = httpContentType.indexOf(";");
      if (i > -1) {
        const postMime: string = httpContentType.substring(i + 1);
        const m: RegExpExecArray | null = XmlStreamReader.CHARSET_PATTERN.exec(postMime);
        encoding = m !== null ? m[1] : null;
        encoding = encoding !== null ? encoding.toUpperCase() : null;
      }
    }
    return encoding;
  }

  public static readonly ENCODING_PATTERN: RegExp = /<\?xml.*encoding[\s]*=[\s]*((?:".[^"]*")|(?:'.[^']*'))/;

  private static bytesToString(bytes: number[], offset: number, length: number, guessedEnc: string): string {
    return charsToString(decodeBytes(bytes.slice(0, length), guessedEnc));
  }

  private static getXmlProlog(inputStream: InputStream, guessedEnc: string | null): string | null {
    let encoding: string | null = null;
    if (guessedEnc !== null) {
      const bytes: number[] = new Array<number>(XmlStreamReader.BUFFER_SIZE).fill(0);
      inputStream.mark(XmlStreamReader.BUFFER_SIZE);
      let offset: number = 0;
      let max: number = XmlStreamReader.BUFFER_SIZE;
      let c: number = inputStream.read(bytes, offset, max);
      let firstGT: number = -1;
      let xmlProlog: string = "";
      while (c !== -1 && firstGT === -1 && offset < XmlStreamReader.BUFFER_SIZE) {
        offset += c;
        max -= c;
        c = inputStream.read(bytes, offset, max);
        xmlProlog = XmlStreamReader.bytesToString(bytes, 0, offset, guessedEnc);
        firstGT = xmlProlog.indexOf(">");
      }
      if (firstGT === -1) {
        if (c === -1) {
          throw new IOException("Unexpected end of XML stream");
        }
        throw new IOException("XML prolog or ROOT element not found on first " + offset + " bytes");
      }
      const bytesRead: number = offset;
      if (bytesRead > 0) {
        inputStream.reset();
        let prolog: string = xmlProlog.substring(0, firstGT + 1);
        prolog = prolog.replace(/\r/g, "");
        prolog = prolog.replace(/\n/g, "");
        const m: RegExpExecArray | null = XmlStreamReader.ENCODING_PATTERN.exec(prolog);
        if (m !== null) {
          encoding = m[1].toUpperCase();
          encoding = encoding.substring(1, encoding.length - 1);
        }
      }
    }
    let isSupportedEncoding: boolean;
    try {
      isSupportedEncoding = isSupportedCharset(encoding);
    } catch (error) {
      return null;
    }
    if (isSupportedEncoding) {
      return encoding;
    }
    return null;
  }

  public static isAppXml(mime: string | null): boolean {
    if (mime === null) {
      return false;
    }
    if (mime === "application/xml" || mime === "application/xml-dtd" || mime === "application/xml-external-parsed-entity") {
      return true;
    }
    return mime.startsWith("application/") && mime.endsWith("+xml");
  }

  public static isTextXml(mime: string | null): boolean {
    if (mime === null) {
      return false;
    }
    if (mime === "text/xml" || mime === "text/xml-external-parsed-entity") {
      return true;
    }
    return mime.startsWith("text/") && mime.endsWith("+xml");
  }
}

/** MessageFormat.format 的最小子集：{0}..{n} 顺序替换（上游 5 个模板均无引号/格式说明符）。 */
function fmt(pattern: string, args: (string | null)[]): string {
  let out: string = pattern;
  for (let i: number = 0; i < args.length; i++) {
    const v: string = args[i] === null ? "null" : (args[i] as string);
    out = out.split("{" + i + "}").join(v);
  }
  return out;
}
