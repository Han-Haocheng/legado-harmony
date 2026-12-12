import { HosColors, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';

/**
 * 标签设置 Sheet（W2-v2，issue #183 规格书架节：长按标签 → 单层 bindSheet）。
 *
 * 内容：重命名（TextInput + 保存）/ 上移 / 下移（order 互换）/ 删除 / 管理标签规则入口 / 关闭。
 * 「应用标签分组规则」与规则编辑面在 BookshelfScreen 的 SHEET_RULES（onManageRules 跳转），不在这里复制。
 *
 * 数据口径：标签 = 现有分组（DB 字段 groupName/order 不动）；动作由 BookshelfScreen 转成
 * ViewModel 的 renameGroup / swapGroupOrder / deleteGroup 调用（上游 GroupManageSheet 的
 * 「重命名/拖拽排序/删除」对应物，控制逻辑一致）。
 */
@Component
export struct TagSettingsSheet {
  /** 当前标签名（打开 Sheet 时由宿主给定） */
  @Prop tagName: string = '';
  /** 已登记的标签分组规则条数（展示用；编辑入口跳宿主规则 Sheet） */
  @Prop ruleCount: number = 0;
  onRename: (name: string) => void = () => {};
  onDelete: () => void = () => {};
  /** delta = -1 上移 / +1 下移 */
  onMove: (delta: number) => void = () => {};
  onManageRules: () => void = () => {};
  onClose: () => void = () => {};
  /** 重命名草稿（aboutToAppear 用当前名初始化） */
  @State draft: string = '';

  aboutToAppear(): void {
    this.draft = this.tagName;
  }

  private canRename(): boolean {
    const name: string = this.draft.trim();
    return name.length > 0 && name !== this.tagName;
  }

  build() {
    Column({ space: HosSpacing.md }) {
      Text('编辑标签「' + this.tagName + '」')
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Medium)

      TextInput({ placeholder: '新标签名', text: this.draft })
        .constraintSize({ minHeight: 44 })
        .onChange((value: string) => {
          this.draft = value;
        })

      Button('保存重命名')
        .width('100%')
        .height(44)
        .backgroundColor(this.canRename() ? HosColors.emphasize : HosColors.componentNormal)
        .fontColor(this.canRename() ? HosColors.onEmphasize : HosColors.textSecondary)
        .enabled(this.canRename())
        .accessibilityText('保存重命名')
        .onClick(() => {
          this.onRename(this.draft.trim());
        })

      Row({ space: HosSpacing.md }) {
        Button('上移')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .accessibilityText('标签上移')
          .onClick(() => {
            this.onMove(-1);
          })
        Button('下移')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .accessibilityText('标签下移')
          .onClick(() => {
            this.onMove(1);
          })
      }
      .width('100%')

      Button('删除标签')
        .width('100%')
        .height(44)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(HosColors.warning)
        .accessibilityText('删除标签 ' + this.tagName)
        .onClick(() => {
          this.onDelete();
        })

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Row() {
          Text('管理标签规则')
            .fontSize(HosType.body2)
          Blank()
          Text(this.ruleCount.toString() + ' 条规则')
            .fontSize(HosType.caption)
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      }
      .width('100%')
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .borderRadius(HosRadius.lg)
      .accessibilityText('管理标签分组规则')
      .onClick(() => {
        this.onManageRules();
      })

      Button('关闭')
        .width('100%')
        .height(44)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(HosColors.textPrimary)
        .accessibilityText('关闭标签设置')
        .onClick(() => {
          this.onClose();
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }
}

/** 预览：标签设置 Sheet（@Preview 要求，规格 §任务 6） */
@Preview
@Component
struct TagSettingsSheetPreview {
  build() {
    Column() {
      TagSettingsSheet({
        tagName: '追更',
        ruleCount: 3,
        onRename: (name: string): void => {
        },
        onDelete: (): void => {
        },
        onMove: (delta: number): void => {
        },
        onManageRules: (): void => {
        },
        onClose: (): void => {
        }
      })
    }
    .backgroundColor(HosColors.dialogBackground)
  }
}
