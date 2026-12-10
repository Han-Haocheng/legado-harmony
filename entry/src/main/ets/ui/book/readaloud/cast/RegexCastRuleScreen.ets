/**
 * 正则角色规则（按正文正则命中角色/音色）。
 *
 * 上游对照：cast/RegexCastRuleScreen.kt 534 · RegexCastRuleContract.kt 132 ·
 *   RegexCastRuleViewModel.kt 403（规则 + 分组的完整编辑器）。
 * 数据：RegexCastRuleDao（表 regex_cast_rules + regex_cast_groups）。
 *
 * 本页只做有后端支撑的三件事：列规则、启用/停用、删除；分组只读展示。
 * 不做：新建/编辑规则（字段 20 个，含 scope/excludeScope 的语义与上游 RegexCastSplitter 的
 * 契约绑定，那部分未移植；草率做一个只会写出跑不通的规则），页面上明确标注。
 * 能力边界：规则即使启用，朗读侧的正则角色切分（help/readaloud/cast/RegexCastSplitter）未移植，
 * 所以本页状态只落库，不改变朗读行为。
 */
import { ReadTheme } from '../../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { AppModule } from '../../../../di/AppModule';
import { RegexCastRuleDao } from '../../../../data/dao/RegexCastRuleDao';
import { RegexCastRule } from '../../../../data/entities/RegexCastRule';
import { RegexCastGroup } from '../../../../data/entities/RegexCastGroup';
import { Logger } from '../../../../utils/AppLog';
import { HosColors, HosType, HosRadius } from '../../../theme/HosTokens';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct RegexCastRuleScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State rules: RegexCastRule[] = [];
  @State groups: RegexCastGroup[] = [];
  @State ready: boolean = false;
  @State loading: boolean = false;
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.reload();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }


  private async reload(): Promise<void> {
    const dao: RegexCastRuleDao | null = this.regexDao();
    this.ready = dao !== null;
    if (dao === null) {
      this.rules = [];
      this.groups = [];
      return;
    }
    this.loading = true;
    try {
      this.rules = await dao.all();
      this.groups = await dao.getGroups();
    } catch (e) {
      Logger.error('RegexCastRule reload: ' + (e as Error).message);
      AppToast.show('规则加载失败');
    }
    this.loading = false;
  }

  private groupNameOf(groupId: string): string {
    for (const group of this.groups) {
      if (group.id === groupId) {
        return group.name;
      }
    }
    return groupId.length === 0 ? '未分组' : groupId;
  }

  /** DAO 一律走 AppModule（UI 不 new 实现）。 */
  private regexDao(): RegexCastRuleDao | null {
    try {
      return AppModule.regexCastRules;
    } catch (e) {
      return null;
    }
  }

  private async setEnabled(rule: RegexCastRule, enabled: boolean): Promise<void> {
    const dao: RegexCastRuleDao | null = this.regexDao();
    if (dao === null) {
      return;
    }
    try {
      await dao.setEnabled(rule.id, enabled);
      await this.reload();
    } catch (e) {
      Logger.error('RegexCastRule setEnabled: ' + (e as Error).message);
      AppToast.show('保存失败');
    }
  }

  private async remove(rule: RegexCastRule): Promise<void> {
    const dao: RegexCastRuleDao | null = this.regexDao();
    if (dao === null) {
      return;
    }
    try {
      await dao.delete(rule);
      await this.reload();
      AppToast.show('已删除');
    } catch (e) {
      Logger.error('RegexCastRule remove: ' + (e as Error).message);
      AppToast.show('删除失败');
    }
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(this.colors().surface)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.onBack();
          })
        Text('正则角色规则')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Blank().width(56)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column({ space: KitTheme.spacing.md }) {
          this.banner()
          this.ruleCard()
          Blank().height(24)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }

  @Builder
  banner() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('正则角色：规则可管理，朗读侧切分未移植')
        .fontSize(HosType.body3)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
      Text('规则的启用状态会写入数据库；当前朗读还没有正则角色切分（上游 RegexCastSplitter 未移植），暂不影响朗读。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
      Text('新建/编辑规则需要 20 个字段与 scope 语义，本波次未做（避免写出跑不通的规则）。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(KitTheme.scheme(this.kitRevision).surfaceContainerLow)
    .borderRadius(KitTheme.radius.md)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ruleCard() {
    Column({ space: KitTheme.spacing.xs }) {
      Row() {
        Text('规则（' + this.rules.length.toString() + '）· 分组（'
          + this.groups.length.toString() + '）')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        if (this.loading) {
          Text('加载中…')
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
        }
      }
      .width('100%')
      if (this.rules.length === 0) {
        Text(this.ready ? '还没有正则角色规则。' : '数据层未接线：AppModule 未初始化')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.rules, (item: RegexCastRule) => {
          Column({ space: KitTheme.spacing.xs }) {
            Row() {
              Column({ space: KitTheme.spacing.xs }) {
                Text(item.name.length > 0 ? item.name : ('规则 #' + item.id.toString()))
                  .fontSize(HosType.body2)
                  .fontColor(item.enabled ? this.colors().text : this.colors().subText)
                Text(item.pattern)
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
                  .maxLines(2)
                Text('分组：' + this.groupNameOf(item.groupId)
                  + (item.poolKind.length > 0 ? ('   池类型：' + item.poolKind) : ''))
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('删除')
                .fontSize(HosType.caption)
                .fontColor(HosColors.warning)
                .onClick(() => {
                  this.remove(item);
                })
            }
            .width('100%')
            Row({ space: KitTheme.spacing.xs }) {
              Text('启用')
                .fontSize(HosType.caption)
                .fontColor(this.colors().text)
              Toggle({ type: ToggleType.Switch, isOn: item.enabled })
                .onChange((isOn: boolean) => {
                  this.setEnabled(item, isOn);
                })
              Blank()
            }
            .width('100%')
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
          .border({ width: { bottom: 0.5 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
          .alignItems(HorizontalAlign.Start)
        }, (item: RegexCastRule) => item.id.toString())
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }
}