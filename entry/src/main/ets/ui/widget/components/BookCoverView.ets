import { fileUri } from '@kit.CoreFileKit';
/* 旧令牌 import 已随迁移清空：../../theme/HosTokens */
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 无封面时的色块候选，与书架/详情页既有配色一致 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];

/**
 * 书籍封面。上游：ui/widget/components/image/cover/CoilBookCover.kt（23 个页面引用）
 * + BookshelfCover.kt + CoverBlurBackdrop.kt（模糊背景未移植）。
 *
 * 上游用 Coil 统一处理「自定义封面 > 书源封面 > 本地缓存封面 > 占位色块」，并带共享元素键、
 * 模糊背景、加载失败回退。鸿蒙侧没有 Coil，也没有封面缓存目录约定，所以这里做最稳的那层：
 *   - coverSource 是 http(s) 地址 → 直接 Image(url)
 *   - 是本地路径 → fileUri 转换后 Image
 *   - 空或加载失败 → 色块 + 书名首字
 *
 * 用法：BookCoverView({ name: book.name, coverSource: book.coverPath, coverWidth: 104, coverHeight: 146 })
 */
@Component
export struct BookCoverView {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop name: string = '';
  /** 上游 CoilBookCover 的 path：可能是网络地址，也可能是本地文件路径 */
  @Prop coverSource: string = '';
  @Prop coverWidth: number = 104;
  @Prop coverHeight: number = 146;
  @Prop cornerRadius: number = 6;
  @Prop showShadow: boolean = true;
  /**
   * true = 铺满父容器（宽高都用 100%），由父容器用 aspectRatio 决定形状。
   * 书架网格需要 5:7 封面随列宽缩放，固定像素宽会把封面压成小块；其余页面仍走固定宽高。
   */
  @Prop fillContainer: boolean = false;
  @State loadFailed: boolean = false;

  private imageSource(): string {
    if (this.loadFailed || this.coverSource.length === 0) {
      return '';
    }
    if (this.coverSource.startsWith('http://') || this.coverSource.startsWith('https://')) {
      return this.coverSource;
    }
    try {
      return fileUri.getUriFromPath(this.coverSource);
    } catch (err) {
      return '';
    }
  }

  private initial(): string {
    if (this.name.length === 0) {
      return '书';
    }
    return this.name.substring(0, 1);
  }

  private coverColor(): string {
    let hash: number = 0;
    for (let i: number = 0; i < this.name.length; i++) {
      hash = hash * 31 + this.name.charCodeAt(i);
    }
    return COVER_COLORS[Math.abs(hash) % COVER_COLORS.length];
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.imageSource().length > 0) {
        Image(this.imageSource())
          .width(this.fillContainer ? '100%' : this.coverWidth)
          .height(this.fillContainer ? '100%' : this.coverHeight)
          .borderRadius(this.cornerRadius)
          .objectFit(ImageFit.Cover)
          .alt('')
          .onError(() => {
            this.loadFailed = true;
          })
      } else {
        Text(this.initial())
          .fontSize(this.fillContainer ? 32 : this.coverWidth * 0.35)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .width(this.fillContainer ? '100%' : this.coverWidth)
          .height(this.fillContainer ? '100%' : this.coverHeight)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.coverColor())
          .borderRadius(this.cornerRadius)
      }
    }
    .width(this.fillContainer ? '100%' : this.coverWidth)
    .height(this.fillContainer ? '100%' : this.coverHeight)
    .borderRadius(this.cornerRadius)
    .shadow(this.showShadow ? { radius: 12, color: $r('sys.color.ohos_id_shadow_default_md'), offsetY: 4 } : { radius: 0 })
    .accessibilityText(this.name.length > 0 ? this.name + ' 封面' : '封面')
  }
}
