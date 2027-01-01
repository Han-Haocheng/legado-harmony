/**
 * 系统时间/电量广播接收器（逻辑层 B 档）。上游：
 * app/src/main/java/io/legado/app/receiver/TimeBatteryReceiver.kt（30 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：filter = IntentFilter().addAction(ACTION_TIME_TICK).addAction(ACTION_BATTERY_CHANGED)；
 * onReceive：ACTION_TIME_TICK → postEvent(EventBus.TIME_CHANGED, "")；
 * ACTION_BATTERY_CHANGED → getIntExtra(EXTRA_LEVEL, -1) → postEvent(EventBus.BATTERY_CHANGED, level)；
 * 其他 action 不投递。
 *
 * 平台替身（B 档，登记 docs/known-deviations.md「其余逻辑根批 M-3（issue #734）」）：
 *  - android.content.BroadcastReceiver/IntentFilter/Intent、android.os.BatteryManager → 本文件
 *    TimeBatteryReceiver/TimeBatteryIntentFilter/TimeBatteryIntent/EXTRA_LEVEL；动作名与 extras 键沿用
 *    上游字面量（'android.intent.action.TIME_TICK' / 'android.intent.action.BATTERY_CHANGED' / 'level'）。
 *  - postEvent → AppEventBus.post（TimeChangedEvent / BatteryChangedEvent，payload 与上游同值；
 *    同步投递，线程/生命周期差异见 utils/AppEventBus.ets 平台替身条目）。
 *  - 可证范围：filter 动作序列；两种广播的 EventBus 事件类型与 payload（含缺省 -1）；未知 action 不投递。
 *    失效范围：本批未订阅鸿蒙公共事件（usual.event.TIME_TICK / usual.event.BATTERY_CHANGED，电量键
 *    Harmony 为 soc 非 level），无真实系统广播到 onReceive 的接线；产品暂无 TimeBatteryReceiver 调用点。
 */
import { AppEventBus, BatteryChangedEvent, TimeChangedEvent } from '../utils/AppEventBus';

/** 上游 Intent.ACTION_TIME_TICK */
export const TIME_TICK_ACTION: string = 'android.intent.action.TIME_TICK';
/** 上游 Intent.ACTION_BATTERY_CHANGED */
export const BATTERY_CHANGED_ACTION: string = 'android.intent.action.BATTERY_CHANGED';
/** 上游 BatteryManager.EXTRA_LEVEL */
export const EXTRA_LEVEL: string = 'level';

/** 上游 IntentFilter 的最小承载（addAction 追加动作）。 */
export class TimeBatteryIntentFilter {
  readonly actions: string[] = [];

  addAction(action: string): TimeBatteryIntentFilter {
    this.actions.push(action);
    return this;
  }
}

/** 上游 android.content.Intent 的最小承载（action + int extras）。 */
export class TimeBatteryIntent {
  readonly action: string;
  private readonly extras: Map<string, number>;

  constructor(action: string, extras?: Map<string, number>) {
    this.action = action;
    this.extras = extras !== undefined ? extras : new Map<string, number>();
  }

  getIntExtra(name: string, defaultValue: number): number {
    const value: number | undefined = this.extras.get(name);
    return value !== undefined ? value : defaultValue;
  }
}

/** 上游 android.content.Context 的最小承载（onReceive 参数，本接收器不读其成员）。 */
export class TimeBatteryContext {
  readonly packageName: string;

  constructor(packageName: string = '') {
    this.packageName = packageName;
  }
}

export class TimeBatteryReceiver {
  readonly filter: TimeBatteryIntentFilter = new TimeBatteryIntentFilter()
    .addAction(TIME_TICK_ACTION)
    .addAction(BATTERY_CHANGED_ACTION);

  onReceive(context: TimeBatteryContext, intent: TimeBatteryIntent): void {
    if (intent.action === TIME_TICK_ACTION) {
      AppEventBus.post(new TimeChangedEvent(''));
    } else if (intent.action === BATTERY_CHANGED_ACTION) {
      const level: number = intent.getIntExtra(EXTRA_LEVEL, -1);
      AppEventBus.post(new BatteryChangedEvent(level));
    }
  }
}
