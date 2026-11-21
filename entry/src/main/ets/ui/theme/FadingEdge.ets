/**
 * 横向渐隐边缘（滚动容器两侧的淡出）。
 * Kotlin 源: ui/theme/FadingEdge.kt（120 行）
 *
 * 上游：`graphicsLayer(compositingStrategy = Offscreen)` + `drawWithCache` 里用
 * `Brush.horizontalGradient` 画 4 个色标的黑蒙版，再 `drawRect(brush, blendMode = BlendMode.DstIn)`。
 * 色标（照抄）：
 *   0f        → Black(alpha = 1 - leftAlpha)
 *   leftStop  → Black(alpha = 1)          // leftStop = gradientWidth / 宽度
 *   rightStop → Black(alpha = 1)          // rightStop = 1 - gradientWidth / 宽度
 *   1f        → Black(alpha = 1 - rightAlpha)
 * 语义：alpha = 1 表示该侧启用淡出（上游从 canScrollBackward/Forward 推：能往回滚 → 左侧淡出）。
 *
 * ArkUI 对应路径（已查 SDK，不是凭印象）：
 *   `.ohos-sdk/linux/26.0.0/ets/component/common.d.ts:21125`
 *   `blendMode(value: BlendMode, type?: BlendApplyType): T;`
 *   d.ts 原文：「Defines how the component's content (including the content of it child components) is blended with
 *   the existing content on the canvas (possibly offscreen canvas) below.」
 *   `BlendApplyType.OFFSCREEN`：「An offscreen canvas of the size of the current component is created. The content of
 *   the current component (including child components) is then drawn onto the offscreen canvas, and blended with the
 *   existing content on the canvas below using the specified blend mode.」——正是 Compose
 *   `CompositingStrategy.Offscreen` 的等价物。
 * 所以本端用**真蒙版**：内容之后叠一条渐变，挂 `.blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)`，
 * 由 DST_IN（保留背板 alpha 与蒙版 alpha 的交集）把内容按渐变淡出。
 *
 * 已排除的其它路径（同一次查证结果）：
 *   - `mask(value: ProgressMask)` / `maskShape(CircleShape|EllipseShape|PathShape|RectShape)`
 *     （common.d.ts:21276 / 21306 / 21320）：只接受**形状**或进度蒙版，没有渐变蒙版入口；
 *   - `renderGroup(true)`（common.d.ts:19670）：只做离屏合成优化，本身不带混合模式；
 *   - `linearGradientBlur` / `backgroundBlur`：是模糊，不是 alpha 蒙版。
 *
 * 未验证项（必须在真机上确认）：DST_IN + OFFSCREEN 在 Stack 兄弟节点上的实际合成结果。
 * 若真机上表现为「整块内容消失」或「蒙版自带黑色」，说明该场景下 DST_IN 的背板不是兄弟内容，
 * 届时退回「用底色渐变覆盖」的近似实现（PORTING.md 记录了两版差别）。
 *
 * 其它差异：上游从 LazyListState/PagerState 自动推 alpha 并用 tween(300) 动画；
 * ArkUI 的 Scroller 无 canScrollBackward/Forward，alpha 由页面算（提供 `alphaOf`），
 * 动画交给调用方 animateTo（组件保持无状态）。
 */
@Component
export struct FadingEdge {
  /** 0 = 该侧完全淡出，1 = 该侧启用淡出（与上游 leftAlpha 同义：1 表示能往回滚、需要淡出） */
  @Prop leftAlpha: number = 0;
  /** 同上，右侧 */
  @Prop rightAlpha: number = 0;
  /** 每侧渐变宽度（上游 gradientWidth 默认 24dp） */
  @Prop gradientWidth: number = 24;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  /**
   * 上游从 canScrollBackward/Forward 推 alpha 的等价物。
   * offset：当前滚动偏移；contentLength：内容总长；viewportLength：视口长。
   * 返回 [leftAlpha, rightAlpha]：能往回滚 → 左侧 1，能继续滚 → 右侧 1。
   */
  static alphaOf(offset: number, contentLength: number, viewportLength: number): number[] {
    const left: number = offset > 0.5 ? 1 : 0;
    const end: number = contentLength - viewportLength;
    const right: number = end > 0.5 && offset < end - 0.5 ? 1 : 0;
    return [left, right];
  }

  /** Black(alpha) 的 ARGB 字符串（上游 Color.Black.copy(alpha = x)） */
  private static black(alpha: number): string {
    const a: number = Math.round(Math.min(Math.max(alpha, 0), 1) * 255);
    const hex: string = a.toString(16).toUpperCase();
    return '#' + (hex.length < 2 ? '0' + hex : hex) + '000000';
  }

  build() {
    Stack() {
      Column() {
        this.content()
      }
      .width('100%')
      .height('100%')

      // 左侧：0f → alpha(1-leftAlpha)，到渐变宽度处 → alpha 1（DST_IN 下即「左边淡、往右实」）
      if (this.leftAlpha > 0.001) {
        Row()
          .width(this.gradientWidth)
          .height('100%')
          .position({ x: 0, y: 0 })
          .linearGradient({
            direction: GradientDirection.Right,
            colors: [[FadingEdge.black(1 - this.leftAlpha), 0.0], ['#FF000000', 1.0]]
          })
          .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
      }
      // 右侧：渐变宽度处 alpha 1，1f → alpha(1-rightAlpha)
      if (this.rightAlpha > 0.001) {
        Row()
          .width(this.gradientWidth)
          .height('100%')
          .position({ x: '100%', y: 0 })
          .translate({ x: -this.gradientWidth })
          .linearGradient({
            direction: GradientDirection.Right,
            colors: [['#FF000000', 0.0], [FadingEdge.black(1 - this.rightAlpha), 1.0]]
          })
          .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
      }
    }
    .width('100%')
    .height('100%')
  }
}
