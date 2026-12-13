import { HosColors, HosSpacing, HosType } from '../../theme/HosTokens';

/**
 * 选择模式「标签处理」Sheet（W2-v2 书架，2026-12-13 用户令 #183 选择模式规格勾选 1）。
 *
 * 形态：宿主单层 bindSheet 的一个 sheetMode 分支（不另起浮层）——全部自定义标签
 * （groupId > 0）的复选列表（Checkbox 为 ArkUI 标准件，行整行可点）：
 *   初始勾选 = 选中书籍标签并集（books.group 位或，宿主经 ViewModel.tagMaskOfSelected 计算）；
 *   勾选 = 给全部选中书籍批量加该标签；取消 = 批量移除（宿主转发 ViewModel 位运算写库）。
 * 位掩码口径与 TagGroupRuleApplier / BookshelfQuery 一致（一本书可属多标签）。
 * 「全部」（0）与负 id 内置虚拟组不是标签，不在列表内。
 */
@Component
export struct SelectionTagSheet {
  /** 候选标签组 id（groupId > 0，与 tagNames 同序） */
  @Prop tagIds: number[] = [];
  /** 候选标签名（与 tagIds 同序） */
  @Prop tagNames: string[] = [];
  /** 初始勾选掩码 = 选中书籍标签并集（books.group 位或） */
  @Prop initialCheckedMask: number = 0;
  /** 选中书籍数（标题展示） */
  @Prop selectedCount: number = 0;
  /** 勾选/取消：groupId + 新勾选态；宿主转发 ViewModel 批量写 books.group */
  onToggle: (groupId: number, checked: boolean) => void = () => {};

  /** 勾选态（aboutToAppear 按 initialCheckedMask 初始化；之后由本组件维护，宿主写库刷新不重置） */
  @State checked: boolean[] = [];

  aboutToAppear(): void {
    const next: boolean[] = [];
    for (let i: number = 0; i < this.tagIds.length; i++) {
      next.push((this.initialCheckedMask & this.tagIds[i]) !== 0);
    }
    this.checked = next;
  }

  private toggle(index: number, value: boolean): void {
    if (index < 0 || index >= this.tagIds.length) {
      return;
    }
    this.checked[index] = value;
    this.onToggle(this.tagIds[index], value);
  }

  build() {
    Column({ space: HosSpacing.sm }) {
      Text('标签处理（已选 ' + this.selectedCount.toString() + ' 本）')
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Medium)
      if (this.tagIds.length === 0) {
        Text('还没有自定义标签。先在标签条「+」里新建标签，再来给书籍归类。')
          .fontSize(HosType.body2)
          .fontColor(HosColors.textSecondary)
      } else {
        List({ space: HosSpacing.xs }) {
          ForEach(this.tagIds, (groupId: number, index: number) => {
            ListItem() {
              Row() {
                Text(this.tagNames[index])
                  .fontSize(HosType.body2)
                  .fontColor(HosColors.textPrimary)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Checkbox({ name: 'tag_' + groupId.toString() })
                  .select(this.checked[index])
                  .onChange((value: boolean) => {
                    this.toggle(index, value);
                  })
              }
              .width('100%')
              .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
              .onClick(() => {
                this.toggle(index, !this.checked[index]);
              })
            }
          }, (groupId: number) => 'tag_opt_' + groupId.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: HosColors.separator })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }
}

/** 预览：标签处理 Sheet（@Preview 要求，#183 选择模式规格；参数定式随 reuse-index ui-preview） */
@Preview({ title: 'SelectionTagSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct SelectionTagSheetPreview {
  build() {
    Column() {
      SelectionTagSheet({
        tagIds: [4, 8, 16],
        tagNames: ['追更', '完本', '科幻'],
        initialCheckedMask: 12,
        selectedCount: 3,
        onToggle: (groupId: number, checked: boolean): void => {
        }
      })
    }
    .backgroundColor(HosColors.dialogBackground)
  }
}
