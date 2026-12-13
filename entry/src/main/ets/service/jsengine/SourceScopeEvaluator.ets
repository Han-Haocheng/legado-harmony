/**
 * SourceScopeEvaluator — A2-A3（Goal #183）source-scope evalJS 的设备面执行器。
 *
 * 上游对照（@ 2e2c63c）：
 *  - BaseSource.evalJS L333-343：bindings 组装 + getShareScope() + Rhino eval；
 *  - SharedJsScope L36-88：scope 键 md5(jsLib)；jsLib JSON → 逐值 eval 进 scope（URL 值 → 下载 +
 *    ACache(shareJs) 缓存）；jsLib 文本 → eval(jsLib)；scope.preventExtensions()。
 *
 * 本端形态：JsEngineClient.evalSync 到**常驻 runtime 全局**（共享 scope 语义 = 全局复用）；
 * jsLib JSON 逐值 eval 进全局 + importedScopes 去重。缺口（README §3）：
 *  1. per-jsLib scope 隔离（上游每 jsLib 独立 scope + preventExtensions）→ 本端全局共享；
 *  2. jsLib URL 值下载 + shareJs ACache 缓存（网络依赖）→ 值按 URL 判定后跳过；
 *  3. bindings source=实体引用（上游注入 this）→ prelude java.getSource 走 E 类接线批次。
 */
import { JsEngineClient } from './JsEngineClient';
import { JsRuleEval } from './JsRuleEval';
import { JsWorkerReply, JS_DEFAULT_TIMEOUT_MS } from './JsEngineProtocol';
import { bindingsJson, isJsonObjectText, sourceScopeKey } from './SourceScopeBindings';
import { JsEvalError, JsTimeoutError } from './JsEngineError';

export class SourceScopeEvaluator {
  private static importedScopes: Set<string> = new Set<string>();

  /**
   * 上游 BaseSource.evalJS 的宿主面等价：bindings 组装（SourceScopeBindings）+ 常驻 runtime 求值。
   * 返回 JS 结果的 ArkTS 等价物（上游 Any?）。
   */
  static evalSourceJs(jsLib: string | null, baseUrl: string, infoMapJson: string | null, jsStr: string,
    extraJson: string | null = null): Object | null {
    SourceScopeEvaluator.ensureScope(jsLib);
    const reply: JsWorkerReply = JsEngineClient.shared().evalSync(jsStr,
      bindingsJson(baseUrl, infoMapJson, extraJson), JS_DEFAULT_TIMEOUT_MS, '<source-scope>');
    if (!reply.ok) {
      if (reply.interrupted) {
        throw new JsTimeoutError(JS_DEFAULT_TIMEOUT_MS, reply.overrunMs);
      }
      throw new JsEvalError(reply.errorName, reply.errorMessage, reply.errorStack);
    }
    return JsRuleEval.fromJsValue(reply);
  }

  /** 上游 SharedJsScope.getScope 的导入语义：jsLib JSON 逐值 eval / 文本整段 eval（一次性去重）。 */
  private static ensureScope(jsLib: string | null): void {
    if (jsLib === null || jsLib.trim().length === 0) {
      return;
    }
    const key: string | null = sourceScopeKey(jsLib);
    if (key === null || SourceScopeEvaluator.importedScopes.has(key)) {
      return;
    }
    if (isJsonObjectText(jsLib)) {
      const jsMap: Record<string, Object> = JSON.parse(jsLib) as Record<string, Object>;
      const keys: string[] = Object.keys(jsMap);
      for (const k of keys) {
        const js: Object | null = jsMap[k];
        if (js === null || js === undefined) {
          continue;
        }
        SourceScopeEvaluator.evalImport(String(js));
      }
    } else {
      SourceScopeEvaluator.evalImport(jsLib);
    }
    SourceScopeEvaluator.importedScopes.add(key);
  }

  private static evalImport(js: string): void {
    const reply: JsWorkerReply = JsEngineClient.shared().evalSync(js, '{}', JS_DEFAULT_TIMEOUT_MS, '<js-lib>');
    void reply;
  }
}
