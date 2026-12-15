import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { systemShare } from '@kit.ShareKit';
import { BookInfoBookUi } from './BookInfoContract';
import { ShellFeedback } from '../../shell/ShellFeedback';

/**
 * 书籍分享（系统分享面板）。上游 BookInfoTopBarActions 的 Share 钮 -> SourceCallBack 分享回调；
 * 本端落 @kit.ShareKit systemShare，拿不到 UIAbilityContext 时退剪贴板复制语义。
 *
 * 单源：详情整页动作行与两宿主（阅读页/书架）的 BookSheet「分享」钮都走这一个实现。
 */
function bookShareText(book: BookInfoBookUi): string {
  return '《' + book.name + '》' + book.author + '\n' + book.bookUrl;
}

function copyBookText(book: BookInfoBookUi): void {
  try {
    const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, bookShareText(book));
    pasteboard.getSystemPasteboard().setData(data).then((): void => {
    }).catch((): void => {
    });
  } catch (err) {
    // 剪贴板不可用：保持静默（调用方已给出反馈）
  }
}

export function shareBookInfo(ui: UIContext, book: BookInfoBookUi | null): void {
  if (book === null) {
    return;
  }
  try {
    const data: systemShare.SharedData = new systemShare.SharedData({
      utd: 'general.hyperlink',
      content: book.bookUrl
    });
    data.addRecord({
      utd: 'general.plain-text',
      content: bookShareText(book)
    });
    const controller: systemShare.ShareController = new systemShare.ShareController(data);
    const host = ui.getHostContext();
    if (host === undefined) {
      copyBookText(book);
      ShellFeedback.show(ui, '分享面板不可用，书目信息已复制');
      return;
    }
    controller.show(host as common.UIAbilityContext, { selectionMode: systemShare.SelectionMode.SINGLE })
      .catch((err: Error): void => {
        ShellFeedback.show(ui, '分享失败：' + err.message);
      });
  } catch (err) {
    copyBookText(book);
    ShellFeedback.show(ui, '分享面板不可用，书目信息已复制');
  }
}
