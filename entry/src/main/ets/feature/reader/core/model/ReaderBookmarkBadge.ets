// Kotlin 源: .refs/pag-exp/src/model/ReaderBookmarkBadge.kt（已去掉 Compose 注解）
//
// 约定同 ReaderPage.ts。

/** ReaderBookmarkBadge 的构造参数。 */
export interface ReaderBookmarkBadgeOptions {
  leftPx: number;
  topPx: number;
  widthPx: number;
  heightPx: number;
  imageSource?: string;
  imageVersion?: string;
}

/** ReaderBookmarkBadge 的 copy 补丁（语义等同 Partial<ReaderBookmarkBadge>，全部字段可选）。 */
export interface ReaderBookmarkBadgePatch {
  leftPx?: number;
  topPx?: number;
  widthPx?: number;
  heightPx?: number;
  imageSource?: string;
  imageVersion?: string;
}

export class ReaderBookmarkBadge {
  readonly leftPx: number;
  readonly topPx: number;
  readonly widthPx: number;
  readonly heightPx: number;
  readonly imageSource: string;
  readonly imageVersion: string;

  constructor(options: ReaderBookmarkBadgeOptions) {
    this.leftPx = options.leftPx;
    this.topPx = options.topPx;
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.imageSource = options.imageSource ?? "";
    this.imageVersion = options.imageVersion ?? "";
  }

  copy(patch: ReaderBookmarkBadgePatch): ReaderBookmarkBadge {
    return new ReaderBookmarkBadge({
      leftPx: patch.leftPx ?? this.leftPx,
      topPx: patch.topPx ?? this.topPx,
      widthPx: patch.widthPx ?? this.widthPx,
      heightPx: patch.heightPx ?? this.heightPx,
      imageSource: patch.imageSource ?? this.imageSource,
      imageVersion: patch.imageVersion ?? this.imageVersion,
    });
  }

  static create(
    hasBookmark: boolean,
    isScroll: boolean,
    pageWidthPx: number,
    contentTopPx: number,
    contentRightPaddingPx: number,
    density: number,
    sizeDp: number,
    imageSource: string = "",
    imageVersion: string = "",
  ): ReaderBookmarkBadge | null {
    // A zero-size badge explicitly hides the decoration while preserving the bookmark.
    if (!hasBookmark || isScroll || sizeDp <= 0) return null;
    // F32: (sizeDp * density).toInt() —— Kotlin Float 乘法后向零截断。
    const width = Math.max(Math.trunc(sizeDp * density), 1);
    return new ReaderBookmarkBadge({
      leftPx: pageWidthPx - contentRightPaddingPx - 6 * density - width,
      // Keep the page header clear: the badge starts at the body viewport's top edge.
      topPx: contentTopPx,
      widthPx: width,
      heightPx: width * 2,
      imageSource: imageSource,
      imageVersion: imageVersion,
    });
  }
}
