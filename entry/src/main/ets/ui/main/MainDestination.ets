/**
 * 主界面底部目的地。上游：ui/main/MainDestination.kt
 *
 * 上游是 sealed class + @StringRes 标签；ArkTS 没有资源 id 的一等公民（$r 只能给
 * 资源组件用），所以标签直接存上游 values-zh-rCN/strings.xml 里的中文。
 * 顺序、默认首页、显示开关全部沿用上游语义：
 *   - mainDestinations 的顺序是 Bookshelf, Explore, Rss, My（首页已删：#183 总账 8，
 *     用户裁定 2026-12-12 移除；上游顺序 Home, Bookshelf, Explore, Rss, My 中 Home
 *     不再移植）
 *   - 实际顺序由设置项 mainNavigationOrder 决定（AppShellSettings 默认
 *     "bookshelf,explore,rss,my"）
 *   - 默认首页 defaultHomePage = "bookshelf"
 */

export class MainDestination {
  /** 与上游 MainDestination.route 一致（模块内标识，不是路由名） */
  route: string;
  /** 对应上游 labelId 指向的中文串 */
  label: string;

  constructor(route: string, label: string) {
    this.route = route;
    this.label = label;
  }
}

/** 全局壳主页目的地名（HdsNavigation homeDestination.name，W1 issue #172） */
export const SHELL_HOME_ROUTE = 'main';
export const DEST_BOOKSHELF: MainDestination = new MainDestination('bookshelf', '书架');
export const DEST_EXPLORE: MainDestination = new MainDestination('explore', '发现');
export const DEST_RSS: MainDestination = new MainDestination('rss', '订阅');
export const DEST_MY: MainDestination = new MainDestination('my', '我的');

/** 上游 MainDestination.mainDestinations（persistentListOf；DEST_HOME 已按 #183 裁定删除） */
export const MAIN_DESTINATIONS: MainDestination[] = [
  DEST_BOOKSHELF, DEST_EXPLORE, DEST_RSS, DEST_MY
];

export class MainDestinationTable {
  /** 按 route 取目的地；不认识返回 null */
  static byRoute(route: string): MainDestination | null {
    for (const dest of MAIN_DESTINATIONS) {
      if (dest.route === route) {
        return dest;
      }
    }
    return null;
  }

  /**
   * 上游 MainDestination.ordered(order)：
   * 设置里的顺序优先（去重、丢弃不认识的值），没提到的目的地按原顺序补在后面。
   */
  static ordered(order: string): MainDestination[] {
    const result: MainDestination[] = [];
    const keys: string[] = order.split(',');
    for (const raw of keys) {
      const key: string = raw.trim();
      if (key.length === 0) {
        continue;
      }
      const dest: MainDestination | null = MainDestinationTable.byRoute(key);
      if (dest === null) {
        continue;
      }
      if (!MainDestinationTable.contains(result, dest.route)) {
        result.push(dest);
      }
    }
    for (const dest of MAIN_DESTINATIONS) {
      if (!MainDestinationTable.contains(result, dest.route)) {
        result.push(dest);
      }
    }
    return result;
  }

  private static contains(list: MainDestination[], route: string): boolean {
    for (const dest of list) {
      if (dest.route === route) {
        return true;
      }
    }
    return false;
  }
}
