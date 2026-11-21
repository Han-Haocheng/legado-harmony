// Kotlin 源: .refs/pag-exp/src/model/ReaderPageColorTransform.kt
//
// 约定同 ReaderPage.ts。Kotlin 的 Int/Int 比较与 Long xor 保持原样：
// revision 是 Kotlin Long，这里用 BigInt 做 64 位 xor 后再落回 number，
// 避免 JS 的 32 位 ^ 把高位截掉。

import type { ReaderPage, ReaderTipRow, ReaderElement } from "./ReaderPage.ts";

/** ReaderThemeColorChange 的构造参数。 */
export interface ReaderThemeColorChangeOptions {
  oldBodyArgb: number;
  newBodyArgb: number;
  oldTitleArgb: number;
  newTitleArgb: number;
  oldShadowArgb?: number;
  newShadowArgb?: number;
  oldPageUnderlineArgb?: number;
  newPageUnderlineArgb?: number;
}

/** ReaderThemeColorChange 的 copy 补丁（语义等同 Partial<ReaderThemeColorChange>，全部字段可选）。 */
export interface ReaderThemeColorChangePatch {
  oldBodyArgb?: number;
  newBodyArgb?: number;
  oldTitleArgb?: number;
  newTitleArgb?: number;
  oldShadowArgb?: number;
  newShadowArgb?: number;
  oldPageUnderlineArgb?: number;
  newPageUnderlineArgb?: number;
}

export class ReaderThemeColorChange {
  readonly oldBodyArgb: number;
  readonly newBodyArgb: number;
  readonly oldTitleArgb: number;
  readonly newTitleArgb: number;
  readonly oldShadowArgb: number;
  readonly newShadowArgb: number;
  readonly oldPageUnderlineArgb: number;
  readonly newPageUnderlineArgb: number;

  constructor(options: ReaderThemeColorChangeOptions) {
    this.oldBodyArgb = options.oldBodyArgb;
    this.newBodyArgb = options.newBodyArgb;
    this.oldTitleArgb = options.oldTitleArgb;
    this.newTitleArgb = options.newTitleArgb;
    this.oldShadowArgb = options.oldShadowArgb ?? options.oldBodyArgb;
    this.newShadowArgb = options.newShadowArgb ?? options.newBodyArgb;
    this.oldPageUnderlineArgb = options.oldPageUnderlineArgb ?? options.oldBodyArgb;
    this.newPageUnderlineArgb = options.newPageUnderlineArgb ?? options.newBodyArgb;
  }

  copy(patch: ReaderThemeColorChangePatch): ReaderThemeColorChange {
    return new ReaderThemeColorChange({
      oldBodyArgb: patch.oldBodyArgb ?? this.oldBodyArgb,
      newBodyArgb: patch.newBodyArgb ?? this.newBodyArgb,
      oldTitleArgb: patch.oldTitleArgb ?? this.oldTitleArgb,
      newTitleArgb: patch.newTitleArgb ?? this.newTitleArgb,
      oldShadowArgb: patch.oldShadowArgb ?? this.oldShadowArgb,
      newShadowArgb: patch.newShadowArgb ?? this.newShadowArgb,
      oldPageUnderlineArgb: patch.oldPageUnderlineArgb ?? this.oldPageUnderlineArgb,
      newPageUnderlineArgb: patch.newPageUnderlineArgb ?? this.newPageUnderlineArgb,
    });
  }
}

/** Kotlin: fun Int.mapped(from: Int, to: Int) = if (this == from) to else this */
function mapped(value: number, from: number, to: number): number {
  return value === from ? to : value;
}

/** Recolors an already-laid-out page so theme changes do not wait for asynchronous pagination. */
export function remapThemeColors(
  page: ReaderPage,
  change: ReaderThemeColorChange,
  revisionSalt: number,
): ReaderPage {
  if (
    change.oldBodyArgb === change.newBodyArgb &&
    change.oldTitleArgb === change.newTitleArgb &&
    change.oldShadowArgb === change.newShadowArgb &&
    change.oldPageUnderlineArgb === change.newPageUnderlineArgb
  ) return page;
  const elements: ReaderElement[] = [];
  for (const element of page.elements) {
    if (element.kind === "Text") {
      const oldColor = element.emphasized ? change.oldTitleArgb : change.oldBodyArgb;
      const newColor = element.emphasized ? change.newTitleArgb : change.newBodyArgb;
      const underline = element.style.underline;
      const shadow = element.style.shadow;
      const emphasisUnderline = element.emphasisUnderline;
      elements.push(element.copy({
        style: element.style.copy({
          colorArgb: mapped(element.style.colorArgb, oldColor, newColor),
          underline: underline !== null
            ? underline.copy({ colorArgb: mapped(underline.colorArgb, oldColor, newColor) })
            : null,
          shadow: shadow !== null
            ? shadow.copy({
              colorArgb: mapped(shadow.colorArgb, change.oldShadowArgb, change.newShadowArgb),
            })
            : null,
        }),
        emphasisUnderline: emphasisUnderline !== null
          ? emphasisUnderline.copy({
            colorArgb: mapped(emphasisUnderline.colorArgb, oldColor, newColor),
          })
          : null,
      }));
    } else if (element.kind === "Rule") {
      elements.push(element.copy({
        colorArgb: mapped(element.colorArgb, change.oldPageUnderlineArgb, change.newPageUnderlineArgb),
      }));
    } else if (element.kind === "ParagraphMarker") {
      elements.push(element.copy({
        colorArgb: mapped(element.colorArgb, change.oldBodyArgb, change.newBodyArgb),
      }));
    } else {
      elements.push(element);
    }
  }
  const emphasisUnderlineStyle = page.emphasisUnderlineStyle;
  const decoration = page.decoration;
  return page.copy({
    elements: elements,
    emphasisUnderlineStyle: emphasisUnderlineStyle !== null
      ? emphasisUnderlineStyle.copy({
        colorArgb: mapped(emphasisUnderlineStyle.colorArgb, change.oldBodyArgb, change.newBodyArgb),
      })
      : null,
    decoration: decoration.copy({
      header: decoration.header !== null ? tipRowRemapThemeColor(decoration.header, change) : null,
      footer: decoration.footer !== null ? tipRowRemapThemeColor(decoration.footer, change) : null,
    }),
    revision: longXor(page.revision, revisionSalt),
  });
}

/** Kotlin Long 的 xor：用 BigInt 做 64 位异或，结果仍在 number 安全整数范围内。 */
function longXor(left: number, right: number): number {
  return Number(BigInt(Math.trunc(left)) ^ BigInt(Math.trunc(right)));
}

function tipRowRemapThemeColor(row: ReaderTipRow, change: ReaderThemeColorChange): ReaderTipRow {
  const dividerColorArgb = row.dividerColorArgb;
  return row.copy({
    colorArgb: row.colorArgb === change.oldBodyArgb ? change.newBodyArgb : row.colorArgb,
    dividerColorArgb: dividerColorArgb !== null
      ? (dividerColorArgb === change.oldBodyArgb ? change.newBodyArgb : dividerColorArgb)
      : null,
  });
}
