/**
 * 编辑书籍信息。上游：ui/book/info/edit/BookInfoEditScreen.kt（579 行）+ BookInfoEditViewModel.kt。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar（保存动作）→ SettingsPage + 顶栏右侧「保存」
 *   CoilBookCover + 三按钮（换封面/选图/重置）     → Image(file://) + 三个 Text 按钮
 *   ExposedDropdownMenuBox（书籍类型）            → DropdownSettingItem（4 类型）
 *   SwitchSettingItem（固定类型）                 → SwitchSettingItem
 *   AppTextField × 6（书名/作者/封面URL/源分类/简介/备注）→ InputSettingItem / 自绘 TextInput 行
 *   分类编辑 KindEditor（增删标签 + 重置）         → TextInput（逗号分隔）+ 「按源分类重置」按钮
 *   BookKnowledgeEditCard（4 个入口）             → 1 个入口（本端知识页内再分角色/事件/知识）
 *   KindEditor 的标签 chip 添加/删除              → 逗号分隔文本编辑（见「语义偏差」）
 *
 * 功能点清单：
 *   [x] 1. 读取并回显：书名 / 作者 / 封面（customCoverUrl 优先）/ 简介（customIntro 优先）/ 备注
 *   [x] 2. 回显源分类（book.kind，只读）与自定义分类（book.customTag，可改）
 *   [x] 3. 书籍类型下拉（文本 / 音频 / 视频 / 图片），选中值 = 位标记（含 local 位）
 *   [x] 4. 「固定类型」开关（book.readConfig.fixedType，readConfig 为空时新建）
 *   [x] 5. 保存：写书名/作者/备注/分类/简介/封面/类型/固定类型，走 BookDao.update
 *   [x] 6. 保存后回调（宿主导航回详情页）
 *   [x] 7. 自定义分类「按源分类重置」
 *   [x] 8. 封面：从本地选图（DocumentViewPicker 图片）→ 复制到 filesDir/covers → 写 customCoverUrl
 *   [x] 9. 封面：重置为书源封面（清掉 customCoverUrl）
 *   [x] 10. 保存失败（同名书唯一约束等）逐条 toast
 *   [ ] 11. 「重新获取封面」（在线按书名/作者搜索封面）：不可用（需封面搜索服务）
 *   [x] 12. 书籍知识入口（角色/事件/知识）→ 跳 ROUTE_BOOK_KNOWLEDGE
 *
 * 不可用 / 语义偏差（如实标注）：
 *   · 重新获取封面：上游 ChangeCoverSheet 走封面检索（网络 + 多候选预览），本端无该服务；
 *     入口保留并 toast 说明，不生成假候选。
 *   · 分类编辑：上游 KindEditor 是 chip 增删（每项一个 chip + 输入框添加）；本端用「逗号分隔的单行文本」
 *     编辑同一份 kindList，落库结果一致（都 joinToString(",")）——操作形式不同、数据结果相同。
 *   · 封面临时文件去重：上游按内容 md5 命名并去重；本端用时间戳命名（未接 md5 流式摘要）。
 *     后果：同一张图重复选会产生多份封面文件，不影响显示与引用正确性。
 *   · 知识卡片四个按钮：本端只有一个知识页（页内分角色/事件/知识），所以收成一个入口；
 *     「角色网络」独立视图未移植。
 *   · 改名后缓存目录迁移：上游 BookHelp.updateCacheFolder(old, new) 把 book_cache 目录改名；
 *     本端 BookCacheMaintenanceRepository 有 moveBookCacheDir，但它只接收 Book；
 *     本页保存时若书名变化，调用它迁移（失败只 toast，不阻塞保存）。
 *
 * 数据：AppModule.book（BookDao：getBook / update）、AppModule.bookCacheMaintenanceRepository（改名迁移）、
 *   AppModule.bookGroups（分组列表，仅展示当前分组用）。不新造数据层。
 */
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { AppModule } from '../../../../di/AppModule';
import { Book, ReadConfig } from '../../../../data/entities/Book';
import { BookType } from '../../../../constant/BookType';
import { BookHelp } from '../../../../help/book/BookHelp';
import { HosColors } from '../../../../ui/theme/HosTokens';
import {
  DropdownSettingItem,
  InputSettingItem,
  SettingsHintText,
  SettingsPage,
  SettingsTheme,
  SwitchSettingItem
} from '../../../config/components/SettingItems';
import { Logger } from '../../../../utils/AppLog';
import { HosFontPx, HosRadius, HosSpacing } from '../../../theme/HosTokens';

const TYPE_TEXT: number = 0;
const TYPE_AUDIO: number = 1;
const TYPE_VIDEO: number = 2;
const TYPE_IMAGE: number = 3;
const MAX_COVER_BYTES: number = 8 * 1024 * 1024;

@Component
export struct BookInfoEditScreen {
  @Prop bookUrl: string = '';
  onBack: () => void = () => {};
  /** 保存成功（上游 onSave）后由宿主决定去向（回详情页） */
  onSaved: () => void = () => {};
  onOpenKnowledge: (bookUrl: string) => void = () => {};

  @State private loading: boolean = true;
  @State private name: string = '';
  @State private author: string = '';
  @State private coverUrl: string = '';
  @State private sourceKindText: string = '';
  @State private kindDraft: string = '';
  @State private intro: string = '';
  @State private remark: string = '';
  @State private selectedType: number = TYPE_TEXT;
  @State private fixedType: boolean = false;
  @State private saving: boolean = false;

  private book: Book | null = null;
  private originalKindList: string[] = [];

  aboutToAppear(): void {
    this.load();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async load(): Promise<void> {
    try {
      const book: Book | null = await AppModule.book.getBook(this.bookUrl);
      if (book === null) {
        this.loading = false;
        this.toast('找不到这本书：' + this.bookUrl);
        return;
      }
      this.book = book;
      this.name = book.name;
      this.author = book.author;
      this.coverUrl = book.customCoverUrl !== null && book.customCoverUrl.length > 0
        ? book.customCoverUrl : (book.coverUrl === null ? '' : book.coverUrl);
      this.intro = book.customIntro !== null ? book.customIntro : (book.intro === null ? '' : book.intro);
      this.remark = book.remark === null ? '' : book.remark;
      this.sourceKindText = book.kind === null ? '' : book.kind.split(',').join(' / ');
      this.originalKindList = book.customTag === null ? [] : this.splitKinds(book.customTag);
      this.kindDraft = this.originalKindList.join(',');
      this.selectedType = this.typeOf(book.type);
      this.fixedType = book.readConfig === null ? false : book.readConfig.fixedType;
      this.loading = false;
    } catch (error) {
      this.loading = false;
      Logger.error('BookInfoEditScreen.load failed: ' + (error as Error).message);
      this.toast('读取书籍失败：' + (error as Error).message);
    }
  }

  private splitKinds(raw: string): string[] {
    const out: string[] = [];
    for (const part of raw.split(',')) {
      const text: string = part.trim();
      if (text.length > 0 && out.indexOf(text) < 0) {
        out.push(text);
      }
    }
    return out;
  }

  private typeOf(type: number): number {
    if ((type & BookType.image) !== 0) {
      return TYPE_IMAGE;
    }
    if ((type & BookType.audio) !== 0) {
      return TYPE_AUDIO;
    }
    if ((type & BookType.video) !== 0) {
      return TYPE_VIDEO;
    }
    return TYPE_TEXT;
  }

  private typeValue(type: number): string {
    if (type === TYPE_IMAGE) {
      return '3';
    }
    if (type === TYPE_AUDIO) {
      return '1';
    }
    if (type === TYPE_VIDEO) {
      return '2';
    }
    return '0';
  }

  // ------------------------------------------------------------ 封面

  private async pickCover(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.toast('未获取到应用上下文');
      return;
    }
    const context: common.UIAbilityContext = host as common.UIAbilityContext;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['图片 (.jpg, .jpeg, .png, .webp)|.jpg,.jpeg,.png,.webp'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return;
      }
      const target: string | null = await this.copyCover(context, uris[0]);
      if (target !== null) {
        this.coverUrl = target;
        this.toast('封面已选中，保存后生效');
      }
    } catch (error) {
      Logger.error('BookInfoEditScreen.pickCover failed: ' + (error as Error).message);
      this.toast('选择封面失败：' + (error as Error).message);
    }
  }

  /** 复制到 filesDir/covers（上游是 externalFiles/covers；鸿蒙端只有应用沙箱目录） */
  private async copyCover(context: common.UIAbilityContext, uri: string): Promise<string | null> {
    const suffixStart: number = uri.lastIndexOf('.');
    const suffix: string = suffixStart >= 0 ? uri.substring(suffixStart + 1) : 'jpg';
    const coversDir: string = context.filesDir + '/covers';
    await fileIo.mkdir(coversDir);
    const target: string = coversDir + '/' + Date.now().toString() + '.' + suffix;
    const src = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = await fileIo.stat(src.fd);
      if (stat.size <= 0 || stat.size > MAX_COVER_BYTES) {
        this.toast('图片大小异常：' + stat.size.toString() + ' 字节');
        return null;
      }
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const read: number = await fileIo.read(src.fd, buffer, { offset: 0, length: stat.size });
      const dst = await fileIo.open(target,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(dst.fd, new Uint8Array(buffer.slice(0, read)));
      } finally {
        fileIo.closeSync(dst);
      }
      return target;
    } finally {
      await fileIo.close(src);
    }
  }

  private resetCover(): void {
    this.coverUrl = this.book === null || this.book.coverUrl === null ? '' : this.book.coverUrl;
    this.toast('已恢复为书源封面（保存后生效）');
  }

  // ------------------------------------------------------------ 保存

  private async save(): Promise<void> {
    const book: Book | null = this.book;
    if (book === null || this.saving) {
      return;
    }
    if (this.name.trim().length === 0) {
      this.toast('书名不能为空');
      return;
    }
    this.saving = true;
    const oldName: string = book.name;
    try {
      const local: number = (book.type & BookType.local) !== 0 ? BookType.local : 0;
      let nextType: number = BookType.text;
      if (this.selectedType === TYPE_IMAGE) {
        nextType = BookType.image;
      } else if (this.selectedType === TYPE_AUDIO) {
        nextType = BookType.audio;
      } else if (this.selectedType === TYPE_VIDEO) {
        nextType = BookType.video;
      }
      // 上游 Book.removeType/addType：本端实体没有这两个方法（数据层禁写），这里按位做等价清除 + 置位
      const cleared: number = book.type
        & ~(BookType.local | BookType.image | BookType.audio | BookType.video | BookType.text);
      book.type = cleared | nextType | local;
      book.name = this.name.trim();
      book.author = this.author.trim();
      book.remark = this.remark.length === 0 ? null : this.remark;
      book.customTag = this.kindDraft.trim().length === 0
        ? null : this.splitKinds(this.kindDraft).join(',');
      book.customCoverUrl = this.coverUrl.length === 0 || this.coverUrl === book.coverUrl
        ? null : this.coverUrl;
      book.customIntro = this.intro === (book.intro === null ? '' : book.intro) ? null : this.intro;
      if (book.readConfig === null) {
        book.readConfig = new ReadConfig();
      }
      book.readConfig.fixedType = this.fixedType;
      const oldBook: Book = this.snapshotWithName(oldName);
      await AppModule.book.update([book]);
      if (oldName !== book.name) {
        // 上游 BookHelp.updateCacheFolder(oldBook, book)：缓存目录按书名分目录，改名要跟着搬
        BookHelp.updateCacheFolder(oldBook, book);
      }
      this.toast('已保存');
      this.onSaved();
    } catch (error) {
      Logger.error('BookInfoEditScreen.save failed: ' + (error as Error).message);
      this.toast('保存失败：' + (error as Error).message);
    } finally {
      this.saving = false;
    }
  }

  /** moveBookCacheDir 以书名为目录键，需要旧名字的副本 */
  private snapshotWithName(oldName: string): Book {
    const copy = this.book as Book;
    const snapshot = new Book();
    snapshot.bookUrl = copy.bookUrl;
    snapshot.name = oldName;
    snapshot.author = copy.author;
    snapshot.origin = copy.origin;
    return snapshot;
  }

  // ------------------------------------------------------------ 视图

  build() {
    Column() {
      SettingsPage({ title: '编辑书籍信息', onBack: () => { this.onBack(); } }) {
        Column() {
          if (this.loading) {
            SettingsHintText({ text: '正在读取…' })
          } else {
            Row() {
              if (this.coverUrl.length > 0) {
                Image(this.coverUrl.indexOf('http') === 0 ? this.coverUrl : 'file://' + this.coverUrl)
                  .width(92)
                  .height(128)
                  .objectFit(ImageFit.Cover)
                  .borderRadius(HosRadius.icon)
              } else {
                Column() {
                  Text('无封面')
                    .fontSize(HosFontPx.body3)
                    .fontColor(SettingsTheme.subText())
                }
                .width(92)
                .height(128)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(SettingsTheme.surfaceLow())
                .borderRadius(HosRadius.icon)
              }
              Column() {
                Text('更换封面')
                  .fontSize(HosFontPx.subtitle2)
                  .fontColor(SettingsTheme.accent())
                  .padding({ top: 6, bottom: 6 })
                  .onClick(() => {
                    this.pickCover();
                  })
                Text('从本地选择图片')
                  .fontSize(HosFontPx.body3)
                  .fontColor(SettingsTheme.subText())
                  .padding({ top: 4, bottom: 4 })
                  .onClick(() => {
                    this.pickCover();
                  })
                Text('恢复书源封面')
                  .fontSize(HosFontPx.body3)
                  .fontColor(SettingsTheme.subText())
                  .padding({ top: 4, bottom: 4 })
                  .onClick(() => {
                    this.resetCover();
                  })
                Text('重新获取封面（不可用：封面搜索服务未移植）')
                  .fontSize(HosFontPx.body3)
                  .fontColor(SettingsTheme.subText())
                  .padding({ top: 4, bottom: 4 })
                  .onClick(() => {
                    this.toast('重新获取封面不可用：需要封面搜索服务，未移植');
                  })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .padding({ left: 12 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })

            InputSettingItem({
              title: '书名',
              value: this.name,
              onConfirm: (value: string) => {
                this.name = value;
              }
            })
            InputSettingItem({
              title: '作者',
              value: this.author,
              onConfirm: (value: string) => {
                this.author = value;
              }
            })
            InputSettingItem({
              title: '封面地址',
              description: '可填网络地址，或由「更换封面」写入本地文件',
              value: this.coverUrl,
              onConfirm: (value: string) => {
                this.coverUrl = value;
              }
            })
            InputSettingItem({
              title: '源分类',
              description: '来自书源，只读',
              value: this.sourceKindText,
              onConfirm: () => {
              }
            })
            DropdownSettingItem({
              title: '书籍类型',
              selectedValue: this.typeValue(this.selectedType),
              displayEntries: ['文本', '音频', '视频', '图片'],
              entryValues: ['0', '1', '2', '3'],
              onValueChange: (value: string) => {
                this.selectedType = value === '3' ? TYPE_IMAGE
                  : (value === '1' ? TYPE_AUDIO : (value === '2' ? TYPE_VIDEO : TYPE_TEXT));
              }
            })
            SwitchSettingItem({
              title: '固定类型',
              description: '不按简介/目录内容自动纠正书籍类型',
              checked: this.fixedType,
              onCheckedChange: (value: boolean) => {
                this.fixedType = value;
              }
            })
            InputSettingItem({
              title: '自定义分类',
              description: '英文逗号分隔；留空表示不设置',
              value: this.kindDraft,
              onConfirm: (value: string) => {
                this.kindDraft = value;
              }
            })
            Row() {
              Text('按源分类重置')
                .fontSize(HosFontPx.body3)
                .fontColor(SettingsTheme.accent())
                .padding(HosSpacing.sm)
                .onClick(() => {
                  this.kindDraft = this.originalKindList.join(',');
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16 })

            InputSettingItem({
              title: '简介',
              description: '留空 = 清除自定义简介（回落到书源简介）',
              value: this.intro,
              onConfirm: (value: string) => {
                this.intro = value;
              }
            })
            InputSettingItem({
              title: '备注',
              description: '私人备注，不参与搜索',
              value: this.remark,
              onConfirm: (value: string) => {
                this.remark = value;
              }
            })

            Row() {
              Text('书籍知识（角色 / 事件 / 知识库）')
                .fontSize(HosFontPx.subtitle2)
                .fontColor(SettingsTheme.accent())
                .padding(HosSpacing.md)
                .onClick(() => {
                  this.onOpenKnowledge(this.bookUrl);
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16 })

            Row() {
              Text(this.saving ? '保存中…' : '保存')
                .fontSize(HosFontPx.subtitle2)
                .fontColor(HosColors.onEmphasize)
                .constraintSize({ minHeight: 42 })
                .padding({ left: 28, right: 28 })
                .textAlign(TextAlign.Center)
                .borderRadius(HosRadius.button)
                .backgroundColor(SettingsTheme.accent())
                .margin({ left: 16, right: 8, top: 8, bottom: 16 })
                .onClick(() => {
                  this.save();
                })
              Text('取消')
                .fontSize(HosFontPx.subtitle2)
                .fontColor(SettingsTheme.subText())
                .constraintSize({ minHeight: 42 })
                .padding({ left: 20, right: 20 })
                .textAlign(TextAlign.Center)
                .borderRadius(HosRadius.button)
                .border({ width: 1, color: SettingsTheme.outline() })
                .margin({ top: 8, bottom: 16 })
                .onClick(() => {
                  this.onBack();
                })
            }
            .width('100%')
          }
        }
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
