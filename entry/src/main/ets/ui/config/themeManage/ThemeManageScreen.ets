/**
 * 主题管理。上游：ui/config/themeManage/ThemeManageScreen.kt（331 行）
 *   + ThemeManageViewModel.kt（303 行） + ThemeManageRouteScreen.kt（101 行，Activity Result / effects 并入本文件）
 *   + help/config/ThemePackageManager.kt（zip 主题包存取）。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → SettingsPage
 *   SplicedColumnGroup（4 个包操作）          → SettingsGroup + ClickableSettingItem
 *   SearchBar（已保存主题搜索）                → 不渲染（列表不可用，见下）
 *   GlassCard + SavedThemeItem（颜色三联点）   → 不渲染（无已保存主题）
 *   AppAlertDialog（保存/应用/删除确认）       → 不渲染（无已保存主题）
 *   EditThemeSheet（编辑已保存主题）           → 不渲染（无已保存主题）
 *   ActivityResult CreateDocument/OpenDocument → picker.DocumentViewPicker.save/select
 *   toastOnUi                                  → promptAction.showToast
 *
 * 功能点清单（上游 ThemeManageScreen/ViewModel 的完整动作面）：
 *   [x] 1. 导出当前主题（本端实现为设置快照 .json，见「口径差异」）
 *   [x] 2. 导入本端导出的设置快照 .json
 *   [x] 3. 逐条不可用提示（点不动的入口给原因，不静默、不假装）
 *   [ ] 4. 保存当前主题为命名主题：不可用
 *   [ ] 5. 已保存主题列表：不可用
 *   [ ] 6. 已保存主题搜索：不可用
 *   [ ] 7. 应用已保存主题：不可用
 *   [ ] 8. 编辑已保存主题（改名 / 12 色槽编辑）：不可用
 *   [ ] 9. 删除已保存主题：不可用
 *   [ ] 10. 导出单个已保存主题（zip）：不可用
 *   [ ] 11. 导入上游 zip 主题包：不可用
 *   [ ] 12. 导入旧版 JSON 配置：不可用
 *   [ ] 13. 旧版主题迁移（LegacyThemes）：不可用
 *
 * 不可用原因（逐条，都可复算）：
 *   · 4–10：本端没有 SavedTheme 存储与 ThemePackageManager（grep -rn "SavedTheme|ThemePackageManager" entry/src/main/ets 0 命中），
 *     主题列表的落盘格式、zip 读写、旧版 themes.json 迁移器都不存在；不新造数据层，故列表/应用/编辑/删除/迁移整块不可用。
 *   · 11：上游 zip 包 = 配置 114 键 + 图片资源 + 图标二进制（ThemePackageManager）；本端只有
 *     ThemePackageSettingsRepository（exportCurrent/applyAndAwait 的整包对象），没有 zip 包格式，
 *     所以「导入 zip 主题包」不做假解析。
 *   · 12：旧版 JSON 是上游资源合并格式（LegacyThemeJson），解析器在 ThemePackageManager 内，同样未移植。
 *   · 13：hasLegacyThemes 依赖旧版 themes.json 扫描，本端不存在，入口按上游「不可用时不显示」规则不渲染。
 *
 * 口径差异（重要，写在页面里）：
 *   · 本端 1/2 是设置快照（ThemeExportData 的 114 个键 → JSON），不是上游 zip 主题包；
 *     不含图片/图标资源，导出的文件也只能被本页导回（不是上游主题包格式）。
 *   · 应用快照后，颜色槽位与色板字段照写 ThemeSettings，但 UI 颜色取系统色板（C 类偏差），界面外观不变；
 *     appTheme/fontScale 等字段仍按各自消费者生效。
 *
 * 数据：data/repository/ThemePackageSettingsRepository.ets（本端已有，114 字段 1:1 读写），本页只调
 *   exportCurrent / applyAndAwait，不新造数据层、不加键。
 */
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ThemePackageSettingsRepository } from '../../../data/repository/ThemePackageSettingsRepository';
import { ThemeExportData } from '../../../domain/model/settings/ThemeExportData';
import { ClickableSettingItem, SettingsGroup, SettingsHintText, SettingsPage } from '../components/SettingItems';
import { Logger } from '../../../utils/AppLog';

const MAX_IMPORT_BYTES: number = 4 * 1024 * 1024;

@Component
export struct ThemeManageScreen {
  onBack: () => void = () => {};
  @State private busy: boolean = false;
  private repository: ThemePackageSettingsRepository = new ThemePackageSettingsRepository();

  private hostContext(): common.UIAbilityContext | null {
    const host = this.getUIContext().getHostContext();
    return host === undefined ? null : host as common.UIAbilityContext;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private unavailable(what: string, reason: string): void {
    this.toast('不可用：' + what + '。' + reason);
  }

  // ------------------------------------------------------------ 导出 / 导入

  private async exportCurrent(): Promise<void> {
    const context = this.hostContext();
    if (context === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    try {
      const data: ThemeExportData = await this.repository.exportCurrent();
      const text: string = JSON.stringify(data);
      const fileName: string = 'theme_' + Date.now().toString() + '.json';
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [fileName];
      options.fileSuffixChoices = ['.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).save(options);
      if (uris.length === 0) {
        return;
      }
      const file = await fileIo.open(uris[0],
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, text);
      } finally {
        fileIo.closeSync(file);
      }
      this.toast('已导出主题快照（' + fileName + '，' + text.length.toString() + ' 字符）');
    } catch (error) {
      Logger.error('ThemeManageScreen.exportCurrent failed: ' + (error as Error).message);
      this.toast('导出失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  private async importSnapshot(): Promise<void> {
    const context = this.hostContext();
    if (context === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['主题快照 (.json)|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return;
      }
      const text: string = await this.readText(uris[0]);
      const data: ThemeExportData = JSON.parse(text) as ThemeExportData;
      if (data === null || data === undefined) {
        throw new Error('不是有效的主题快照');
      }
      await this.repository.applyAndAwait(data);
      this.toast('已应用主题快照（界面颜色仍取系统色板，外观不会变化）');
    } catch (error) {
      Logger.error('ThemeManageScreen.importSnapshot failed: ' + (error as Error).message);
      this.toast('导入失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  private async readText(uri: string): Promise<string> {
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = await fileIo.stat(file.fd);
      const size: number = stat.size;
      if (size <= 0 || size > MAX_IMPORT_BYTES) {
        throw new Error('文件大小异常：' + size.toString());
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: size });
      const bytes: Uint8Array = new Uint8Array(buffer.slice(0, read));
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    } finally {
      await fileIo.close(file);
    }
  }

  // ------------------------------------------------------------ 视图

  build() {
    Column() {
      SettingsPage({ title: '主题管理', onBack: () => { this.onBack(); } }) {
        SettingsHintText({
          text: '本端只实现了「设置快照」的导出/导入：把 ThemeExportData 的 114 个键存成 .json 再写回。'
            + '上游的 zip 主题包（配置 + 图片 + 图标）与已保存主题列表依赖 ThemePackageManager / SavedTheme，'
            + '本端没有对应数据层，故整块不可用——不是入口藏起来，是点开会写明原因。'
        })

        SettingsGroup({ title: '主题包' }) {
          ClickableSettingItem({
            title: '保存当前主题',
            description: '不可用：没有 SavedTheme 存储（ThemePackageManager 未移植）',
            onClickAction: () => {
              this.unavailable('保存当前主题',
                '没有 SavedTheme 存储与 ThemePackageManager，保存后的主题列表无处落盘');
            }
          })
          ClickableSettingItem({
            title: '导出当前主题（设置快照 .json）',
            description: '导出 ThemeExportData 的 114 个键；不含图片/图标资源',
            onClickAction: () => {
              if (!this.busy) {
                this.exportCurrent();
              }
            }
          })
          ClickableSettingItem({
            title: '导入主题快照（.json）',
            description: '仅接受本页导出的设置快照；不是上游 zip 主题包',
            onClickAction: () => {
              if (!this.busy) {
                this.importSnapshot();
              }
            }
          })
          ClickableSettingItem({
            title: '导入主题包（zip）',
            description: '不可用：ThemePackageManager 与 zip 包格式未移植',
            onClickAction: () => {
              this.unavailable('导入 zip 主题包',
                '本端没有 ThemePackageManager（zip 读写 + 图片资源），不拿 JSON 冒充上游包格式');
            }
          })
          ClickableSettingItem({
            title: '导入旧版配置',
            description: '不可用：旧版 JSON 解析器（LegacyThemeJson）未移植',
            onClickAction: () => {
              this.unavailable('导入旧版配置', '旧版 JSON 与迁移器都在 ThemePackageManager 内，本端未移植');
            }
          })
        }

        SettingsGroup({ title: '已保存主题' }) {
          ClickableSettingItem({
            title: '保存/选择/编辑/删除已保存主题',
            description: '不可用：无主题列表存储，故不摆列表、不摆搜索、不摆编辑弹层',
            onClickAction: () => {
              this.unavailable('已保存主题管理',
                'SavedTheme 列表（保存/应用/编辑/删除/搜索/导出单个）依赖 ThemePackageManager，本端未移植');
            }
          })
        }

        SettingsHintText({
          text: '旧版主题迁移入口按上游规则「没有旧版主题就不显示」处理：本端不扫描旧版 themes.json，'
            + '因此不显示该行，也不产生迁移结果。'
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
