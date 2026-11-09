import { common } from '@kit.AbilityKit';
import { AppServices } from '../service/AppServices';
import { Book } from '../model/Book';
import { ReadConfig } from '../model/ReadConfig';
import { Logger } from '../common/Logger';
import { BookshelfView } from '../view/BookshelfView';
import { ReaderView } from '../view/ReaderView';
import { ReplaceRuleView } from '../view/ReplaceRuleView';
import { ReplaceRule } from '../model/ReplaceRule';

/**
 * 应用壳：书架 / 阅读页二选一，负责服务初始化与书架数据刷新。
 */
@Entry
@Component
struct Index {
  @State books: Book[] = [];
  @State readerVisible: boolean = false;
  @State currentBook: Book = new Book();
  @State loading: boolean = false;
  @State toast: string = '';
  @State readConfig: ReadConfig = new ReadConfig();
  @State replaceVisible: boolean = false;
  @State replaceRules: ReplaceRule[] = [];

  aboutToAppear(): void {
    this.initServices();
  }

  /** 打开替换净化规则页并刷新列表 */
  private async openReplace(): Promise<void> {
    this.replaceVisible = true;
    await this.loadReplaceRules();
  }

  private async loadReplaceRules(): Promise<void> {
    try {
      this.replaceRules = await AppServices.replaceRules.queryAll();
    } catch (err) {
      Logger.error('loadReplaceRules failed: ' + (err as Error).message);
      this.showToast('规则加载失败');
    }
  }

  private async toggleRule(rule: ReplaceRule): Promise<void> {
    try {
      await AppServices.replaceRules.setEnabled(rule.id, !rule.isEnabled);
      await this.loadReplaceRules();
    } catch (err) {
      Logger.error('toggleRule failed: ' + (err as Error).message);
      this.showToast('操作失败');
    }
  }

  private async deleteRule(rule: ReplaceRule): Promise<void> {
    try {
      await AppServices.replaceRules.delete(rule.id);
      await this.loadReplaceRules();
      this.showToast('已删除');
    } catch (err) {
      Logger.error('deleteRule failed: ' + (err as Error).message);
      this.showToast('删除失败');
    }
  }

  private async saveRule(rule: ReplaceRule): Promise<void> {
    try {
      if (rule.id === 0) {
        await AppServices.replaceRules.insert(rule);
      } else {
        await AppServices.replaceRules.update(rule);
      }
      await this.loadReplaceRules();
      this.showToast('已保存');
    } catch (err) {
      Logger.error('saveRule failed: ' + (err as Error).message);
      this.showToast('保存失败');
    }
  }

  onBackPress(): boolean {
    if (this.replaceVisible) {
      this.replaceVisible = false;
      return true;
    }
    if (this.readerVisible) {
      this.readerVisible = false;
      this.reload();
      return true;
    }
    return false;
  }

  private async initServices(): Promise<void> {
    this.loading = true;
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.showToast('初始化失败：未获取到应用上下文');
        return;
      }
      await AppServices.init(host as common.UIAbilityContext);
      this.readConfig = await AppServices.settings.loadReadConfig();
      await this.reload();
    } catch (err) {
      Logger.error('initServices failed: ' + JSON.stringify(err));
      this.showToast('初始化失败，请重启应用');
    } finally {
      this.loading = false;
    }
  }

  private async reload(): Promise<void> {
    try {
      const list: Book[] = await AppServices.books.queryAll();
      list.sort((a: Book, b: Book) => b.durChapterTime - a.durChapterTime);
      this.books = list;
    } catch (err) {
      Logger.error('reload failed: ' + JSON.stringify(err));
      this.showToast('读取书架失败');
    }
  }

  private showToast(message: string): void {
    this.toast = message;
    setTimeout(() => {
      if (this.toast === message) {
        this.toast = '';
      }
    }, 1800);
  }

  private async openBook(book: Book): Promise<void> {
    try {
      this.readConfig = await AppServices.settings.loadReadConfig();
    } catch (err) {
      Logger.error('loadReadConfig failed: ' + JSON.stringify(err));
    }
    this.currentBook = Book.copyOf(book);
    this.readerVisible = true;
  }

  private exitReader(): void {
    this.readerVisible = false;
    this.reload();
  }

  private async importBook(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    try {
      const imported: Book | null = await AppServices.importer.importLocalBook();
      if (imported !== null) {
        await this.reload();
        this.showToast('已导入《' + imported.name + '》');
      }
    } catch (err) {
      Logger.error('import failed: ' + JSON.stringify(err));
      this.showToast('导入失败，请确认文件格式');
    } finally {
      this.loading = false;
    }
  }

  private confirmDelete(book: Book): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除书籍',
      message: '确定删除《' + book.name + '》吗？章节缓存会一并清除。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#D33A3A',
        action: () => {
          this.deleteBook(book);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteBook(book: Book): Promise<void> {
    try {
      await AppServices.books.delete(book.bookUrl);
      await AppServices.chapters.deleteByBook(book.bookUrl);
      await this.reload();
      this.showToast('已删除《' + book.name + '》');
    } catch (err) {
      Logger.error('delete failed: ' + JSON.stringify(err));
      this.showToast('删除失败');
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.replaceVisible) {
        ReplaceRuleView({
          rules: this.replaceRules,
          onBack: () => {
            this.replaceVisible = false;
          },
          onToggle: (rule: ReplaceRule) => {
            this.toggleRule(rule);
          },
          onDelete: (rule: ReplaceRule) => {
            this.deleteRule(rule);
          },
          onSave: (rule: ReplaceRule) => {
            this.saveRule(rule);
          }
        })
      } else if (this.readerVisible) {
        ReaderView({
          book: this.currentBook,
          config: this.readConfig,
          onExit: () => {
            this.exitReader();
          }
        })
      } else {
        BookshelfView({
          books: this.books,
          onOpen: (book: Book) => {
            this.openBook(book);
          },
          onImport: () => {
            this.importBook();
          },
          onDelete: (book: Book) => {
            this.confirmDelete(book);
          },
          onOpenReplace: () => {
            this.openReplace();
          }
        })
      }

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color('#C0633F')
          Text('处理中…')
            .fontSize(13)
            .fontColor('#888888')
            .margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#66000000')
      }

      if (this.toast.length > 0) {
        Text(this.toast)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#CC000000')
          .borderRadius(18)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .margin({ bottom: 48 })
      }
    }
    .width('100%')
    .height('100%')
  }
}
