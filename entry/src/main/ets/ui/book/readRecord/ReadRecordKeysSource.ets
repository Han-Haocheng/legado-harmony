/**
 * LazyForEach 数据源：把一段 key 数组包成 ArkUI 的 IDataSource。
 *
 * 阅读记录页的三个面（汇总日期 / 时间线日期 / 最后阅读条目）都由 ViewModel 快照派生，
 * 条目数不受控，统一用 List + LazyForEach；每组的行仍用 ForEach（单日条目有限）。
 */
export class ReadRecordKeysSource implements IDataSource {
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

  reset(items: Object[]): void {
    this.items = items;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }
}
