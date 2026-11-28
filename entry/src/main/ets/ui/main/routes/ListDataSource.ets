/**
 * LazyForEach 的数据源：把一段数组包成 ArkUI 的 IDataSource。
 *
 * 只为「条目数不受控」的列表准备（文件目录、书签明细），配合 List + LazyForEach 用；
 * 定长/少量条目直接用 ForEach 即可，不要为几个 item 上懒加载。
 */
export class ListDataSource implements IDataSource {
  private items: Object[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(items: Object[]) {
    this.items = items;
  }

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): Object {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos: number = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }

  /** 整表替换后通知 List 重取（条目数变化走 onDataReloaded 最省事） */
  reset(items: Object[]): void {
    this.items = items;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }
}
