/*
 * BusChannels.ets —— 两条官方通道的宿主接线（issue #511 B0）。
 *
 * 单 MethodChannel('legado/bus')：只有 method='call'，argument = call 信封，回包 = ok/err 信封。
 * 单 EventChannel('legado/bus/events')：一个 EventSink 承载全部 topic（见 BusSubscriptions）。
 * EntryAbility 只留一行 BusChannels.attach(engine)，通道细节全在这里。
 */

import { EventChannel, EventSink, FlutterEngine, MethodCall, MethodChannel, MethodResult,
  StreamHandler } from '@ohos/flutter_ohos';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { asBusMap, buildErrEnvelope, buildOkEnvelope, BUS_BAD_ENVELOPE_CODE, BUS_KIND_CALL, BusMap,
  paramInt, paramString } from './BusSpec';
import { CapabilityBus } from './CapabilityBus';
import { BusSubscriptions } from './BusSubscriptions';
import { BusStateEvents } from './BusStateEvents';

const DOMAIN: number = 0x0000;
const TAG: string = 'LegadoBus';

export class BusChannels {
  static readonly CHANNEL_NAME: string = 'legado/bus';
  static readonly EVENT_CHANNEL_NAME: string = 'legado/bus/events';
  private static methodChannel: MethodChannel | null = null;
  private static eventChannel: EventChannel | null = null;

  /** EntryAbility.configureFlutterEngine 里唯一一行 */
  static attach(engine: FlutterEngine): void {
    if (BusChannels.methodChannel !== null) {
      hilog.info(DOMAIN, TAG, 'bus already attached');
      return;
    }
    CapabilityBus.installDefaultRegistry();
    // 长会话状态 topic（readaloud.state，批 4c）在挂通道时接上会话真源；幂等。
    BusStateEvents.ensureAttached();
    const messenger = engine.getDartExecutor().getBinaryMessenger();
    const methodChannel: MethodChannel = new MethodChannel(messenger, BusChannels.CHANNEL_NAME);
    methodChannel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        BusChannels.onCall(call, result);
      }
    });
    const streamHandler: StreamHandler = {
      onListen: (args: Object, events: EventSink): void => {
        BusSubscriptions.attachSink(events);
      },
      onCancel: (args: Object): void => {
        BusSubscriptions.detachSink();
      }
    };
    const eventChannel: EventChannel = new EventChannel(messenger, BusChannels.EVENT_CHANNEL_NAME);
    eventChannel.setStreamHandler(streamHandler);
    BusChannels.methodChannel = methodChannel;
    BusChannels.eventChannel = eventChannel;
    hilog.info(DOMAIN, TAG, 'bus attached (%{public}d capabilities)', CapabilityBus.count());
  }

  private static onCall(call: MethodCall, result: MethodResult): void {
    if (call.method !== BUS_KIND_CALL) {
      result.notImplemented();
      return;
    }
    const envelope: BusMap | null = asBusMap(call.args);
    if (envelope === null) {
      result.error(BUS_BAD_ENVELOPE_CODE, 'argument 不是 Map 信封', null);
      return;
    }
    const id: number = paramInt(envelope, 'id') ?? 0;
    const method: string = paramString(envelope, 'method') ?? '';
    const params: BusMap = asBusMap(envelope.get('params')) ?? new Map<string, Object | null>();
    CapabilityBus.invoke(method, params,
      (payload: Object | null): void => {
        result.success(buildOkEnvelope(id, payload));
      },
      (arktsCode: string, message: string, details: Object | null): void => {
        result.success(buildErrEnvelope(id, arktsCode, message, details));
      });
  }
}
