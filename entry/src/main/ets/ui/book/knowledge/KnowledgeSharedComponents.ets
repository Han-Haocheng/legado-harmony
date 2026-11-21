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
        .fontSize(11)
        .fontColor('#7A4A2A')
      if (this.showClose) {
        Text(' ✕')
          .fontSize(10)
          .fontColor('#7A4A2A')
      }
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor('#F5E6DA')
    .borderRadius(12)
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
        .fontSize(11)
        .fontColor('#888888')
        .width('100%')
      if (this.multiline) {
        TextArea({ placeholder: this.placeholder, text: this.value })
          .width('100%')
          .height(120)
          .fontSize(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.onChange(value);
          })
      } else {
        TextInput({ placeholder: this.placeholder, text: this.value })
          .width('100%')
          .height(40)
          .fontSize(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(10)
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
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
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
          .height(36)
          .fontSize(13)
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
        .fontSize(24)
        .fontColor('#CCCCCC')
      Text(this.text)
        .fontSize(13)
        .fontColor('#888888')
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
        .fontSize(14)
        .height(36)
        .backgroundColor('#F0EDE8')
        .fontColor('#333333')
        .onClick(() => {
          this.onBack();
        })
      Text(this.title)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
      if (this.actionLabel.length > 0) {
        Button(this.actionLabel)
          .fontSize(13)
          .height(36)
          .backgroundColor('#C0633F')
          .fontColor('#FFFFFF')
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
