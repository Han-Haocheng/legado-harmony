import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
/**
 * 知识模块的共享组件，转写上游 ui/book/knowledge/KnowledgeSharedComponents.kt（240 行）。
 *
 * 上游三个可复用件：
 *   KnowledgeEditFieldCard —— 一行"标签 + 当前值"，点开弹窗编辑（单行/多行）
 *   KnowledgeFlowTagEditor —— 标签流式排列，点 chip 删除、点 + 新增
 *   TagChip                —— 单个标签胶囊
 *
 * ArkUI 适配：上游点开的是 AppAlertDialog + AppTextField；这里用 UIContext.showAlertDialog
 * 承载单行输入（多行用 TextArea 的弹窗不便，改为页面内直接编辑，见各详情页）。
 */

@Component
export struct TagChip {
  text: ResourceStr = '';
  showClose: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row() {
      Text(this.text)
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
      if (this.showClose) {
        Text(' ✕')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
      }
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(HosColors.componentNormal)
    .borderRadius(HosRadius.card)
    .onClick(() => {
      this.onTap();
    })
  }
}

/**
 * 上游 KnowledgeEditFieldCard：标签 + 当前值，点开弹窗编辑。
 * ArkUI 侧直接做成内联输入框（弹窗里再嵌输入框需要自定义 dialog，收益低）：
 * label 在上、输入框在下，multiline 用 TextArea（内容 / 简介这类长文本）。
 */
@Component
export struct KnowledgeEditField {
  label: ResourceStr = '';
  value: string = '';
  placeholder: ResourceStr = '';
  multiline: boolean = false;
  onChange: (value: string) => void = () => {};

  build() {
    Column() {
      Text(this.label)
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .width('100%')
      if (this.multiline) {
        TextArea({ placeholder: this.placeholder, text: this.value })
          .width('100%')
          .height(120)
          .fontSize(HosType.body2)
          .backgroundColor(HosColors.surface)
          .borderRadius(HosRadius.grid)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.onChange(value);
          })
      } else {
        TextInput({ placeholder: this.placeholder, text: this.value })
          .width('100%')
          .constraintSize({ minHeight: 40 })
          .fontSize(HosType.body2)
          .backgroundColor(HosColors.surface)
          .borderRadius(HosRadius.grid)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.onChange(value);
          })
      }
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(HorizontalAlign.Start)
  }
}

/** 上游 KnowledgeFlowTagEditor：标签编辑（新增 / 删除） */
@Component
export struct KnowledgeTagEditor {
  title: string = '';
  tags: string[] = [];
  onAddTag: (tag: string) => void = () => {};
  onRemoveTag: (index: number) => void = () => {};

  @State tagInput: string = '';

  build() {
    Column() {
      Text(this.title)
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.tags, (tag: string, index: number) => {
          Row() {
            TagChip({
              text: tag,
              showClose: true,
              onTap: () => {
                this.onRemoveTag(index);
              }
            })
          }
          .margin({ right: 6, bottom: 6 })
        }, (tag: string, index: number) => tag + '_' + index.toString())
      }
      .width('100%')
      .margin({ top: 8 })

      Row() {
        TextInput({ placeholder: '新增' + this.title, text: this.tagInput })
          .height(36)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.tagInput = value;
          })
        Button($r('app.string.add'))
          .constraintSize({ minHeight: 36 })
          .fontSize(HosType.body2)
          .margin({ left: 8 })
          .onClick(() => {
            const value: string = this.tagInput.trim();
            if (value.length > 0) {
              this.onAddTag(value);
              this.tagInput = '';
            }
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

/** 通用空态（上游各列表的 empty hint） */
@Component
export struct KnowledgeEmpty {
  text: ResourceStr = '';

  build() {
    Column() {
      Text('—')
        .fontSize(HosType.title2)
        .fontColor(HosColors.separator)
      Text(this.text)
        .fontSize(HosType.body2)
        .fontColor(HosColors.textSecondary)
        .margin({ top: 8 })
    }
    .width('100%')
    .padding({ top: 56, bottom: 56 })
    .justifyContent(FlexAlign.Center)
  }
}

/** 通用二级页头：返回 + 标题 + 右侧动作 */
@Component
export struct KnowledgeHeader {
  title: ResourceStr = '';
  actionLabel: string = '';
  onBack: () => void = () => {};
  onAction: () => void = () => {};

  build() {
    Row() {
      Button($r('app.string.back'))
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(HosColors.textPrimary)
        .onClick(() => {
          this.onBack();
        })
      Text(this.title)
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
      if (this.actionLabel.length > 0) {
        Button(this.actionLabel)
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(HosColors.emphasize)
          .fontColor(HosColors.onEmphasize)
          .onClick(() => {
            this.onAction();
          })
      } else {
        Blank().width(56)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'TagChip', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewTagChip {
  build() {
    Column() {
      TagChip({ text: '科幻', showClose: true, onTap: (): void => {
      } })
    }
    .backgroundColor(HosColors.background)
  }
}

@Preview({ title: 'KnowledgeEditField', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewKnowledgeEditField {
  build() {
    Column() {
      KnowledgeEditField({
        label: '别名',
        value: 'Lord of Mysteries',
        placeholder: '输入别名',
        multiline: false,
        onChange: (value: string): void => {
        }
      })
    }
    .backgroundColor(HosColors.background)
  }
}

@Preview({ title: 'KnowledgeTagEditor', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewKnowledgeTagEditor {
  build() {
    Column() {
      KnowledgeTagEditor({
        title: '标签',
        tags: ['克苏鲁', '蒸汽朋克', '序列'],
        onAddTag: (tag: string): void => {
        },
        onRemoveTag: (index: number): void => {
        }
      })
    }
    .backgroundColor(HosColors.background)
  }
}

@Preview({ title: 'KnowledgeEmpty', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewKnowledgeEmpty {
  build() {
    Column() {
      KnowledgeEmpty({ text: '还没有收录的人物' })
    }
    .backgroundColor(HosColors.background)
  }
}

@Preview({ title: 'KnowledgeHeader', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewKnowledgeHeader {
  build() {
    Column() {
      KnowledgeHeader({
        title: '人物',
        actionLabel: '新增',
        onBack: (): void => {
        },
        onAction: (): void => {
        }
      })
    }
    .backgroundColor(HosColors.background)
  }
}
