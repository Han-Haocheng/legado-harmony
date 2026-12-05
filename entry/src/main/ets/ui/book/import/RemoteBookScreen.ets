/**
 * 导入远程书籍（WebDAV）。上游：ui/book/import/remote/RemoteBookScreen.kt（749 行）+ RemoteBookViewModel.kt。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 服务器 / 更多）        → 页内顶栏 Row
 *   AppModalBottomSheet(Servers / ServerConfig)  → bindSheet（服务器列表 + 配置表单）
 *   LazyColumn 远程书列表                          → 不可用（见清单 6）
 *   BottomBar（加入书架）                          → 不可用（见清单 7）
 *
 * 功能点清单：
 *   [x] 1. 服务器列表（servers 表真实读取，RemoteBookRepository.flowServers）
 *   [x] 2. 新增 / 编辑服务器（名称 + config）
 *   [x] 3. 删除服务器（RemoteBookRepository.deleteServer）
 *   [x] 4. 记住当前服务器（ImportBookSettings.remoteServerId 落库）
 *   [x] 5. 返回宿主
 *   [ ] 6. 远程书列表（WebDAV 列目录 / 进入子目录）：不可用 —— model/remote/RemoteBookManager.kt 与
 *          RemoteBookWebDav.kt 未移植（grep RemoteBookManager → 0），端上只有服务器的表读写
 *   [ ] 7. 下载 / 导入远程压缩包（DownloadArchive / ImportArchiveConfirmed）：不可用 —— 依赖 6
 *   [ ] 8. 远程书搜索 / 排序 / 多选：不可用 —— 依赖 6，本页不摆无效控件
 *   [ ] 9. 文件夹选择导入（BookFolderPicked）：不可用 —— 依赖 6
 *   [ ] 10. 打开远程书（OpenBook / NavigateToBook）：不可用 —— 依赖 6
 *
 * 数据：AppModule.remoteBookRepository（servers 表 CRUD，真实）、ImportBookSettingsRepository（记住服务器）。
 *   本页不新造数据层，也不伪造远程列表。
 */
import { AppModule } from '../../../di/AppModule';
import { Server } from '../../../data/entities/Server';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

class ServerDraft {
  id: number = 0;
  name: string = '';
  config: string = '';

  constructor(id: number, name: string, config: string) {
    this.id = id;
    this.name = name;
    this.config = config;
  }
}

@Component
export struct RemoteBookScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};

  @State private servers: Server[] = [];
  @State private selectedId: number = 0;
  @State private sheetVisible: boolean = false;
  @State private editing: boolean = false;
  @State private draftName: string = '';
  @State private draftConfig: string = '';
  @State private draftId: number = 0;
  @State private loading: boolean = true;
  @State private errorText: string = '';


  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      this.servers = await AppModule.remoteBookRepository.flowServers();
      try {
        const settings = AppModule.importBookSettingsRepository.currentSettings;
        this.selectedId = settings.remoteServerId;
      } catch (error) {
        Logger.warn('RemoteBookScreen.load settings failed: ' + (error as Error).message);
      }
      this.loading = false;
    } catch (error) {
      this.loading = false;
      this.errorText = '读取服务器失败：' + (error as Error).message;
    }
  }

  private async selectServer(server: Server): Promise<void> {
    this.selectedId = server.id;
    this.sheetVisible = false;
    try {
      await AppModule.importBookSettingsRepository.update((settings) => {
        settings.remoteServerId = server.id;
        return settings;
      });
    } catch (error) {
      Logger.warn('RemoteBookScreen.save server id failed: ' + (error as Error).message);
    }
  }

  private openEdit(server: Server | null): void {
    if (server === null) {
      this.draftId = 0;
      this.draftName = '';
      this.draftConfig = '';
    } else {
      this.draftId = server.id;
      this.draftName = server.name;
      this.draftConfig = server.config === null ? '' : server.config;
    }
    this.editing = true;
  }

  private async saveDraft(): Promise<void> {
    if (this.draftName.trim().length === 0) {
      AppToast.show('服务器名称不能为空');
      return;
    }
    const server: Server = new Server();
    server.id = this.draftId > 0 ? this.draftId : Date.now();
    server.name = this.draftName.trim();
    server.type = 'WEBDAV';
    server.config = this.draftConfig;
    try {
      await AppModule.remoteBookRepository.saveServer(server);
      this.editing = false;
      AppToast.show('已保存');
      await this.load();
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  private async removeServer(server: Server): Promise<void> {
    try {
      await AppModule.remoteBookRepository.deleteServer(server);
      if (this.selectedId === server.id) {
        this.selectedId = 0;
      }
      await this.load();
      AppToast.show('已删除');
    } catch (error) {
      AppToast.show('删除失败：' + (error as Error).message);
    }
  }

  private currentName(): string {
    for (const server of this.servers) {
      if (server.id === this.selectedId) {
        return server.name;
      }
    }
    return '未选择';
  }

  @Builder
  serverSheet() {
    Column() {
      Row() {
        Text('WebDAV 服务器')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
        Text('新增')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .padding(KitTheme.spacing.sm)
          .onClick(() => {
            this.openEdit(null);
          })
      }
      .width('100%')

      if (this.servers.length === 0) {
        Text('还没有服务器。点「新增」填名称与 WebDAV 配置（账号/密码/地址）。')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .margin({ top: KitTheme.spacing.md })
          .width('100%')
      } else {
        List({ space: KitTheme.spacing.xs }) {
          ForEach(this.servers, (server: Server) => {
            ListItem() {
              Row() {
                this.serverMeta(server)
                Text('编辑')
                  .fontSize(HosType.body3)
                  .fontColor(KitTheme.scheme(this.kitRevision).primary)
                  .padding(KitTheme.spacing.sm)
                  .onClick(() => {
                    this.openEdit(server);
                  })
                Text('删除')
                  .fontSize(HosType.body3)
                  .fontColor(HosColors.warning)
                  .padding(KitTheme.spacing.sm)
                  .onClick(() => {
                    this.removeServer(server);
                  })
              }
              .width('100%')
              .padding(KitTheme.spacing.md)
              .backgroundColor(KitTheme.scheme(this.kitRevision).surfaceContainerLow)
              .borderRadius(HosRadius.card)
              .onClick(() => {
                this.selectServer(server);
              })
            }
          }, (server: Server) => server.id.toString())
        }
        .width('100%')
        .height(240)
        .margin({ top: KitTheme.spacing.sm })
      }
    }
    .width('100%')
    .padding(KitTheme.spacing.lg)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  configSheet() {
    Column() {
      Text(this.draftId > 0 ? '编辑服务器' : '新增服务器')
        .fontSize(HosType.subtitle1)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
      TextInput({ text: $$this.draftName, placeholder: '名称' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .margin({ top: KitTheme.spacing.md })
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.draftName = value;
        })
      TextArea({ text: $$this.draftConfig, placeholder: 'WebDAV 配置（JSON：url / userName / password）' })
        .height(140)
        .fontSize(HosType.body3)
        .margin({ top: KitTheme.spacing.sm })
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding(KitTheme.spacing.md)
        .onChange((value: string) => {
          this.draftConfig = value;
        })
      Row() {
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .padding(KitTheme.spacing.md)
          .onClick(() => {
            this.editing = false;
          })
        Text('保存')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .padding(KitTheme.spacing.md)
          .onClick(() => {
            this.saveDraft();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .padding(KitTheme.spacing.lg)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  serverMeta(server: Server) {
    Column() {
      Text(server.name)
        .fontSize(HosType.body2)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
      Text(server.type + (server.id === this.selectedId ? ' · 当前' : ''))
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        .margin({ top: KitTheme.spacing.xs })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text('导入远程书籍')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('服务器')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.sheetVisible = true;
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      Column() {
        Text('当前服务器：' + this.currentName())
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .width('100%')
        if (this.loading) {
          Text('正在读取服务器…')
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .margin({ top: KitTheme.spacing.md })
            .width('100%')
        } else if (this.errorText.length > 0) {
          Text(this.errorText)
            .fontSize(HosType.body3)
            .fontColor(HosColors.warning)
            .margin({ top: KitTheme.spacing.md })
            .width('100%')
        }
        Text('远程书浏览 / 下载 / 导入')
          .fontSize(HosType.subtitle2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .margin({ top: HosSpacing.xxl })
          .width('100%')
        Text('不可用：上游 book/import/remote 的远程书模型（RemoteBookManager / RemoteBookWebDav）未移植，'
          + '端上只能读写 servers 表里的服务器配置，无法列 WebDAV 目录、下载或导入远程书。')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .margin({ top: KitTheme.spacing.sm })
          .width('100%')
      }
      .width('100%')
      .padding(KitTheme.spacing.lg)
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
    .bindSheet(this.sheetVisible, this.serverSheet(), {
      height: 420,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.sheetVisible = false;
      }
    })
    .bindSheet(this.editing, this.configSheet(), {
      height: 380,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.editing = false;
      }
    })
  }
}