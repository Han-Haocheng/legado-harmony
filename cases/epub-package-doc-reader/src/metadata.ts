// epub-metadata 的 ArkTS 转写主体：me.ag2s.epublib.domain 的 Metadata 及其闭包值对象。
// 与上游 Java 逐类对应（Metadata / Identifier / Author / Date / MediaType / MediaTypes /
// PackageDocumentBase 的 dateFormat·version / StringUtil 的 7 个被消费静态方法）。
// 转写面与证据边界见 cases/epub-metadata/README.md。
import { RELATOR_AUTHOR, Relator } from "./relator.ts";

/** Java 异常的最小等价物：golden 里断言的是类型简单名与消息，故 name 必须对齐。 */
export class IllegalArgumentException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

export class NullPointerException extends Error {
  constructor() {
    super("");
    this.name = "NullPointerException";
  }
}

/** java.lang.String.hashCode()：h = 31*h + charCodeAt(i)，按 32 位有符号收敛。 */
export function javaStringHashCode(text: string): number {
  let hash: number = 0;
  for (let i = 0; i < text.length; i++) {
    hash = (hash * 31 + text.charCodeAt(i)) | 0;
  }
  return hash;
}

/** Character.isWhitespace(char)：Zs/Zl/Zp 去掉三个非断行空格，外加 tab/LF/VT/FF/CR 与 0x1C–0x1F。 */
function isWhitespaceChar(code: number): boolean {
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) {
    return true;
  }
  if (code >= 0x1c && code <= 0x1f) {
    return true;
  }
  if (code === 0x00a0 || code === 0x2007 || code === 0x202f) {
    return false;
  }
  if (code === 0x20 || code === 0x1680 || code === 0x205f || code === 0x3000) {
    return true;
  }
  if (code >= 0x2000 && code <= 0x200a) {
    return true;
  }
  return code === 0x2028 || code === 0x2029;
}

/**
 * me.ag2s.epublib.util.StringUtil 的**被消费子集**（7 个方法）：闭包里其余方法
 * （collapsePathDots / startsWithIgnoreCase / substringBefore(Last) / substringAfter(Last) /
 *  formatHtml / toString）不在本切片行为面内，见 README「转写面（重要）」。
 */
export class StringUtil {
  static isNotBlank(text: string | null): boolean {
    return !StringUtil.isBlank(text);
  }

  static isBlank(text: string | null): boolean {
    if (StringUtil.isEmpty(text)) {
      return true;
    }
    const value: string = text === null ? "" : text;
    for (let i = 0; i < value.length; i++) {
      if (!isWhitespaceChar(value.charCodeAt(i))) {
        return false;
      }
    }
    return true;
  }

  static isEmpty(text: string | null): boolean {
    return text === null || text.length === 0;
  }

  static endsWithIgnoreCase(source: string | null, suffix: string | null): boolean {
    if (StringUtil.isEmpty(suffix)) {
      return true;
    }
    if (StringUtil.isEmpty(source)) {
      return false;
    }
    const src: string = source === null ? "" : source;
    const suf: string = suffix === null ? "" : suffix;
    if (suf.length > src.length) {
      return false;
    }
    return src.substring(src.length - suf.length).toLowerCase().endsWith(suf.toLowerCase());
  }

  /** Java 是 defaultIfNull(text) 与 defaultIfNull(text, defaultValue) 两个重载；这里拆成两个方法。 */
  static defaultIfNull(text: string | null): string {
    return text === null ? "" : text;
  }

  static defaultIfNullOr(text: string | null, defaultValue: string): string {
    return text === null ? defaultValue : text;
  }

  static equals(text1: string | null, text2: string | null): boolean {
    if (text1 === null) {
      return text2 === null;
    }
    return text1 === text2;
  }

  /** Java: int result = 31; for (String value : values) result ^= String.valueOf(value).hashCode(); */
  static hashCode(...values: (string | null)[]): number {
    let result: number = 31;
    for (const value of values) {
      const text: string = value === null ? "null" : value;
      result = result ^ javaStringHashCode(text);
    }
    return result;
  }
}

/** me.ag2s.epublib.epub.PackageDocumentBase 的被消费常量（dateFormat / version）。 */
export class PackageDocumentBase {
  static readonly version: string = "version";
  static readonly dateFormat: string = "yyyy-MM-dd";
}

/** javax.xml.namespace.QName 的最小等价物：namespaceURI + localPart，toString/equals/hashCode 同 JDK。 */
export class QName {
  private readonly namespaceUri: string;
  private readonly localPart: string;

  constructor(namespaceURI: string | null, localPart?: string) {
    let ns: string | null = namespaceURI;
    let local: string | undefined = localPart;
    if (local === undefined) {
      // javax.xml.namespace.QName(String localPart) 单参构造：namespaceURI = ""。
      local = namespaceURI as string;
      ns = "";
    }
    if (local === null) {
      throw new Error("localPart cannot be null");
    }
    this.namespaceUri = ns === null ? "" : ns;
    this.localPart = local;
  }

  getLocalPart(): string {
    return this.localPart;
  }

  getNamespaceURI(): string {
    return this.namespaceUri;
  }

  toString(): string {
    if (this.namespaceUri.length === 0) {
      return this.localPart;
    }
    return "{" + this.namespaceUri + "}" + this.localPart;
  }

  equals(other: Object | null): boolean {
    if (!(other instanceof QName)) {
      return false;
    }
    return this.localPart === other.getLocalPart() && this.namespaceUri === other.getNamespaceURI();
  }

  hashCode(): number {
    return javaStringHashCode(this.localPart) ^ javaStringHashCode(this.namespaceUri);
  }
}

class QNameEntry {
  key: QName;
  value: string;

  constructor(key: QName, value: string) {
    this.key = key;
    this.value = value;
  }
}

/** Map<QName,String> 的等价容器：键按 QName.equals 判等（ArkTS 的 Map 用引用相等，语义不同）。 */
export class QNameMap {
  private entries: QNameEntry[] = [];

  get(key: QName): string | null {
    for (const entry of this.entries) {
      if (entry.key.equals(key)) {
        return entry.value;
      }
    }
    return null;
  }

  put(key: QName, value: string): void {
    for (const entry of this.entries) {
      if (entry.key.equals(key)) {
        entry.value = value;
        return;
      }
    }
    this.entries.push(new QNameEntry(key, value));
  }

  size(): number {
    return this.entries.length;
  }

  entryList(): QNameEntry[] {
    return this.entries;
  }
}

export class MediaType {
  private readonly nameValue: string | null;
  private readonly defaultExtensionValue: string | null;
  private readonly extensionsValue: string[];

  constructor(name: string | null, defaultExtension: string | null, extensions?: string[]) {
    this.nameValue = name;
    this.defaultExtensionValue = defaultExtension;
    if (extensions === undefined) {
      this.extensionsValue = defaultExtension === null ? [] : [defaultExtension];
    } else {
      this.extensionsValue = extensions;
    }
  }

  getName(): string | null {
    return this.nameValue;
  }

  getDefaultExtension(): string | null {
    return this.defaultExtensionValue;
  }

  getExtensions(): string[] {
    return this.extensionsValue;
  }

  hashCode(): number {
    if (this.nameValue === null) {
      return 0;
    }
    return javaStringHashCode(this.nameValue);
  }

  equals(other: Object | null): boolean {
    if (!(other instanceof MediaType)) {
      return false;
    }
    const otherName: string | null = other.getName();
    if (this.nameValue === null) {
      throw new NullPointerException();
    }
    return this.nameValue === otherName;
  }

  toString(): string | null {
    return this.nameValue;
  }
}

export class MediaTypes {
  static readonly XHTML: MediaType = new MediaType("application/xhtml+xml", ".xhtml", [".htm", ".html", ".xhtml"]);
  static readonly EPUB: MediaType = new MediaType("application/epub+zip", ".epub");
  static readonly NCX: MediaType = new MediaType("application/x-dtbncx+xml", ".ncx");
  static readonly JAVASCRIPT: MediaType = new MediaType("text/javascript", ".js");
  static readonly CSS: MediaType = new MediaType("text/css", ".css");
  static readonly JPG: MediaType = new MediaType("image/jpeg", ".jpg", [".jpg", ".jpeg"]);
  static readonly PNG: MediaType = new MediaType("image/png", ".png");
  static readonly GIF: MediaType = new MediaType("image/gif", ".gif");
  static readonly SVG: MediaType = new MediaType("image/svg+xml", ".svg");
  static readonly WEBP: MediaType = new MediaType("image/webp", ".webp");
  static readonly TTF: MediaType = new MediaType("application/x-truetype-font", ".ttf");
  static readonly OPENTYPE: MediaType = new MediaType("application/vnd.ms-opentype", ".otf");
  static readonly WOFF: MediaType = new MediaType("application/font-woff", ".woff");
  static readonly MP3: MediaType = new MediaType("audio/mpeg", ".mp3");
  static readonly OGG: MediaType = new MediaType("audio/ogg", ".ogg");
  static readonly MP4: MediaType = new MediaType("video/mp4", ".mp4");
  static readonly SMIL: MediaType = new MediaType("application/smil+xml", ".smil");
  static readonly XPGT: MediaType = new MediaType("application/adobe-page-template+xml", ".xpgt");
  static readonly PLS: MediaType = new MediaType("application/pls+xml", ".pls");
  static readonly UNKNOWN: MediaType = new MediaType("application/octet-stream", "");

  static readonly mediaTypes: MediaType[] = [
    MediaTypes.XHTML, MediaTypes.EPUB, MediaTypes.JPG, MediaTypes.PNG, MediaTypes.GIF,
    MediaTypes.WEBP, MediaTypes.CSS, MediaTypes.SVG, MediaTypes.TTF, MediaTypes.NCX,
    MediaTypes.XPGT, MediaTypes.OPENTYPE, MediaTypes.WOFF, MediaTypes.SMIL, MediaTypes.PLS,
    MediaTypes.JAVASCRIPT, MediaTypes.MP3, MediaTypes.MP4, MediaTypes.OGG, MediaTypes.UNKNOWN,
  ];

  static readonly mediaTypesByName: Map<string, MediaType> = MediaTypes.buildRegistry();

  private static buildRegistry(): Map<string, MediaType> {
    const registry: Map<string, MediaType> = new Map<string, MediaType>();
    for (const mediaType of MediaTypes.mediaTypes) {
      const name: string | null = mediaType.getName();
      if (name !== null) {
        registry.set(name, mediaType);
      }
    }
    return registry;
  }

  static isBitmapImage(mediaType: MediaType | null): boolean {
    return mediaType === MediaTypes.JPG || mediaType === MediaTypes.PNG
      || mediaType === MediaTypes.GIF || mediaType === MediaTypes.WEBP;
  }

  static isImage(mediaType: MediaType | null): boolean {
    return mediaType === MediaTypes.JPG || mediaType === MediaTypes.PNG
      || mediaType === MediaTypes.GIF || mediaType === MediaTypes.SVG
      || mediaType === MediaTypes.WEBP;
  }

  static determineMediaType(filename: string | null): MediaType | null {
    const registry: Map<string, MediaType> = MediaTypes.mediaTypesByName;
    const names: string[] = [];
    registry.forEach((value: MediaType, key: string): void => {
      names.push(key);
    });
    for (const name of names) {
      const mediaType: MediaType | undefined = registry.get(name);
      if (mediaType === undefined) {
        continue;
      }
      for (const extension of mediaType.getExtensions()) {
        if (StringUtil.endsWithIgnoreCase(filename, extension)) {
          return mediaType;
        }
      }
    }
    return null;
  }

  static getMediaTypeByName(mediaTypeName: string): MediaType | null {
    const found: MediaType | undefined = MediaTypes.mediaTypesByName.get(mediaTypeName);
    return found === undefined ? null : found;
  }
}

export class IdentifierScheme {
  static readonly UUID: string = "UUID";
  static readonly ISBN: string = "ISBN";
  static readonly URL: string = "URL";
  static readonly URI: string = "URI";
}

function randomUuidV4(): string {
  const hex: string = "0123456789abcdef";
  let out: string = "";
  for (let i = 0; i < 36; i++) {
    if (i === 8 || i === 13 || i === 18 || i === 23) {
      out += "-";
      continue;
    }
    let digit: number = Math.floor(Math.random() * 16);
    if (i === 14) {
      digit = 4;
    }
    if (i === 19) {
      digit = 8 + Math.floor(Math.random() * 4);
    }
    out += hex.charAt(digit);
  }
  return out;
}

export class Identifier {
  private bookId: boolean = false;
  private scheme: string | null;
  private value: string | null;

  constructor(scheme: string | null, value: string | null) {
    this.scheme = scheme;
    this.value = value;
  }

  /** Java 的 no-arg 构造：scheme "UUID" + 随机 v4。 */
  static create(): Identifier {
    return new Identifier(IdentifierScheme.UUID, randomUuidV4());
  }

  static getBookIdIdentifier(identifiers: Identifier[] | null): Identifier | null {
    if (identifiers === null || identifiers.length === 0) {
      return null;
    }
    let result: Identifier | null = null;
    for (const identifier of identifiers) {
      if (identifier.isBookId()) {
        result = identifier;
        break;
      }
    }
    if (result === null) {
      result = identifiers[0];
    }
    return result;
  }

  getScheme(): string | null {
    return this.scheme;
  }

  setScheme(scheme: string | null): void {
    this.scheme = scheme;
  }

  getValue(): string | null {
    return this.value;
  }

  setValue(value: string | null): void {
    this.value = value;
  }

  setBookId(bookId: boolean): void {
    this.bookId = bookId;
  }

  isBookId(): boolean {
    return this.bookId;
  }

  hashCode(): number {
    return javaStringHashCode(StringUtil.defaultIfNull(this.scheme))
      ^ javaStringHashCode(StringUtil.defaultIfNull(this.value));
  }

  equals(other: Object | null): boolean {
    if (!(other instanceof Identifier)) {
      return false;
    }
    return StringUtil.equals(this.scheme, other.getScheme())
      && StringUtil.equals(this.value, other.getValue());
  }

  toString(): string {
    if (StringUtil.isBlank(this.scheme)) {
      return "" + this.value;
    }
    return "" + this.scheme + ":" + this.value;
  }
}

export class Event {
  static readonly PUBLICATION: Event = new Event("publication");
  static readonly MODIFICATION: Event = new Event("modification");
  static readonly CREATION: Event = new Event("creation");

  private readonly value: string;

  private constructor(value: string) {
    this.value = value;
  }

  static values(): Event[] {
    return [Event.PUBLICATION, Event.MODIFICATION, Event.CREATION];
  }

  static fromValue(v: string | null): Event | null {
    for (const candidate of Event.values()) {
      if (candidate.value === v) {
        return candidate;
      }
    }
    return null;
  }

  toString(): string {
    return this.value;
  }
}

class CivilDate {
  year: number;
  month: number;
  day: number;

  constructor(year: number, month: number, day: number) {
    this.year = year;
    this.month = month;
    this.day = day;
  }
}

/** 纯算术的 UTC 日历换算（Howard Hinnant civil_from_days），不依赖宿主 Date/时区。 */
function civilFromDays(daysSinceEpoch: number): CivilDate {
  const z: number = daysSinceEpoch + 719468;
  const era: number = Math.floor(z / 146097);
  const dayOfEra: number = z - era * 146097;
  const yearOfEra: number = Math.floor(
    (dayOfEra - Math.floor(dayOfEra / 1460) + Math.floor(dayOfEra / 36524)
      - Math.floor(dayOfEra / 146096)) / 365,
  );
  const yearBase: number = yearOfEra + era * 400;
  const dayOfYear: number = dayOfEra
    - (365 * yearOfEra + Math.floor(yearOfEra / 4) - Math.floor(yearOfEra / 100));
  const mp: number = Math.floor((5 * dayOfYear + 2) / 153);
  const day: number = dayOfYear - Math.floor((153 * mp + 2) / 5) + 1;
  const month: number = mp < 10 ? mp + 3 : mp - 9;
  return new CivilDate(month <= 2 ? yearBase + 1 : yearBase, month, day);
}

function padLeft(value: number, width: number): string {
  let text: string = "" + value;
  while (text.length < width) {
    text = "0" + text;
  }
  return text;
}

export class Date {
  private event: Event | null;
  private dateString: string | null;

  private constructor(dateString: string | null, event: Event | null) {
    this.dateString = dateString;
    this.event = event;
  }

  /** Java: Date(String dateString) → this(dateString, (Event) null)，不做 checkDate。 */
  static fromString(dateString: string | null): Date {
    return new Date(dateString, null);
  }

  /** Java: Date(String dateString, Event event) → 直接赋值，不做 checkDate。 */
  static fromStringEvent(dateString: string | null, event: Event | null): Date {
    return new Date(dateString, event);
  }

  /** Java: Date(String dateString, String event) → checkDate(dateString) + Event.fromValue(event)。 */
  static fromStringEventCode(dateString: string | null, event: string | null): Date {
    const checked: string = Date.checkDate(dateString);
    const parsed: Event | null = Event.fromValue(event);
    return new Date(checked, parsed);
  }

  /** Java: Date(java.util.Date date) → this(date, (Event) null)。 */
  static fromEpoch(millis: number): Date {
    return new Date(Date.formatEpoch(millis), null);
  }

  /** Java: Date(java.util.Date date, Event event)。 */
  static fromEpochEvent(millis: number, event: Event | null): Date {
    return new Date(Date.formatEpoch(millis), event);
  }

  /** Java: Date(java.util.Date date, String event)。 */
  static fromEpochEventCode(millis: number, event: string | null): Date {
    return Date.fromStringEventCode(Date.formatEpoch(millis), event);
  }

  private static checkDate(dateString: string | null): string {
    if (dateString === null) {
      throw new IllegalArgumentException("Cannot create a date from a blank string");
    }
    return dateString;
  }

  /** SimpleDateFormat("yyyy-MM-dd", Locale.US) 在 UTC 下的输出。 */
  private static formatEpoch(millis: number): string {
    const days: number = Math.floor(millis / 86400000);
    const civil: CivilDate = civilFromDays(days);
    return padLeft(civil.year, 4) + "-" + padLeft(civil.month, 2) + "-" + padLeft(civil.day, 2);
  }

  getValue(): string | null {
    return this.dateString;
  }

  getEvent(): Event | null {
    return this.event;
  }

  setEvent(event: Event | null): void {
    this.event = event;
  }

  toString(): string | null {
    if (this.event === null) {
      return this.dateString;
    }
    return "" + this.event.toString() + ":" + this.dateString;
  }
}

export class Author {
  private firstname: string | null;
  private lastname: string | null;
  private relator: Relator = RELATOR_AUTHOR;

  constructor(firstname: string | null, lastname: string | null) {
    this.firstname = firstname;
    this.lastname = lastname;
  }

  /** Java: Author(String singleName) → this("", singleName)。 */
  static fromSingleName(singleName: string | null): Author {
    return new Author("", singleName);
  }

  getFirstname(): string | null {
    return this.firstname;
  }

  setFirstname(firstname: string | null): void {
    this.firstname = firstname;
  }

  getLastname(): string | null {
    return this.lastname;
  }

  setLastname(lastname: string | null): void {
    this.lastname = lastname;
  }

  toString(): string {
    return "" + this.lastname + ", " + this.firstname;
  }

  hashCode(): number {
    return StringUtil.hashCode(this.firstname, this.lastname);
  }

  equals(other: Object | null): boolean {
    if (!(other instanceof Author)) {
      return false;
    }
    return StringUtil.equals(this.firstname, other.getFirstname())
      && StringUtil.equals(this.lastname, other.getLastname());
  }

  setRole(code: string | null): void {
    let result: Relator | null = Relator.byCode(code);
    if (result === null) {
      result = RELATOR_AUTHOR;
    }
    this.relator = result;
  }

  getRelator(): Relator {
    return this.relator;
  }

  setRelator(relator: Relator): void {
    this.relator = relator;
  }
}

export class Metadata {
  static readonly DEFAULT_LANGUAGE: string = "en";

  private autoGeneratedId: boolean = false;
  private authors: Author[] = [];
  private contributors: Author[] = [];
  private dates: Date[] = [];
  private language: string = Metadata.DEFAULT_LANGUAGE;
  private otherProperties: QNameMap = new QNameMap();
  private rights: string[] = [];
  private titles: string[] = [];
  private identifiers: Identifier[] = [];
  private subjects: string[] = [];
  private format: string = MediaTypes.EPUB.getName() === null ? "" : MediaTypes.EPUB.getName();
  private types: string[] = [];
  private descriptions: string[] = [];
  private publishers: string[] = [];
  private metaAttributes: Map<string, string> = new Map<string, string>();

  constructor() {
    this.identifiers.push(Identifier.create());
    this.autoGeneratedId = true;
  }

  isAutoGeneratedId(): boolean {
    return this.autoGeneratedId;
  }

  getOtherProperties(): QNameMap {
    return this.otherProperties;
  }

  setOtherProperties(otherProperties: QNameMap): void {
    this.otherProperties = otherProperties;
  }

  addDate(date: Date): Date {
    this.dates.push(date);
    return date;
  }

  getDates(): Date[] {
    return this.dates;
  }

  setDates(dates: Date[]): void {
    this.dates = dates;
  }

  addAuthor(author: Author): Author {
    this.authors.push(author);
    return author;
  }

  getAuthors(): Author[] {
    return this.authors;
  }

  setAuthors(authors: Author[]): void {
    this.authors = authors;
  }

  addContributor(contributor: Author): Author {
    this.contributors.push(contributor);
    return contributor;
  }

  getContributors(): Author[] {
    return this.contributors;
  }

  setContributors(contributors: Author[]): void {
    this.contributors = contributors;
  }

  getLanguage(): string {
    return this.language;
  }

  setLanguage(language: string): void {
    this.language = language;
  }

  getSubjects(): string[] {
    return this.subjects;
  }

  setSubjects(subjects: string[]): void {
    this.subjects = subjects;
  }

  setRights(rights: string[]): void {
    this.rights = rights;
  }

  getRights(): string[] {
    return this.rights;
  }

  getFirstTitle(): string {
    if (this.titles === null || this.titles.length === 0) {
      return "";
    }
    for (const title of this.titles) {
      if (StringUtil.isNotBlank(title)) {
        return title;
      }
    }
    return "";
  }

  addTitle(title: string): string {
    this.titles.push(title);
    return title;
  }

  setTitles(titles: string[] | null): void {
    this.titles = titles === null ? [] : titles;
  }

  getTitles(): string[] {
    return this.titles;
  }

  addPublisher(publisher: string): string {
    this.publishers.push(publisher);
    return publisher;
  }

  setPublishers(publishers: string[]): void {
    this.publishers = publishers;
  }

  getPublishers(): string[] {
    return this.publishers;
  }

  addDescription(description: string): string {
    this.descriptions.push(description);
    return description;
  }

  setDescriptions(descriptions: string[]): void {
    this.descriptions = descriptions;
  }

  getDescriptions(): string[] {
    return this.descriptions;
  }

  addIdentifier(identifier: Identifier): Identifier {
    if (this.autoGeneratedId && this.identifiers.length > 0) {
      this.identifiers[0] = identifier;
    } else {
      this.identifiers.push(identifier);
    }
    this.autoGeneratedId = false;
    return identifier;
  }

  setIdentifiers(identifiers: Identifier[]): void {
    this.identifiers = identifiers;
    this.autoGeneratedId = false;
  }

  getIdentifiers(): Identifier[] {
    return this.identifiers;
  }

  setFormat(format: string): void {
    this.format = format;
  }

  getFormat(): string {
    return this.format;
  }

  addType(type: string): string {
    this.types.push(type);
    return type;
  }

  getTypes(): string[] {
    return this.types;
  }

  setTypes(types: string[]): void {
    this.types = types;
  }

  getMetaAttribute(name: string): string | null {
    const found: string | undefined = this.metaAttributes.get(name);
    return found === undefined ? null : found;
  }

  setMetaAttributes(metaAttributes: Map<string, string>): void {
    this.metaAttributes = metaAttributes;
  }
}
