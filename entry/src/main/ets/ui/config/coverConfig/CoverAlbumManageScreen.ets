/**
 * 封面相册管理。上游：ui/config/coverConfig/CoverAlbumManageScreen.kt（449 行）
 *   + CoverAlbumManageViewModel.kt（169 行） + CoverAlbumContract.kt。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → SettingsPage（含返回键与标题）
 *   LazyColumn（相册卡片）                     → SettingsPage 自带 Scroll + Column/ForEach
 *                                                （不嵌 List：避免 List 套 Scroll 双滚动；相册量小）
 *   GlassCard                                  → Column + borderRadius/backgroundColor 卡片
 *   AsyncImage                                 → Image(FileUtils.fileUrl(path))
 *   AppModalBottomSheet（编辑相册）            → bindSheet
 *   CardTabRow（白天/夜间）                    → Tabs + TabContent
 *   LazyVerticalGrid（图片 3 列）              → Grid + GridItem（columnsTemplate '1fr 1fr 1fr'）
 *   AppAlertDialog（删除确认）                 → showAlertDialog
 *   AppTextField 命名框（新建/重命名）         → 页内浮层 + TextInput
 *   ActivityResult GetMultipleContents         → photoAccessHelper.PhotoViewPicker（多选）
 *
 * 功能点清单（勾选项为本文件已实现；✗ 项见文件末「不可用」）：
 *   [x] 1. 相册列表：名称 / 预览图 / 白天与夜间张数
 *   [x] 2. 当前选中相册标记（深色小字「当前」）
 *   [x] 3. 新建相册（名称非空校验）
 *   [x] 4. 重命名相册
 *   [x] 5. 删除相册（二次确认，图片目录一并删除）
 *   [x] 6. 编辑弹层：白天/夜间两个页签
 *   [x] 7. 添加图片（相册多选，最多 9 张/次）
 *   [x] 8. 删除单张图片
 *   [x] 9. 空态提示（无相册时）
 *   [x] 10. 操作失败逐条 toast（不吞错）
 *   [ ] 11. 设为默认封面（选择相册）：上游在 CoverAlbumSelectSheet（164 行），不在本批范围
 *   [ ] 12. 相册数据的渲染消费者：封面渲染仍走 CoverSettings/内置封面，
 *          CoverAlbumSelectSheet 未接之前，本页写入的相册暂不进封面
 *
 * 数据：data/repository/CoverAlbumRepository.ets（本端已有，1:1 移植，含 albums.json 索引与图片去重），
 *   本页只调其公开 API（initialize / createAlbum / renameAlbum / deleteAlbum / addImages / removeImage），
 *   不新造数据层。设置实例取 AppModule.settingsRepository（构造器要求）。
 *
 * 平台替身：上游 GetMultipleContents 返回 content:// Uri，用 contentResolver 查 displayName；
 *   本端用 PhotoViewPicker 拿 photoUris，displayName 取 uri 末段（C 类，失效范围：拿不到媒体库真实文件名）。
 */
import { common } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AppModule } from '../../../di/AppModule';
import { CoverAlbumRepository } from '../../../data/repository/CoverAlbumRepository';
import { CoverAlbum, CoverAlbumImage, CoverAlbumImageInput } from '../../../domain/model/CoverAlbum';
import { Logger } from '../../../utils/AppLog';
import { FileUtils } from '../../../utils/FileUtils';
import { HosColors, HosFontPx, HosRadius } from '../../theme/HosTokens';
import { SettingsPage, SettingsHintText, SettingsTheme, AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const NAME_DIALOG_NONE: number = 0;
const NAME_DIALOG_CREATE: number = 1;
const NAME_DIALOG_RENAME: number = 2;
const MAX_IMAGES_PER_PICK: number = 9;
const MAX_IMAGE_BYTES: number = 20 * 1024 * 1024;
const TABS_DAY: number = 0;
const TABS_NIGHT: number = 1;

@Component
export struct CoverAlbumManageScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};
  @State private albums: CoverAlbum[] = [];
  @State private selectedAlbumId: string = '';
  @State private editingAlbumId: string = '';
  @State private nameDialog: number = NAME_DIALOG_NONE;
  @State private nameDraft: string = '';
  @State private renameTargetId: string = '';
  @State private dayTabIndex: number = TABS_DAY;
  @State private busy: boolean = false;

  private repository: CoverAlbumRepository | null = null;
  private unsubscribe: (() => void) | null = null;

  aboutToAppear(): void {
    this.initRepository();
  }

  aboutToDisappear(): void {
    if (this.unsubscribe !== null) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
    this.repository = null;
  }

  // ------------------------------------------------------------ 数据装载

  private async initRepository(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      AppToast.show('未获取到应用上下文，封面相册不可用');
      return;
    }
    try {
      const repository: CoverAlbumRepository =
        new CoverAlbumRepository(host as common.UIAbilityContext, AppModule.settingsRepository);
      await repository.initialize();
      this.repository = repository;
      this.unsubscribe = repository.subscribe(() => {
        this.refresh();
      });
      this.refresh();
    } catch (error) {
      Logger.error('CoverAlbumManageScreen.initRepository failed: ' + (error as Error).message);
      AppToast.show('读取封面相册失败：' + (error as Error).message);
    }
  }

  private refresh(): void {
    const repository: CoverAlbumRepository | null = this.repository;
    if (repository === null) {
      return;
    }
    this.albums = repository.albums.slice();
    const albumId: string | null = repository.selection.albumId;
    this.selectedAlbumId = albumId === null ? '' : albumId;
  }

  private albumOf(albumId: string): CoverAlbum | null {
    for (const album of this.albums) {
      if (album.id === albumId) {
        return album;
      }
    }
    return null;
  }

  private editingAlbum(): CoverAlbum | null {
    return this.editingAlbumId.length === 0 ? null : this.albumOf(this.editingAlbumId);
  }

  private imagesOf(album: CoverAlbum | null, isDark: boolean): CoverAlbumImage[] {
    if (album === null) {
      return [];
    }
    return isDark ? album.darkImages : album.lightImages;
  }

  private previewPath(album: CoverAlbum): string {
    if (album.lightImages.length > 0) {
      return album.lightImages[0].path;
    }
    if (album.darkImages.length > 0) {
      return album.darkImages[0].path;
    }
    return '';
  }

  // ------------------------------------------------------------ 相册操作

  private openCreateDialog(): void {
    this.nameDraft = '';
    this.renameTargetId = '';
    this.nameDialog = NAME_DIALOG_CREATE;
  }

  private openRenameDialog(album: CoverAlbum): void {
    this.nameDraft = album.name;
    this.renameTargetId = album.id;
    this.nameDialog = NAME_DIALOG_RENAME;
  }

  private closeNameDialog(): void {
    this.nameDialog = NAME_DIALOG_NONE;
    this.nameDraft = '';
    this.renameTargetId = '';
  }

  private async saveName(): Promise<void> {
    const name: string = this.nameDraft.trim();
    if (name.length === 0) {
      AppToast.show('名称不能为空');
      return;
    }
    const repository: CoverAlbumRepository | null = this.repository;
    if (repository === null) {
      return;
    }
    const mode: number = this.nameDialog;
    const targetId: string = this.renameTargetId;
    this.closeNameDialog();
    this.busy = true;
    try {
      if (mode === NAME_DIALOG_CREATE) {
        this.editingAlbumId = await repository.createAlbum(name);
      } else if (mode === NAME_DIALOG_RENAME && targetId.length > 0) {
        await repository.renameAlbum(targetId, name);
      }
      this.refresh();
    } catch (error) {
      Logger.error('CoverAlbumManageScreen.saveName failed: ' + (error as Error).message);
      AppToast.show('保存相册失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  private confirmDelete(album: CoverAlbum): void {
    this.getUIContext().showAlertDialog({
      title: '删除相册',
      message: '确定删除「' + album.name + '」吗？相册内的图片文件会一并删除。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: SettingsTheme.danger(),
        action: () => {
          this.deleteAlbum(album.id);
        }
      }
    });
  }

  private async deleteAlbum(albumId: string): Promise<void> {
    const repository: CoverAlbumRepository | null = this.repository;
    if (repository === null) {
      return;
    }
    this.busy = true;
    try {
      await repository.deleteAlbum(albumId);
      if (this.editingAlbumId === albumId) {
        this.editingAlbumId = '';
      }
      this.refresh();
    } catch (error) {
      Logger.error('CoverAlbumManageScreen.deleteAlbum failed: ' + (error as Error).message);
      AppToast.show('删除相册失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  // ------------------------------------------------------------ 图片操作

  private async addImages(isDark: boolean): Promise<void> {
    const albumId: string = this.editingAlbumId;
    const repository: CoverAlbumRepository | null = this.repository;
    if (albumId.length === 0 || repository === null) {
      return;
    }
    this.busy = true;
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = MAX_IMAGES_PER_PICK;
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
      const uris: string[] = result.photoUris;
      if (uris.length === 0) {
        return;
      }
      const inputs: CoverAlbumImageInput[] = [];
      for (const uri of uris) {
        const displayName: string = uri.substring(uri.lastIndexOf('/') + 1);
        const fileUri: string = uri;
        inputs.push(new CoverAlbumImageInput(displayName, (): Promise<Uint8Array> => {
          return this.readImageBytes(fileUri);
        }));
      }
      await repository.addImages(albumId, isDark, inputs);
      this.refresh();
      AppToast.show('已添加 ' + inputs.length.toString() + ' 张图片');
    } catch (error) {
      Logger.error('CoverAlbumManageScreen.addImages failed: ' + (error as Error).message);
      AppToast.show('添加图片失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  private async removeImage(isDark: boolean, imageId: string): Promise<void> {
    const albumId: string = this.editingAlbumId;
    const repository: CoverAlbumRepository | null = this.repository;
    if (albumId.length === 0 || repository === null) {
      return;
    }
    try {
      await repository.removeImage(albumId, isDark, imageId);
      this.refresh();
    } catch (error) {
      Logger.error('CoverAlbumManageScreen.removeImage failed: ' + (error as Error).message);
      AppToast.show('删除图片失败：' + (error as Error).message);
    }
  }

  /** 上游 openStream 的替身：整段读入（大图一次性进内存，见 CoverAlbum.ets 的 C 类说明） */
  private async readImageBytes(uri: string): Promise<Uint8Array> {
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
    try {
      const stat = await fs.stat(file.fd);
      const size: number = stat.size;
      if (size <= 0 || size > MAX_IMAGE_BYTES) {
        throw new Error('图片大小异常：' + size.toString());
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const read: number = await fs.read(file.fd, buffer, { offset: 0, length: size });
      return new Uint8Array(buffer.slice(0, read));
    } finally {
      await fs.close(file);
    }
  }


  // ------------------------------------------------------------ 视图

  @Builder
  albumCard(album: CoverAlbum) {
    Row() {
      if (this.previewPath(album).length > 0) {
        Image(FileUtils.fileUrl(this.previewPath(album)))
          .width(60)
          .height(84)
          .objectFit(ImageFit.Cover)
          .borderRadius(KitTheme.radius.sm)
      } else {
        Column() {
          Text('无图')
            .fontSize(HosFontPx.body3)
            .fontColor(SettingsTheme.subText())
        }
        .width(60)
        .height(84)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(SettingsTheme.surfaceLow())
        .borderRadius(KitTheme.radius.sm)
      }

      Column() {
        Text(album.name)
          .fontSize(HosFontPx.body1)
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('白天 ' + album.lightImages.length.toString() + ' 张 · 夜间 '
          + album.darkImages.length.toString() + ' 张')
          .fontSize(HosFontPx.body3)
          .fontColor(SettingsTheme.subText())
          .margin({ top: 4 })
        if (this.selectedAlbumId === album.id) {
          Text('当前使用')
            .fontSize(HosFontPx.caption)
            .fontColor(SettingsTheme.accent())
            .margin({ top: 4 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .padding({ left: 12, right: 8 })

      Column() {
        Text('重命名')
          .fontSize(HosFontPx.body3)
          .fontColor(SettingsTheme.accent())
          .padding({ top: 6, bottom: 6 })
          .onClick(() => {
            this.openRenameDialog(album);
          })
        Text('删除')
          .fontSize(HosFontPx.body3)
          .fontColor(SettingsTheme.danger())
          .padding({ top: 6, bottom: 6 })
          .onClick(() => {
            this.confirmDelete(album);
          })
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(KitTheme.spacing.md)
    .borderRadius(HosRadius.smallButton)
    .backgroundColor(SettingsTheme.container())
    .margin({ bottom: 10 })
    .onClick(() => {
      this.editingAlbumId = album.id;
      this.dayTabIndex = TABS_DAY;
    })
  }

  @Builder
  editorSheet() {
    Column() {
      Row() {
        Text(this.editingAlbum() === null ? '' : (this.editingAlbum() as CoverAlbum).name)
          .fontSize(HosFontPx.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
        Text('添加图片')
          .fontSize(HosFontPx.subtitle2)
          .fontColor(SettingsTheme.accent())
          .padding(KitTheme.spacing.sm)
          .onClick(() => {
            this.addImages(this.dayTabIndex === TABS_NIGHT);
          })
        Text('完成')
          .fontSize(HosFontPx.subtitle2)
          .fontColor(SettingsTheme.accent())
          .padding(KitTheme.spacing.sm)
          .onClick(() => {
            this.editingAlbumId = '';
          })
      }
      .width('100%')
      .padding({ left: 12, right: 4, bottom: 4 })

      Tabs({ barPosition: BarPosition.Start, index: this.dayTabIndex }) {
        TabContent() {
          this.imageGrid(false)
        }.tabBar('白天')

        TabContent() {
          this.imageGrid(true)
        }.tabBar('夜间')
      }
      .barMode(BarMode.Fixed)
      .onChange((index: number) => {
        this.dayTabIndex = index;
      })
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(KitTheme.spacing.md)
  }

  @Builder
  imageGrid(isDark: boolean) {
    Column() {
      if (this.imagesOf(this.editingAlbum(), isDark).length === 0) {
        SettingsHintText({ text: isDark ? '还没有夜间图片：点右上「添加图片」。' : '还没有白天图片：点右上「添加图片」。' })
      } else {
        Grid() {
          ForEach(this.imagesOf(this.editingAlbum(), isDark), (image: CoverAlbumImage) => {
            GridItem() {
              Stack({ alignContent: Alignment.TopEnd }) {
                Image(FileUtils.fileUrl(image.path))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Cover)
                  .borderRadius(KitTheme.radius.sm)
                Text('×')
                  .fontSize(HosFontPx.body1)
                  .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
                  .width(26)
                  .height(26)
                  .textAlign(TextAlign.Center)
                  .borderRadius(KitTheme.radius.md)
                  .backgroundColor(HosColors.maskThick)
                  .margin(KitTheme.spacing.xs)
                  .onClick(() => {
                    this.removeImage(isDark, image.id);
                  })
              }
              .width('100%')
              .aspectRatio(5 / 7)
            }
          }, (image: CoverAlbumImage) => image.id)
        }
        .columnsTemplate('1fr 1fr 1fr')
        .columnsGap(8)
        .rowsGap(8)
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .padding(KitTheme.spacing.xs)
  }

  @Builder
  nameOverlay() {
    Column() {
      Column() {
        Text(this.nameDialog === NAME_DIALOG_CREATE ? '新建相册' : '重命名相册')
          .fontSize(HosFontPx.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .width('100%')
        TextInput({ placeholder: '相册名称', text: this.nameDraft })
          .width('100%')
          .margin({ top: 12 })
          .onChange((value: string) => {
            this.nameDraft = value;
          })
        Row() {
          Text('取消')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.subText())
            .padding(KitTheme.spacing.sm)
            .onClick(() => {
              this.closeNameDialog();
            })
          Text('保存')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.accent())
            .padding(KitTheme.spacing.sm)
            .onClick(() => {
              this.saveName();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
        .margin({ top: 8 })
      }
      .width('86%')
      .padding(KitTheme.spacing.lg)
      .borderRadius(HosRadius.smallButton)
      .backgroundColor(SettingsTheme.container())
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(HosColors.maskLight)
  }

  build() {
    Stack() {
      Column() {
        SettingsPage({ title: '封面相册', onBack: () => { this.onBack(); } }) {
          Column() {
            Row() {
              Text('新建相册')
                .fontSize(HosFontPx.subtitle2)
                .fontColor(SettingsTheme.accent())
                .onClick(() => {
                  this.openCreateDialog();
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })

            if (this.albums.length === 0) {
              SettingsHintText({
                text: '还没有封面相册。新建相册后，可在相册里按白天/夜间分别添加图片；'
                  + '每张图片按内容哈希去重（同一张图重复添加只保留一份）。'
              })
            } else {
              Column() {
                ForEach(this.albums, (album: CoverAlbum) => {
                  this.albumCard(album)
                }, (album: CoverAlbum) => album.id)
              }
              .width('100%')
              .padding({ left: 16, right: 16 })
            }

            SettingsHintText({
              text: '说明：相册数据已落盘（albums.json + 图片目录），但「设为默认封面」的相册选择页'
                + '（上游 CoverAlbumSelectSheet）不在本批，封面渲染仍走内置封面；本页不提供假选择。'
            })
          }
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')

      if (this.nameDialog !== NAME_DIALOG_NONE) {
        this.nameOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.editingAlbumId.length > 0, this.editorSheet(), {
      height: 620,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.editingAlbumId = '';
      }
    })
  }
}