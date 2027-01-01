/**
 * 上游：app/src/main/java/io/legado/app/help/coroutine/CompositeCoroutine.kt（83 行）
 *
 * 组合协程容器：add / addAll / remove（remove 成功会 cancel）/ delete / clear（逐个 cancel）。
 *
 * ArkTS 映射：
 *  - `Coroutine<*>` → `Coroutine<Object>`（与 CoroutineContainer.ets 同口径）；
 *  - Kotlin 三个构造器（无参 / vararg / Iterable）→ 一个构造函数 `(coroutines: Coroutine<Object>[] | null = null)`；
 *  - `HashSet` → 数组（按引用判重）；`synchronized(this)` → 单线程事件循环下顺序执行（去锁，不改顺序）。
 */
import { Coroutine } from './Coroutine';
import type { CoroutineContainer } from './CoroutineContainer';

export class CompositeCoroutine implements CoroutineContainer {
  private resources: Coroutine<Object>[] | null = null;

  constructor(coroutines: Coroutine<Object>[] | null = null) {
    if (coroutines !== null) {
      const set: Coroutine<Object>[] = [];
      for (let i: number = 0; i < coroutines.length; i++) {
        if (set.indexOf(coroutines[i]) < 0) {
          set.push(coroutines[i]);
        }
      }
      this.resources = set;
    }
  }

  get size(): number {
    return this.resources === null ? 0 : this.resources.length;
  }

  get isEmpty(): boolean {
    return this.size === 0;
  }

  add(coroutine: Coroutine<Object>): boolean {
    if (this.resources === null) {
      this.resources = [];
    }
    if (this.resources.indexOf(coroutine) >= 0) {
      return false;
    }
    this.resources.push(coroutine);
    return true;
  }

  addAll(coroutines: Coroutine<Object>[]): boolean {
    if (this.resources === null) {
      this.resources = [];
    }
    for (let i: number = 0; i < coroutines.length; i++) {
      const coroutine: Coroutine<Object> = coroutines[i];
      if (this.resources.indexOf(coroutine) >= 0) {
        return false;
      }
      this.resources.push(coroutine);
    }
    return true;
  }

  remove(coroutine: Coroutine<Object>): boolean {
    if (this.delete(coroutine)) {
      coroutine.cancel();
      return true;
    }
    return false;
  }

  delete(coroutine: Coroutine<Object>): boolean {
    if (this.resources === null) {
      return false;
    }
    const index: number = this.resources.indexOf(coroutine);
    if (index < 0) {
      return false;
    }
    this.resources.splice(index, 1);
    return true;
  }

  clear(): void {
    const set: Coroutine<Object>[] | null = this.resources;
    this.resources = null;
    if (set !== null) {
      for (let i: number = 0; i < set.length; i++) {
        set[i].cancel();
      }
    }
  }
}
