import { ReadTheme } from '../../../common/Constants';

/**
 * 「上游有这页、本端数据能力还没到位」的明示页（body）。
 *
 * 只出 body：标题与返回由宿主单一 Navigation 的 NavDestination 承担（标题见
 * MainNavGraph.routeTitleOf，返回走系统/栈）。
 *
 * 与 UnimplementedRouteScreen 的区别：那个只说「这个页面还没有移植」；这个写清楚
 * 上游页面是谁、上游这页靠什么能力吃饭、端上到底缺哪一环（具体到表 / DAO / 服务 / 网关），
 * 以及为什么不能在本任务里现场补。不许拿空列表或 mock 数据糊过去。
 *
 * 组件映射：LazyColumn 卡片列表 → List + ListItem（每段一个 ListItem）。
 */
@Component
export struct FeatureUnavailableScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop upstreamOwner: string = '';
  /** 本端缺什么（一两句，具体到文件/类） */
  @Prop missing: string = '';
  /** 上游这页的功能点，每行一条，用 \n 分隔 */
  @Prop upstreamFeatures: string = '';
  /** 端上已经有、为什么仍然不够用的部分，每行一条，用 \n 分隔 */
  @Prop existingParts: string = '';
  /** 要落地还差的工作，每行一条，用 \n 分隔 */
  @Prop nextSteps: string = '';

  private textColor(): string {
    return this.theme === ReadTheme.DARK ? '#E4E4E4' : (this.theme === ReadTheme.EYE ? '#2B3A2B' : '#1B1B1B');
  }

  private subColor(): string {
    return this.theme === ReadTheme.DARK ? '#8C8C8C' : (this.theme === ReadTheme.EYE ? '#5F6E5F' : '#8A8A8A');
  }

  private bg(): string {
    return this.theme === ReadTheme.DARK ? '#121212' : (this.theme === ReadTheme.EYE ? '#CCE8CF' : '#F5F5F3');
  }

  private surface(): string {
    return this.theme === ReadTheme.DARK ? '#1D1D1D' : '#FFFFFF';
  }

  @Builder
  sectionRow(title: string, body: string, color: string) {
    ListItem() {
      Column() {
        Text(title)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .width('100%')
        Text(body)
          .fontSize(12)
          .fontColor(color)
          .width('100%')
          .margin({ top: 6 })
          .lineHeight(18)
      }
      .width('100%')
      .padding(14)
      .margin({ left: 12, right: 12, top: 10 })
      .backgroundColor(this.surface())
      .borderRadius(12)
      .alignItems(HorizontalAlign.Start)
    }
  }

  build() {
    List() {
      ListItem() {
        Column() {
          Text('这页在端上还不能用')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .width('100%')
          Text(this.missing)
            .fontSize(12)
            .fontColor('#C0633F')
            .width('100%')
            .margin({ top: 6 })
            .lineHeight(18)
          if (this.upstreamOwner.length > 0) {
            Text('上游：' + this.upstreamOwner)
              .fontSize(11)
              .fontColor(this.subColor())
              .width('100%')
              .margin({ top: 6 })
          }
        }
        .width('100%')
        .padding(14)
        .margin({ left: 12, right: 12, top: 12 })
        .backgroundColor(this.surface())
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)
      }
      if (this.upstreamFeatures.length > 0) {
        this.sectionRow('上游这页做什么', this.upstreamFeatures, this.subColor())
      }
      if (this.existingParts.length > 0) {
        this.sectionRow('端上已经有了什么', this.existingParts, this.subColor())
      }
      if (this.nextSteps.length > 0) {
        this.sectionRow('要落地还差什么', this.nextSteps, this.subColor())
      }
      ListItem() {
        Text('本页不摆空列表、不填示例数据：数据能力没到位就如实说，不做静默空壳。')
          .fontSize(11)
          .fontColor('#A9A28F')
          .width('100%')
          .padding({ left: 20, right: 20, top: 10, bottom: 24 })
      }
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor(this.bg())
  }
}
