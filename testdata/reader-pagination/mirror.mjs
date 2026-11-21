/**
 * ts/ 镜像的生成规则（生成器与漂移检查共用同一份定义，避免两套规则漂移）。
 * 规则只有两条：.ets -> .ts 改名；相对 import 说明符补 .ts 扩展名（Node ESM 要求）。
 */
import { join } from 'node:path';

export const CORE = process.env.READER_CORE ??
  join(import.meta.dirname, '../../entry/src/main/ets/feature/reader/core');

/** 分页器 + 它的传递依赖（与生产目录同名同构，路径相对 feature/reader/core） */
export const MANIFEST = [
  'layout/ReaderPaginator.ets', 'layout/ChineseLineBreaker.ets', 'layout/ParagraphDecoration.ets',
  'layout/ReaderLayoutMath.ets', 'layout/ReaderTextShaper.ets', 'layout/ReaderColumnMode.ets',
  'model/ReaderPage.ets', 'model/ReaderTipValue.ets', 'model/ReaderTipRowLayout.ets', 'model/ReaderTipColor.ets',
  'model/ReaderEmphasisUnderlineRun.ets', 'model/ReaderUnderlineRun.ets', 'model/ReaderPageColorTransform.ets',
  'model/ReaderNineSliceLayout.ets', 'model/ReaderPageContentClip.ets', 'model/ReaderTextBackgroundRun.ets',
  'model/ReaderImageDrawLayout.ets', 'model/ReaderImageCachePolicy.ets', 'model/ReaderBookmarkBadge.ets',
  'model/ReaderBackgroundAlpha.ets',
  'style/ReaderCharacterStyle.ets', 'style/ReaderBackgroundBounds.ets',
];

export function rewriteImports(src) {
  return src.replace(/(from\s+['"])(\.\.?\/[^'"]+)(['"])/g, (m, a, spec, c) => {
    if (/\.[cm]?ts$/.test(spec)) return m;
    return a + spec + '.ts' + c;
  });
}

export function mirrorPathFor(rel) {
  return rel.replace(/\.ets$/, '.ts');
}
