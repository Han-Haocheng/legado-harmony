import { MainDestination } from './MainDestination';
import { PrefClickEvent } from './my/MyViewModel';

/**
 * 主界面状态。上游：ui/main/MainContract.kt 的 MainUiState。
 *
 * 只收录本波次真被消费的字段：浮底栏（useFloatingBottomBar / liquidGlass）、
 * 自定义图标（navIcon*）、深度个性化配色（deepPersonalizationActive 等）
 * 在 ArkTS 侧还没有对应实现，带过来就是死字段，等能力落地再补。
 */
export class MainUiState {
  destinations: MainDestination[] = [];
  defaultHomePage: string = 'bookshelf';
  showBottomView: boolean = true;
  /** auto / labeled / unlabeled，上游 labelVisibilityMode */
  labelVisibilityMode: string = 'auto';
  navExtended: boolean = false;
}

/** 上游 MainUiIntent：所有用户动作的唯一入口 */
export class MainUiIntent {
  kind: string = '';
}

/** 上游 MainUiIntent.SetNavigationRailExpanded */
export class SetNavigationRailExpandedIntent extends MainUiIntent {
  expanded: boolean = false;

  constructor(expanded: boolean) {
    super();
    this.kind = 'setNavigationRailExpanded';
    this.expanded = expanded;
  }
}

/** 上游 MainUiIntent.HandlePreferenceClick */
export class HandlePreferenceClickIntent extends MainUiIntent {
  event: PrefClickEvent | null = null;

  constructor(event: PrefClickEvent) {
    super();
    this.kind = 'handlePreferenceClick';
    this.event = event;
  }
}

/** 上游 MainEffect 的类别（Kotlin 里是 sealed interface 的 data class / data object） */
export enum MainEffectKind {
  NONE = 0,
  OPEN_URL = 1,
  COPY_URL = 2,
  START_ACTIVITY = 3,
  EXIT_APP = 4,
  NAVIGATE_TO_READ_RECORD = 5,
  NAVIGATE_TO_HIGHLIGHT_TAG_RULE = 6,
  NAVIGATE_TO_ABOUT = 7,
  TOGGLE_WEB_SERVICE = 8
}

/**
 * 上游 MainEffect：一次性副作用，由宿主（Attach 在 MainActivity 的收集处）执行。
 * ArkTS 没有 Flow，改成「由 onIntent 返回，宿主照着做」。
 */
export class MainEffect {
  kind: MainEffectKind = MainEffectKind.NONE;
  url: string = '';
  /** START_ACTIVITY 的上游 Class<*> 在鸿蒙侧没有等价物，改记 Activity 的类名 */
  destinationTag: string = '';

  static none(): MainEffect {
    return new MainEffect();
  }

  static openUrl(url: string): MainEffect {
    const effect: MainEffect = new MainEffect();
    effect.kind = MainEffectKind.OPEN_URL;
    effect.url = url;
    return effect;
  }

  static copyUrl(url: string): MainEffect {
    const effect: MainEffect = new MainEffect();
    effect.kind = MainEffectKind.COPY_URL;
    effect.url = url;
    return effect;
  }

  static startActivity(destinationTag: string): MainEffect {
    const effect: MainEffect = new MainEffect();
    effect.kind = MainEffectKind.START_ACTIVITY;
    effect.destinationTag = destinationTag;
    return effect;
  }

  static exitApp(): MainEffect {
    const effect: MainEffect = new MainEffect();
    effect.kind = MainEffectKind.EXIT_APP;
    return effect;
  }

  static of(kind: MainEffectKind): MainEffect {
    const effect: MainEffect = new MainEffect();
    effect.kind = kind;
    return effect;
  }
}
