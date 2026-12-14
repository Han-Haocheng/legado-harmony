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
  ReaderTextAlignment,
  ReaderTextAlignmentValue
} from '../feature/reader/core/layout/ReaderPaginator';
import { TextLayoutService } from './TextLayoutService';

/**
 * 正文块 → 分页器要的「已测量 block」。
 *
 * 为什么单独成文件而不是改 TextLayoutService：TextLayoutService 只认识纯文本（按 '\n' 切段、
 * 逐字测量），图片块需要原始像素尺寸和独立 block 类型；这里复用它的逐字测量入口，不复制测量逻辑，
 * 也不改动它的既有算法（纯文本路径仍走 buildBlocks）。
 *
 * 图片块的尺寸来自 ImageKit 的 getImageInfo（见 ReaderImageLoader）：分页必须按**原始像素**算，
 * 不能用显示尺寸反推。尺寸未知（解码失败）时不产出 0 尺寸图片块，而是降级成「[图片]」文本，
 * 否则分页器会把 1x1 的图缩成不可见的一行。
 */
export class ReaderContentBlockLayout {
  /**
   * @param imageSizes 图片包内路径 → 原始像素尺寸；缺失的图片按占位文本处理
   */
  static buildBlocks(
    ui: UIContext,
    blocks: ReaderContentBlock[],
    fontSizePx: number,
    lineHeightPx: number,
    colorArgb: number,
    imageSizes: Map<string, ReaderImageSize>,
    fontWeight: number,
    // #277：正文对齐随测量链下传（缺省 START 保持既有语义）
    alignment: ReaderTextAlignmentValue = ReaderTextAlignment.START
  ): ReaderMeasuredBlock[] {
    const measured: ReaderMeasuredBlock[] = [];
    // 语义坐标：与纯文本路径一致地按「字符数 + 段间换行」累加；图片占 1 个语义位置
    let position: number = 0;
    for (const block of blocks) {
      if (block.kind === 'Image') {
        const size: ReaderImageSize | undefined = imageSizes.get(block.imagePath);
        if (size === undefined || size.widthPx <= 0 || size.heightPx <= 0) {
          ReaderContentBlockLayout.pushText(
            measured, ui, IMAGE_PLACEHOLDER, fontSizePx, lineHeightPx, colorArgb, fontWeight, alignment);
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
      const textBlocks: ReaderMeasuredBlock[] = TextLayoutService.buildBlocks(
        ui, block.text, fontSizePx, lineHeightPx, colorArgb, fontWeight, alignment);
      for (const item of textBlocks) {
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
    fontSizePx: number,
    lineHeightPx: number,
    colorArgb: number,
    fontWeight: number,
    alignment: ReaderTextAlignmentValue
  ): void {
    const textBlocks: ReaderMeasuredBlock[] = TextLayoutService.buildBlocks(
      ui, text, fontSizePx, lineHeightPx, colorArgb, fontWeight, alignment);
    for (const item of textBlocks) {
      measured.push(item);
    }
  }
}
