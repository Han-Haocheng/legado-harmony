/**
 * 规则导入状态模型（逻辑/模型面 1:1）。上游：app/src/main/java/io/legado/app/ui/widget/components/importComponents/ImportState.kt
 * （ImportItemWrapper<T> / ImportStatus / BaseImportUiState<T>），pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * ArkTS 映射（平台差异，登记见 docs/known-deviations.md「其余逻辑根批 M-5a」）：
 *  - Kotlin data class 的 copy(...) → 显式 copyWith*（ArkTS 无具名参数）；
 *  - Kotlin sealed interface（Idle/Loading/Error/Success）→ 单类 + kind 标签 + 静态工厂 + copyWith*；
 *  - UUID.randomUUID() → 进程内单调计数（entryId 只用于列表 key，不进 golden、不落库）；
 *  - keepOriginalName/keepOriginalGroup/keepOriginalEnable/customGroup/isAddGroup 字段逐字保留。
 */

/** 上游 enum class ImportStatus { New, Update, Existing, Error } */
export enum ImportStatus {
  New = 'New',
  Update = 'Update',
  Existing = 'Existing',
  Error = 'Error'
}

let entryIdCounter: number = 0;

/** 上游 ImportItemWrapper<T>(data, oldData=null, isSelected=true, status=New, entryId=UUID) */
export class ImportItemWrapper<T> {
  readonly data: T;
  readonly oldData: T | null;
  readonly isSelected: boolean;
  readonly status: ImportStatus;
  readonly entryId: string;

  constructor(data: T, oldData: T | null = null, isSelected: boolean = true,
    status: ImportStatus = ImportStatus.New, entryId: string = ImportItemWrapper.nextEntryId()) {
    this.data = data;
    this.oldData = oldData;
    this.isSelected = isSelected;
    this.status = status;
    this.entryId = entryId;
  }

  private static nextEntryId(): string {
    entryIdCounter += 1;
    return Date.now().toString() + '-' + entryIdCounter.toString();
  }

  /** 上游 item.copy(isSelected = ...) */
  copyWithSelected(isSelected: boolean): ImportItemWrapper<T> {
    return new ImportItemWrapper<T>(this.data, this.oldData, isSelected, this.status, this.entryId);
  }

  /** 上游 item.copy(data = ...) */
  copyWithData(data: T): ImportItemWrapper<T> {
    return new ImportItemWrapper<T>(data, this.oldData, this.isSelected, this.status, this.entryId);
  }
}

/** 上游 sealed interface BaseImportUiState<out T>（Idle / Loading / Error / Success） */
export class BaseImportUiState<T> {
  static readonly IDLE: string = 'Idle';
  static readonly LOADING: string = 'Loading';
  static readonly ERROR: string = 'Error';
  static readonly SUCCESS: string = 'Success';

  readonly kind: string;
  readonly msg: string;
  readonly source: string;
  readonly items: ImportItemWrapper<T>[];
  readonly version: number;
  readonly keepOriginalName: boolean;
  readonly keepOriginalGroup: boolean;
  readonly keepOriginalEnable: boolean;
  readonly customGroup: string | null;
  readonly isAddGroup: boolean;

  private constructor(kind: string, msg: string, source: string, items: ImportItemWrapper<T>[],
    version: number, keepOriginalName: boolean, keepOriginalGroup: boolean,
    keepOriginalEnable: boolean, customGroup: string | null, isAddGroup: boolean) {
    this.kind = kind;
    this.msg = msg;
    this.source = source;
    this.items = items;
    this.version = version;
    this.keepOriginalName = keepOriginalName;
    this.keepOriginalGroup = keepOriginalGroup;
    this.keepOriginalEnable = keepOriginalEnable;
    this.customGroup = customGroup;
    this.isAddGroup = isAddGroup;
  }

  static idle<T>(): BaseImportUiState<T> {
    return new BaseImportUiState<T>(BaseImportUiState.IDLE, '', '', [], 0, false, false, false, null, false);
  }

  static loading<T>(): BaseImportUiState<T> {
    return new BaseImportUiState<T>(BaseImportUiState.LOADING, '', '', [], 0, false, false, false, null, false);
  }

  static error<T>(msg: string): BaseImportUiState<T> {
    return new BaseImportUiState<T>(BaseImportUiState.ERROR, msg, '', [], 0, false, false, false, null, false);
  }

  static success<T>(source: string, items: ImportItemWrapper<T>[], version: number = 0,
    keepOriginalName: boolean = false, keepOriginalGroup: boolean = false,
    keepOriginalEnable: boolean = false, customGroup: string | null = null,
    isAddGroup: boolean = false): BaseImportUiState<T> {
    return new BaseImportUiState<T>(BaseImportUiState.SUCCESS, '', source, items, version,
      keepOriginalName, keepOriginalGroup, keepOriginalEnable, customGroup, isAddGroup);
  }

  /** 上游 currentState.copy(items = newItems, version = version + 1) */
  copyWithItems(items: ImportItemWrapper<T>[], version: number): BaseImportUiState<T> {
    return new BaseImportUiState<T>(this.kind, this.msg, this.source, items, version,
      this.keepOriginalName, this.keepOriginalGroup, this.keepOriginalEnable, this.customGroup,
      this.isAddGroup);
  }
}
