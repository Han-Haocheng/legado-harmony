/**
 * 上游：app/src/main/java/io/legado/app/help/coroutine/CoroutineContainer.kt（15 行）
 *
 * 协程容器接口：add / addAll / remove / delete / clear。
 * 上游 `Coroutine<*>` 在 ArkTS 落成 `Coroutine<Object>`（泛型协变可赋值；与 CacheBookModel.ets
 * 对 Coroutine<*> 的处理同口径）；`internal` 接口在本端按导出接口落。
 */
import { Coroutine } from './Coroutine';

export interface CoroutineContainer {
  add(coroutine: Coroutine<Object>): boolean;

  addAll(coroutines: Coroutine<Object>[]): boolean;

  remove(coroutine: Coroutine<Object>): boolean;

  delete(coroutine: Coroutine<Object>): boolean;

  clear(): void;
}
