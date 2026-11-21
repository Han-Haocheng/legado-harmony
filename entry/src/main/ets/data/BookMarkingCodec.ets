import { BookMarking, MarkingAnchorJson } from './entities/BookMarking';

/**
 * 1.0 划线备份里的平铺字段（bookMarking.json 的旧格式）。
 * time 是旧主键；bookUrl / chapterName 是本端 1.0 额外补的两列。
 */
export interface LegacyMarkingJson {
  time?: number;
  bookName?: string;
  bookAuthor?: string;
  bookUrl?: string;
  chapterIndex?: number;
  chapterPos?: number;
  chapterName?: string;
  bookText?: string;
  content?: string;
  note?: string;
}

/**
 * 上游 HEAD 的划线备份形状（book_marks 的 12 列）。
 * 读的时候字段全可空——老包、手改包都可能缺字段。
 */
export interface UpstreamMarkingJson {
  id?: string;
  bookUrl?: string;
  bookName?: string;
  bookAuthor?: string;
  chapterIndex?: number | null;
  anchorJson?: string;
  styleJson?: string | null;
  note?: string;
  chapterName?: string;
  enabled?: boolean;
  createdAt?: number;
  updatedAt?: number;
}

/**
 * 划线笔记的**唯一**格式映射器：JSON ↔ BookMarking。
 *
 * 谁用：
 *  - data/BookMarkingMigration.ets（1.0 表 → book_marks 的一次性迁移）；
 *  - help/storage/Backup.ets（写出：上游 HEAD 形状）；
 *  - help/storage/Restore.ets（读入：旧平铺格式 + 上游格式都认）。
 *
 * 为什么集中在这里：映射写两份，迟早一份被改坏；备份是用户数据的唯一副本，
 * 一份错误的映射就是不可逆的数据损失。
 *
 * 格式判定：有 anchorJson（哪怕空串）按上游格式；否则按 1.0 平铺格式。
 * 上游写出的包一定带 anchorJson（它是 NOT NULL 列），所以判定是确定的。
 */
export class BookMarkingCodec {
  /** 旧格式默认样式：上游 MarkingEffect.SOLID 生成的就是 underlineMode = 1，旧数据没有颜色 */
  static readonly DEFAULT_STYLE_JSON: string = '{"underlineMode":1,"underlineWidth":1,"underlineOffset":2}';

  /** 是否上游 HEAD 格式（看 anchorJson 键是否存在，而不是看值非空） */
  static isUpstream(raw: LegacyMarkingJson | UpstreamMarkingJson): boolean {
    const upstream: UpstreamMarkingJson = raw as UpstreamMarkingJson;
    return upstream.anchorJson !== undefined;
  }

  /**
   * JSON → BookMarking。两套格式都认；缺少必要信息（既没有 id 也没有 time）时返回 null，
   * 调用方丢弃该条（与 Restore 原有「time 缺失的行丢弃」口径一致）。
   */
  static fromJson(raw: LegacyMarkingJson | UpstreamMarkingJson): BookMarking | null {
    if (raw === undefined || raw === null) {
      return null;
    }
    return BookMarkingCodec.isUpstream(raw)
      ? BookMarkingCodec.fromUpstream(raw as UpstreamMarkingJson)
      : BookMarkingCodec.fromLegacy(raw as LegacyMarkingJson);
  }

  /** 1.0 平铺格式 → 上游实体（bookText → anchorJson.selectedText，chapterPos → chapterPosition） */
  static fromLegacy(raw: LegacyMarkingJson): BookMarking | null {
    const time: number = raw.time === undefined ? 0 : raw.time;
    if (time <= 0) {
      // time 是旧主键，缺了没法定位；补 Date.now() 会把整批压成同一个 id
      return null;
    }
    const chapterIndex: number = raw.chapterIndex === undefined ? 0 : raw.chapterIndex;
    const chapterPos: number = raw.chapterPos === undefined ? 0 : raw.chapterPos;
    const bookText: string = raw.bookText === undefined ? '' : raw.bookText;
    const marking: BookMarking = new BookMarking();
    marking.id = 'legacy-' + time.toString();
    marking.createdAt = time;
    marking.updatedAt = time;
    marking.bookName = raw.bookName === undefined ? '' : raw.bookName;
    marking.bookAuthor = raw.bookAuthor === undefined ? '' : raw.bookAuthor;
    marking.bookUrl = raw.bookUrl === undefined ? '' : raw.bookUrl;
    marking.chapterIndex = chapterIndex;
    marking.chapterName = raw.chapterName === undefined ? '' : raw.chapterName;
    marking.anchorJson = BookMarkingCodec.buildAnchor(chapterIndex, chapterPos, bookText);
    // 旧格式有两列笔记：content 是正文、note 是备注。上游只有一列 note，按 content 优先、note 兜底
    const content: string = raw.content === undefined ? '' : raw.content;
    const note: string = raw.note === undefined ? '' : raw.note;
    marking.note = content.length > 0 ? content : note;
    marking.styleJson = BookMarkingCodec.DEFAULT_STYLE_JSON;
    marking.enabled = true;
    return marking;
  }

  /** 上游 HEAD 格式 → 实体（缺 id/createdAt 的用 legacy-time 或当前时间兜底，保证可落库） */
  static fromUpstream(raw: UpstreamMarkingJson): BookMarking | null {
    const marking: BookMarking = new BookMarking();
    const createdAt: number = raw.createdAt === undefined ? 0 : raw.createdAt;
    const id: string = raw.id === undefined ? '' : raw.id;
    if (id.length === 0 && createdAt <= 0) {
      return null;
    }
    marking.id = id.length > 0 ? id : 'legacy-' + createdAt.toString();
    marking.bookUrl = raw.bookUrl === undefined ? '' : raw.bookUrl;
    marking.bookName = raw.bookName === undefined ? '' : raw.bookName;
    marking.bookAuthor = raw.bookAuthor === undefined ? '' : raw.bookAuthor;
    marking.chapterIndex = raw.chapterIndex === undefined ? null : raw.chapterIndex;
    marking.anchorJson = raw.anchorJson === undefined ? '' : raw.anchorJson;
    marking.styleJson = raw.styleJson === undefined ? null : raw.styleJson;
    marking.note = raw.note === undefined ? '' : raw.note;
    marking.chapterName = raw.chapterName === undefined ? '' : raw.chapterName;
    marking.enabled = raw.enabled === undefined ? true : raw.enabled;
    marking.createdAt = createdAt > 0 ? createdAt : Date.now();
    marking.updatedAt = raw.updatedAt === undefined ? marking.createdAt : raw.updatedAt;
    marking.chapterIndex = raw.chapterIndex === undefined ? null : raw.chapterIndex;
    return marking;
  }

  /** anchorJson → selectedText（渲染列表的「摘录」列）；空串 / 坏 JSON 返回空串 */
  static anchorText(marking: BookMarking): string {
    const anchor: MarkingAnchorJson | null = BookMarkingCodec.readAnchor(marking);
    return anchor === null ? '' : anchor.selectedText;
  }

  /** anchorJson → chapterPosition；缺字段返回 0 */
  static anchorPosition(marking: BookMarking): number {
    const anchor: MarkingAnchorJson | null = BookMarkingCodec.readAnchor(marking);
    if (anchor === null || anchor.chapterPosition === undefined) {
      return 0;
    }
    return anchor.chapterPosition;
  }

  /** 造一个 anchorJson（新建划线时用）。GSON 省略 null 键，这里同样只写有值的字段 */
  static buildAnchor(chapterIndex: number, chapterPosition: number, selectedText: string): string {
    const anchor: MarkingAnchorJson = {
      chapterIndex: chapterIndex,
      chapterPosition: chapterPosition,
      selectedText: selectedText
    };
    return JSON.stringify(anchor);
  }

  private static readAnchor(marking: BookMarking): MarkingAnchorJson | null {
    if (marking.anchorJson.length === 0) {
      return null;
    }
    try {
      return JSON.parse(marking.anchorJson) as MarkingAnchorJson;
    } catch (err) {
      return null;
    }
  }

  /** BookMarking → 备份 JSON（上游 HEAD 的 12 个字段，一个不多一个不少） */
  static toJson(marking: BookMarking): UpstreamMarkingJson {
    const json: UpstreamMarkingJson = {
      id: marking.id,
      bookUrl: marking.bookUrl,
      bookName: marking.bookName,
      bookAuthor: marking.bookAuthor,
      chapterIndex: marking.chapterIndex,
      anchorJson: marking.anchorJson,
      styleJson: marking.styleJson,
      note: marking.note,
      chapterName: marking.chapterName,
      enabled: marking.enabled,
      createdAt: marking.createdAt,
      updatedAt: marking.updatedAt
    };
    return json;
  }
}
