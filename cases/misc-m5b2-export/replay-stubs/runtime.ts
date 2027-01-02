// 重放端观测记录器（与 Kotlin probe.Probe 同名事件口径）。
export let events: string[] = [];

export function record(text: string): void {
  events.push(text);
}

export function flushEvents(): string[] {
  const out: string[] = events;
  events = [];
  return out;
}

export function esc(text: string): string {
  return text.split('\n').join('\\n');
}
