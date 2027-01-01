// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain/Date.java（112 行全量）
// PackageDocumentBase.dateFormat（"yyyy-MM-dd"）来自 cases/epub-package-doc-base 已证常量，此处按同值引入。

/** Java IllegalArgumentException（checkDate 校验用）。 */
export class IllegalArgumentException extends Error {
  public constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

/** 上游 PackageDocumentBase.dateFormat 同值常量（golden 见 cases/epub-package-doc-base）。 */
export const DATE_FORMAT: string = "yyyy-MM-dd";

export class Event {
  public static readonly PUBLICATION = new Event("PUBLICATION", "publication");
  public static readonly MODIFICATION = new Event("MODIFICATION", "modification");
  public static readonly CREATION = new Event("CREATION", "creation");

  private static readonly ALL_VALUES: Event[] = [
    Event.PUBLICATION,
    Event.MODIFICATION,
    Event.CREATION,
  ];

  private readonly enumName: string;
  private readonly value: string;

  private constructor(enumName: string, value: string) {
    this.enumName = enumName;
    this.value = value;
  }

  public name(): string {
    return this.enumName;
  }

  public static values(): Event[] {
    return Event.ALL_VALUES.slice();
  }

  /** 上游 Event.fromValue：逐值 equals，未命中返回 null（v 可为 null）。 */
  public static fromValue(v: string | null): Event | null {
    for (const c of Event.ALL_VALUES) {
      if (c.value === v) {
        return c;
      }
    }
    return null;
  }

  public toString(): string {
    return this.value;
  }
}

export type EventOrNull = Event | null;

/** java.util.Date 的本切片触达面（年/月/日本地字段）；ArkTS 禁 globalThis，用结构类型承载。 */
export interface JsDate {
  getFullYear(): number;
  getMonth(): number;
  getDate(): number;
}

export class Date {
  private event: EventOrNull;
  private dateString: string | null;

  // Date() 默认构造器：new java.util.Date()（当前时钟）不可确定性，
  // 本切片 harness 不触达（转写面登记，见 README）。
  private constructor(dateString: string | null, event: EventOrNull) {
    this.dateString = dateString;
    this.event = event;
  }

  /** Date(String dateString)：event=null。 */
  public static of(dateString: string): Date {
    return new Date(dateString, null);
  }

  /** Date(String dateString, Event event)。 */
  public static ofEvent(dateString: string, event: EventOrNull): Date {
    return new Date(dateString, event);
  }

  /** Date(String dateString, String event)：走 checkDate + fromValue，dateString 以原值覆盖。 */
  public static ofStringEvent(dateString: string, event: string): Date {
    checkDate(dateString);
    const d = new Date(dateString, Event.fromValue(event));
    return d;
  }

  /** Date(java.util.Date date)：yyyy-MM-dd（本地时区）格式化 + event=null。 */
  public static ofJsDate(date: JsDate): Date {
    return new Date(formatDay(date), null);
  }

  /** Date(java.util.Date date, Event event)。 */
  public static ofJsDateEvent(date: JsDate, event: EventOrNull): Date {
    return new Date(formatDay(date), event);
  }

  /** Date(java.util.Date date, String event)。 */
  public static ofJsDateString(date: JsDate, event: string): Date {
    return new Date(formatDay(date), Event.fromValue(event));
  }

  public getValue(): string | null {
    return this.dateString;
  }

  public getEvent(): EventOrNull {
    return this.event;
  }

  public setEvent(event: EventOrNull): void {
    this.event = event;
  }

  public toString(): string {
    if (this.event === null) {
      return this.dateString as string;
    }
    return this.event.toString() + ":" + this.dateString;
  }
}

/** 上游 checkDate：null 抛 IllegalArgumentException（blank 合法，照抄）。 */
function checkDate(dateString: string | null): string {
  if (dateString === null) {
    throw new IllegalArgumentException("Cannot create a date from a blank string");
  }
  return dateString;
}

/** SimpleDateFormat("yyyy-MM-dd", Locale.US) 的本地时区等价（4 位补零年 / 2 位月日）。 */
export function formatDay(d: JsDate): string {
  const y: string = String(d.getFullYear()).padStart(4, "0");
  const m: string = String(d.getMonth() + 1).padStart(2, "0");
  const day: string = String(d.getDate()).padStart(2, "0");
  return y + "-" + m + "-" + day;
}
