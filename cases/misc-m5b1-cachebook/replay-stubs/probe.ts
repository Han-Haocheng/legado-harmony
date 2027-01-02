// 重放侧观测记录器：与 stubs/probe/Probe.kt 同语义（events 顺序与文本逐字一致）。
export const probe = {
  events: [] as string[],
};

export function record(text: string): void {
  probe.events.push(text);
}

export function flushEvents(): string[] {
  const out: string[] = probe.events.slice();
  probe.events.length = 0;
  return out;
}

export function resetProbe(): void {
  probe.events.length = 0;
}
