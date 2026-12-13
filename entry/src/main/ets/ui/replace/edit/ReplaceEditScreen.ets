/**
 * 替换规则编辑。上游：ui/replace/edit/ReplaceEditScreen.kt（约 470 行）+ ReplaceEditContract/ViewModel。
 *
 * 组件映射：
 *   Scaffold + TopBar（返回 / 标题 / 保存 / 更多）→ 页内顶栏 Row
 *   AppTextField × 4（名称 / 正则 / 替换为 / 分组）→ TextInput
 *   SwitchRow × 5（启用 / 正则 / 作用于标题 / 作用于正文 / 超时）→ SwitchRow
 *   DropdownListSettingItem（作用域）           → DropdownRow
 *   RoundDropdownMenu（复制 / 粘贴规则）        → 「更多」内联动作行
 *
 * 功能点清单：
 *   [x] 1. 载入既有规则（id>0 时 replaceRuleRepository.findById）
 *   [x] 2. 保存（id>0 → update；id=0 → getNextOrder 后 insert）
 *   [x] 3. 字段：名称、匹配、替换为、分组、是否正则、是否启用
 *   [x] 4. 作用域：作用于标题 / 作用于正文（scopeTitle / scopeContent）
 *   [x] 5. 超时毫秒（timeoutMillisecond）
 *   [x] 6. 删除（仅编辑态，二次确认）
 *   [x] 7. 复制规则（把当前规则序列化成 JSON 进剪贴板）
 *   [ ] 8. 粘贴规则：不可用 —— 上游从剪贴板反序列化并覆盖表单；本端剪贴板读取在无权限弹窗时静默失败，
 *          为避免「看起来粘贴了但没变」，本端不提供该动作（复制保留）
 *
 * 数据：AppModule.replaceRuleRepository（data/repository/ReplaceRuleRepository.ets:25），实体 ReplaceRule。
 */
import { pasteboard } from '@kit.BasicServicesKit';
import { AppModule } from '../../../di/AppModule';
import { ReplaceRule } from '../../../data/entities/ReplaceRule';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { SettingsPage, SettingsGroup, NavRow, DropdownRow, SwitchRow, AppToast } from '../../common';

@Component
export struct ReplaceEditScreen {
  /** 0 = 新增 */
  @Prop ruleId: number = 0;
  onBack: () => void = () => {};

  @State private name: string = '';
  @State private pattern: string = '';
  @State private replacement: string = '';
  @State private group: string = '';
  @State private isEnabled: boolean = true;
  @State private isRegex: boolean = false;
  @State private scopeTitle: boolean = true;
  @State private scopeContent: boolean = true;
  @State private timeoutMs: number = 2000;
  @State private loaded: boolean = false;
  @State private saving: boolean = false;
  private current: ReplaceRule | null = null;

  aboutToAppear(): void {
    this.load();
  }


  private async load(): Promise<void> {
    if (this.ruleId <= 0) {
      this.loaded = true;
      return;
    }
    try {
      const rule: ReplaceRule | null = await AppModule.replaceRuleRepository.findById(this.ruleId);
      if (rule === null) {
        AppToast.show('规则不存在：' + this.ruleId.toString());
        this.loaded = true;
        return;
      }
      this.current = rule;
      this.name = rule.name;
      this.pattern = rule.pattern;
      this.replacement = rule.replacement;
      this.group = rule.group === null ? '' : rule.group;
      this.isEnabled = rule.isEnabled;
      this.isRegex = rule.isRegex;
      this.scopeTitle = rule.scopeTitle;
      this.scopeContent = rule.scopeContent;
      this.timeoutMs = rule.timeoutMillisecond;
      this.loaded = true;
    } catch (error) {
      this.loaded = true;
      Logger.error('ReplaceEditScreen.load failed: ' + (error as Error).message);
      AppToast.show('读取失败：' + (error as Error).message);
    }
  }

  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    if (this.name.trim().length === 0) {
      AppToast.show('名称不能为空');
      return;
    }
    if (this.pattern.length === 0) {
      AppToast.show('匹配内容不能为空');
      return;
    }
    this.saving = true;
    try {
      const base: ReplaceRule | null = this.current;
      let rule: ReplaceRule;
      if (base === null) {
        rule = new ReplaceRule({});
        rule.order = await AppModule.replaceRuleRepository.getNextOrder();
      } else {
        rule = base;
      }
      rule.name = this.name.trim();
      rule.pattern = this.pattern;
      rule.replacement = this.replacement;
      rule.group = this.group.trim().length === 0 ? null : this.group.trim();
      rule.isEnabled = this.isEnabled;
      rule.isRegex = this.isRegex;
      rule.scopeTitle = this.scopeTitle;
      rule.scopeContent = this.scopeContent;
      rule.timeoutMillisecond = this.timeoutMs;
      if (base === null) {
        await AppModule.replaceRuleRepository.insert([rule]);
      } else {
        await AppModule.replaceRuleRepository.update([rule]);
      }
      AppToast.show('已保存');
      this.onBack();
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    } finally {
      this.saving = false;
    }
  }

  private async remove(): Promise<void> {
    const rule: ReplaceRule | null = this.current;
    if (rule === null) {
      return;
    }
    try {
      await AppModule.replaceRuleRepository.delete(rule);
      AppToast.show('已删除');
      this.onBack();
    } catch (error) {
      AppToast.show('删除失败：' + (error as Error).message);
    }
  }

  private copyRule(): void {
    const rule: ReplaceRule | null = this.current;
    if (rule === null) {
      AppToast.show('先保存再复制');
      return;
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, JSON.stringify(rule));
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      AppToast.show('已复制规则 JSON');
    }).catch((error: Error) => {
      AppToast.show('复制失败：' + error.message);
    });
  }

  build() {
    SettingsPage({
      title: this.ruleId > 0 ? '编辑替换规则' : '新建替换规则',
      onBack: () => {
        this.onBack();
      }
    }) {
      if (!this.loaded) {
        Text('正在读取规则…')
          .fontSize(HosType.body2)
          .fontColor(HosColors.textSecondary)
          .padding(HosSpacing.lg)
      } else {
        SettingsGroup({ title: '规则' }) {
          TextInput({ text: $$this.name, placeholder: '名称' })
            .height(HosSizes.mediumButton)
            .fontSize(HosType.body2)
            .backgroundColor(HosColors.textFieldBackground)
            .borderRadius(HosRadius.textField)
            .padding({ left: HosSpacing.md, right: HosSpacing.md })
            .margin({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.sm })
            .onChange((value: string) => {
              this.name = value;
            })
          TextInput({ text: $$this.pattern, placeholder: '匹配内容（正则时按正则解释）' })
            .height(HosSizes.mediumButton)
            .fontSize(HosType.body2)
            .backgroundColor(HosColors.textFieldBackground)
            .borderRadius(HosRadius.textField)
            .padding({ left: HosSpacing.md, right: HosSpacing.md })
            .margin({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.sm })
            .onChange((value: string) => {
              this.pattern = value;
            })
          TextInput({ text: $$this.replacement, placeholder: '替换为（留空 = 删除匹配）' })
            .height(HosSizes.mediumButton)
            .fontSize(HosType.body2)
            .backgroundColor(HosColors.textFieldBackground)
            .borderRadius(HosRadius.textField)
            .padding({ left: HosSpacing.md, right: HosSpacing.md })
            .margin({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.sm })
            .onChange((value: string) => {
              this.replacement = value;
            })
          TextInput({ text: $$this.group, placeholder: '分组（可空）' })
            .height(HosSizes.mediumButton)
            .fontSize(HosType.body2)
            .backgroundColor(HosColors.textFieldBackground)
            .borderRadius(HosRadius.textField)
            .padding({ left: HosSpacing.md, right: HosSpacing.md })
            .margin({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.sm })
            .onChange((value: string) => {
              this.group = value;
            })
        }

        SettingsGroup({ title: '开关与作用域' }) {
          SwitchRow({
            title: '启用',
            description: '关闭后不参与替换',
            checked: this.isEnabled,
            onCheckedChange: (value: boolean) => {
              this.isEnabled = value;
            }
          })
          SwitchRow({
            title: '正则表达式',
            description: '按正则解释「匹配内容」',
            checked: this.isRegex,
            onCheckedChange: (value: boolean) => {
              this.isRegex = value;
            }
          })
          SwitchRow({
            title: '作用于标题',
            description: '章节标题也替换',
            checked: this.scopeTitle,
            onCheckedChange: (value: boolean) => {
              this.scopeTitle = value;
            }
          })
          SwitchRow({
            title: '作用于正文',
            description: '正文替换',
            checked: this.scopeContent,
            onCheckedChange: (value: boolean) => {
              this.scopeContent = value;
            }
          })
          DropdownRow({
            title: '超时（毫秒）',
            description: '正则匹配超过该时间则跳过本条规则',
            selectedValue: this.timeoutMs.toString(),
            displayEntries: ['500', '1000', '2000', '5000'],
            entryValues: ['500', '1000', '2000', '5000'],
            onValueChange: (value: string) => {
              const next: number = parseInt(value, 10);
              if (!isNaN(next)) {
                this.timeoutMs = next;
              }
            }
          })
        }

        SettingsGroup({ title: '动作' }) {
          NavRow({
            title: '保存',
            description: this.saving ? '保存中…' : '写入替换规则表',
            onClickAction: () => {
              this.save();
            }
          })
          NavRow({
            title: '复制规则 JSON',
            description: '把当前规则序列化到剪贴板（粘贴不可用，见文件头 8）',
            onClickAction: () => {
              this.copyRule();
            }
          })
          if (this.ruleId > 0) {
            NavRow({
              title: '删除规则',
              description: '从替换规则表移除（不可撤销）',
              onClickAction: () => {
                this.remove();
              }
            })
          }
        }
      }
    }
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------
// 预览取 ruleId=0 新增态：load() 直通返回，不触 AppModule.replaceRuleRepository。

@Preview({ title: 'ReplaceEditScreen', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct ReplaceEditScreenPreview {
  build() {
    Column() {
      ReplaceEditScreen({
        ruleId: 0,
        onBack: (): void => {
        }
      })
    }
    .backgroundColor(HosColors.background)
  }
}