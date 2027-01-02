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
import type { ReaderCompiledStyleRanges } from '../feature/reader/core/style/ReaderCharacterStyle';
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
    constraintWidthPx: number,
    compiledStyleRanges: ReaderCompiledStyleRanges | null = null,
    basePosition: number = 0,
    isTitle: boolean = false
  ): ReaderMeasuredBlock[] {
    const measured: ReaderMeasuredBlock[] = [];
    // 语义坐标：每个块自带 chapterPosition（#792：ReaderView.buildRenderSegments 按
    // ReaderChapterSource 的语义坐标落位；未传时缺省 0 = 旧行为）；basePosition 是整段偏移。
    for (const block of blocks) {
      const blockBase: number = basePosition + block.chapterPosition;
      if (block.kind === 'Image') {
        const size: ReaderImageSize | undefined = imageSizes.get(block.imagePath);
        if (size === undefined || size.widthPx <= 0 || size.heightPx <= 0) {
          ReaderContentBlockLayout.pushText(
            measured, ui, IMAGE_PLACEHOLDER, style, alignment, constraintWidthPx,
            compiledStyleRanges, blockBase, isTitle);
          continue;
        }
        measured.push(new ReaderMeasuredBlockImage({
          source: block.imagePath,
          intrinsicWidthPx: size.widthPx,
          intrinsicHeightPx: size.heightPx,
          chapterPosition: blockBase,
          // 单张图按「不放大、完整放进内容区」处理：封面/整页扫描图不裁切，小图保持原始大小
          scaleMode: ReaderImageScaleMode.CONTAIN_NO_UPSCALE
        }));
        continue;
      }
      for (const item of ParagraphMeasurer.buildTextBlocks(
        ui, block.text, style, alignment, constraintWidthPx,
        compiledStyleRanges, blockBase, isTitle).blocks) {
        measured.push(item);
      }
    }
    return measured;
  }

  private static pushText(
    measured: ReaderMeasuredBlock[],
    ui: UIContext,
    text: string,
    style: ReaderParagraphStyle,
    alignment: ReaderTextAlignmentValue,
    constraintWidthPx: number,
    compiledStyleRanges: ReaderCompiledStyleRanges | null = null,
    basePosition: number = 0,
    isTitle: boolean = false
  ): void {
    for (const item of ParagraphMeasurer.buildTextBlocks(
      ui, text, style, alignment, constraintWidthPx, compiledStyleRanges, basePosition, isTitle).blocks) {
      measured.push(item);
    }
  }
}
