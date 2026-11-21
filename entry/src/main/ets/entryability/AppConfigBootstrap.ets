import { common } from '@kit.AbilityKit';
import { AppConfigStore } from '../help/config/AppConfigStore';
import { AppConfigStoreDaoImpl } from '../data/AppConfigStoreDaoImpl';
import { Logger } from '../utils/AppLog';

/**
 * 设置系统的启动装配。上游：App.kt onCreate 首行 AppConfigStore.init(context)
 *
 * 上游是进程启动同步 init；鸿蒙的 UIAbility.onCreate 是同步生命周期回调，不能 await，
 * 所以这里拆成两半：
 *   - start()：EntryAbility.onCreate 里调，开始加载（不阻塞生命周期回调）
 *   - ready()：首页在首次读设置之前 await 它，保证「读设置的时刻配置系统已就绪」
 *
 * 依赖：ConfigPrefStore 端口由 data/AppConfigStoreDaoImpl 实现（数据层在做）。在它落地前
 * AppConfigStore.init(new AppConfigStoreDaoImpl(...)) 这一步会因 ArkTS 名义类型检查报错，
 * 接口就位后本文件不需要改。
 */
export class AppConfigBootstrap {
  private static task: Promise<void> | null = null;

  /** EntryAbility.onCreate 调：启动一次，重复调用无副作用 */
  static start(context: common.UIAbilityContext): void {
    if (AppConfigBootstrap.task !== null) {
      return;
    }
    AppConfigBootstrap.task = AppConfigBootstrap.run(context);
  }

  /** 首次读配置前 await：没启动过就先启动 */
  static async ready(context: common.UIAbilityContext): Promise<void> {
    AppConfigBootstrap.start(context);
    const task: Promise<void> | null = AppConfigBootstrap.task;
    if (task !== null) {
      await task;
    }
  }

  private static async run(context: common.UIAbilityContext): Promise<void> {
    try {
      await AppConfigStore.init(new AppConfigStoreDaoImpl(context));
      Logger.info('AppConfigStore initialized');
    } catch (err) {
      // 配置系统起不来不能挡住启动：上游这里是必然成功的同步 init，鸿蒙侧读盘可能失败。
      Logger.error('AppConfigStore init failed: ' + (err as Error).message);
    }
  }
}
