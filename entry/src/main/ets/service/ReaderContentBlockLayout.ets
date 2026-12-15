// 服务层正文块入口：ReaderContentBlock[] → 分页器要的「已测量 block」。
//
// 权责（#366 W1 后不变）：图片块的尺寸解析与降级留在本层——图片块需要原始像素尺寸和独立 block 类型；
// 文本块的测量一律走唯一入口 feature/reader/core/layout/ParagraphMeasurer（不复制测量逻辑、不留第二份）。
//
// 图片块的尺寸来自 ImageKit 的 getImageInfo（见 ReaderImageLoader）：分页必须按**原始像素**算，
// 不能用显示尺寸反推。尺寸未知（解码失败）时不产出 0 尺寸图片块，而是降级成「[图片]」文本，
// 否则分页器会把 1x1 的图缩成不可见的一行。

import { UIContext } from '@kit.ArkUI';
import {
  IMAGE_PLACEHOLDER,
  ReaderContentBlock,
  ReaderImageSize
} from '../reader/model/ReaderContentBlock';
import {
  ReaderImageScaleMode,
  ReaderMeasuredBlock,
  ReaderMeasuredBlockImage,
  ReaderTextAlignmentValue
} from '../feature/reader/core/layout/ReaderPaginator';
import { ParagraphMeasurer } from '../feature/reader/core/layout/ParagraphMeasurer';
import { ReaderParagraphStyle } from '../feature/reader/core/style/ReaderParagraphStyleFactory';

export class ReaderContentBlockLayout {
  /**
   * @param style 正文样式（唯一产地 ReaderParagraphStyleFactory）
   * @param constraintWidthPx 内容区约束宽（px）
   * @param imageSizes 图片包内路径 → 原始像素尺寸；缺失的图片按占位文本处理
   */
  static buildBlocks(
    ui: UIContext,
    blocks: ReaderContentBlock[],
    style: ReaderParagraphStyle,
    alignment: ReaderTextAlignmentValue,
    imageSizes: Map<string, ReaderImageSize>,
    constraintWidthPx: number
  ): ReaderMeasuredBlock[] {
    const measured: ReaderMeasuredBlock[] = [];
    // 语义坐标：与纯文本路径一致地按「字符数 + 段间换行」累加；图片占 1 个语义位置
    let position: number = 0;
    for (const block of blocks) {
      if (block.kind === 'Image') {
        const size: ReaderImageSize | undefined = imageSizes.get(block.imagePath);
        if (size === undefined || size.widthPx <= 0 || size.heightPx <= 0) {
          ReaderContentBlockLayout.pushText(
            measured, ui, IMAGE_PLACEHOLDER, style, alignment, constraintWidthPx);
          position += IMAGE_PLACEHOLDER.length + 1;
          continue;
        }
        measured.push(new ReaderMeasuredBlockImage({
          source: block.imagePath,
          intrinsicWidthPx: size.widthPx,
          intrinsicHeightPx: size.heightPx,
          chapterPosition: position,
          // 单张图按「不放大、完整放进内容区」处理：封面/整页扫描图不裁切，小图保持原始大小
          scaleMode: ReaderImageScaleMode.CONTAIN_NO_UPSCALE
        }));
        position += 1;
        continue;
      }
      for (const item of ParagraphMeasurer.buildTextBlocks(
        ui, block.text, style, alignment, constraintWidthPx).blocks) {
        measured.push(item);
      }
      position += block.text.length + 1;
    }
    return measured;
  }

  private static pushText(
    measured: ReaderMeasuredBlock[],
    ui: UIContext,
    text: string,
    style: ReaderParagraphStyle,
    alignment: ReaderTextAlignmentValue,
    constraintWidthPx: number
  ): void {
    for (const item of ParagraphMeasurer.buildTextBlocks(ui, text, style, alignment, constraintWidthPx).blocks) {
      measured.push(item);
    }
  }
}
