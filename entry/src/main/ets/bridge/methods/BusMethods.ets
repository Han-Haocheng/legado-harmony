/*
 * methods/BusMethods.ets —— 内建方法 bus.ping / bus.capabilities + RPC 订阅点 bus.subscribe / bus.unsubscribe。
 *
 * 薄适配：只做类型转换与调用组装，业务逻辑在 AppEventBus / CapabilityBus 里。
 * capabilitiesProvider 由 CapabilityBus 注入（避免 CapabilityBus <-> BusMethods 循环 import）。
 */

import { BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn, paramStringArray } from '../BusSpec';
import { BusSubscriptions } from '../BusSubscriptions';

class BusPingHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const pong: BusMap = new Map<string, Object>();
    pong.set('pong', true);
    pong.set('ts', Date.now());
    ok(pong);
  }
}

class BusCapabilitiesHandler implements BusHandler {
  private readonly provider: () => Array<Map<string, Object>>;

  constructor(provider: () => Array<Map<string, Object>>) {
    this.provider = provider;
  }

  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    ok(this.provider());
  }
}

class BusSubscribeHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const topics: string[] = paramStringArray(params, 'topics');
    const accepted: string[] = BusSubscriptions.subscribe(topics);
    const payload: BusMap = new Map<string, Object>();
    payload.set('subscribed', accepted);
    payload.set('known', BusSubscriptions.knownTopics());
    ok(payload);
  }
}

class BusUnsubscribeHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const topics: string[] = paramStringArray(params, 'topics');
    const removed: string[] = BusSubscriptions.unsubscribe(topics);
    const payload: BusMap = new Map<string, Object>();
    payload.set('removed', removed);
    payload.set('subscribed', BusSubscriptions.subscribedTopics());
    ok(payload);
  }
}

export function busMethodSpecs(capabilitiesProvider: () => Array<Map<string, Object>>): BusMethodSpec[] {
  return [
    { name: 'bus.ping', params: '', returns: 'object(pong,ts)', handler: new BusPingHandler() },
    { name: 'bus.capabilities', params: '', returns: 'Capability[]', handler: new BusCapabilitiesHandler(capabilitiesProvider) },
    { name: 'bus.subscribe', params: 'topics:string[]', returns: 'object(subscribed,known)', handler: new BusSubscribeHandler() },
    { name: 'bus.unsubscribe', params: 'topics:string[]', returns: 'object(removed,subscribed)', handler: new BusUnsubscribeHandler() },
  ];
}
