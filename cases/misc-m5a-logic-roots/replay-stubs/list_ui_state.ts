// 边界替身：ui/widget/components/ListScaffold 的 ListUiState/SelectableItem 契约（UI 组件文件不进重放树）。
export class ListUiState<T> {
  items: any[] = [];
  selectedIds: string[] = [];
  searchKey: string = '';
  isSearch: boolean = false;
  isLoading: boolean = false;
}

export class SelectableItem<T> {
  id: any = null;
}
