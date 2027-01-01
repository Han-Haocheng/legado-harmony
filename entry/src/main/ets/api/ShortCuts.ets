/**
 * 上游 api/ShortCuts.kt（69 行）C 档转写：#679 D1（卡 #682）。
 *
 * 3 条动态快捷方式（bookshelf/lastRead/readAloud）的 id、标签资源键、图标资源键、intent 形状与
 * 注册顺序逐项对齐上游；Android ShortcutManagerCompat / ShortcutInfoCompat / Intent / IconCompat
 * 在本端无同名能力，平台写入经 ShortCutManagerPort、首页/阅读 intent 经 ShortCutRouterPort 注入。
 * **C 档未验证**：无 golden、未在设备/模拟器注册过快捷方式（登记见 docs/known-deviations.md）。
 */
import { Logger } from '../utils/AppLog';

export interface ShortCutIntent {
  action: string;
  target: string;
  extras: Map<string, string>;
}

export interface ShortCutInfo {
  id: string;
  shortLabel: string;
  longLabel: string;
  iconRes: string;
  /** 上游 setIntent 单 intent 或 setIntents 数组；这里统一成数组，单 intent 即长度 1 */
  intents: ShortCutIntent[];
}

/** Android Context 的最小承载：getString(resName) + packageName */
export interface ShortCutContext {
  packageName: string;
  getString(resName: string): string;
}

/** 上游 MainActivity.createHomeIntent / createReadBookIntent 的端口 */
export interface ShortCutRouterPort {
  createHomeIntent(context: ShortCutContext): ShortCutIntent;
  createReadBookIntent(context: ShortCutContext): ShortCutIntent;
}

/** 上游 ShortcutManagerCompat.setDynamicShortcuts 的端口 */
export interface ShortCutManagerPort {
  setDynamicShortcuts(context: ShortCutContext, shortcuts: ShortCutInfo[]): void;
}

function emptyIntent(action: string, target: string): ShortCutIntent {
  return { action: action, target: target, extras: new Map<string, string>() };
}

export class ShortCuts {
  private static routerPort: ShortCutRouterPort | null = null;
  private static managerPort: ShortCutManagerPort | null = null;

  static readonly ACTION_VIEW: string = 'android.intent.action.VIEW';
  static readonly SHORTCUT_BOOKSHELF: string = 'bookshelf';
  static readonly SHORTCUT_LAST_READ: string = 'lastRead';
  static readonly SHORTCUT_READ_ALOUD: string = 'readAloud';

  static install(routerPort: ShortCutRouterPort, managerPort: ShortCutManagerPort): void {
    ShortCuts.routerPort = routerPort;
    ShortCuts.managerPort = managerPort;
  }

  private static buildBookShelfShortCutInfo(context: ShortCutContext): ShortCutInfo {
    const router: ShortCutRouterPort | null = ShortCuts.routerPort;
    if (router === null) {
      throw new Error('ShortCuts routerPort 未接入');
    }
    const bookShelfIntent: ShortCutIntent = router.createHomeIntent(context);
    bookShelfIntent.action = ShortCuts.ACTION_VIEW;
    return {
      id: ShortCuts.SHORTCUT_BOOKSHELF,
      shortLabel: context.getString('bookshelf'),
      longLabel: context.getString('bookshelf'),
      iconRes: 'ic_st_book',
      intents: [bookShelfIntent],
    };
  }

  private static buildReadBookShortCutInfo(context: ShortCutContext): ShortCutInfo {
    const router: ShortCutRouterPort | null = ShortCuts.routerPort;
    if (router === null) {
      throw new Error('ShortCuts routerPort 未接入');
    }
    const bookShelfIntent: ShortCutIntent = router.createHomeIntent(context);
    bookShelfIntent.action = ShortCuts.ACTION_VIEW;
    const readBookIntent: ShortCutIntent = router.createReadBookIntent(context);
    readBookIntent.action = ShortCuts.ACTION_VIEW;
    return {
      id: ShortCuts.SHORTCUT_LAST_READ,
      shortLabel: context.getString('last_read'),
      longLabel: context.getString('last_read'),
      iconRes: 'ic_st_rec',
      intents: [bookShelfIntent, readBookIntent],
    };
  }

  private static buildReadAloudShortCutInfo(context: ShortCutContext): ShortCutInfo {
    const readAloudIntent: ShortCutIntent = emptyIntent(ShortCuts.ACTION_VIEW, 'SharedReceiverActivity');
    readAloudIntent.extras.set('action', 'readAloud');
    return {
      id: ShortCuts.SHORTCUT_READ_ALOUD,
      shortLabel: context.getString('read_aloud'),
      longLabel: context.getString('read_aloud'),
      iconRes: 'ic_st_aloud',
      intents: [readAloudIntent],
    };
  }

  /** 上游 buildShortCuts(context)：注册顺序 lastRead → readAloud → bookshelf */
  static buildShortCuts(context: Object): void {
    const manager: ShortCutManagerPort | null = ShortCuts.managerPort;
    if (manager === null) {
      Logger.warn('ShortCuts managerPort 未接入，跳过动态快捷方式注册');
      return;
    }
    const shortCutContext: ShortCutContext = context as ShortCutContext;
    const shortcuts: ShortCutInfo[] = [
      ShortCuts.buildReadBookShortCutInfo(shortCutContext),
      ShortCuts.buildReadAloudShortCutInfo(shortCutContext),
      ShortCuts.buildBookShelfShortCutInfo(shortCutContext),
    ];
    manager.setDynamicShortcuts(shortCutContext, shortcuts);
  }
}
