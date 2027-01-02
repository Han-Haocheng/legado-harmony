/*
 * methods/AppMethods.ets —— app.bootstrap.status（第 18 号点）+ app.info（issue #571 批 1c，a 类可选）。
 *
 * app.bootstrap.status：只读 BusBootState；状态由 ArkTS 容器页在 AppConfigBootstrap.ready + AppModule.init 完成后写入。
 * Flutter 侧 boot 门：phase != 'ready' 时禁止调用别的能力。
 * app.info：bundleManager 实时读 versionName/versionCode/bundleName（同 `ui/main/routes/AboutRouteScreen.ets:56-67` 的读法；
 * 无库数据依赖，doc 标 a（可选））；上游依据 `constant/AppConst.kt:59-78`（appInfo 读 packageManager 版本）+
 * `ui/about/AboutScreen.kt:60`（默认参数取 `appInfo.versionName`）。
 * bundleName（#785-b / issue #789）：取 `bundleInfo.name`（SDK d.ts `bundleManager/BundleInfo.d.ts:35-45`：
 * `name` 即 app.json5 的 bundleName；同 `AboutRouteScreen.ets:61` `info.bundleName = bundleInfo.name`），不读 applicationInfo 也不硬编码。
 */

import { bundleManager } from '@kit.AbilityKit';
import { BusBootState } from '../BusBootState';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf } from '../BusSpec';

class AppBootstrapStatusHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    ok(BusBootState.current());
  }
}

class AppInfoHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    try {
      const bundleInfo: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const payload: BusMap = new Map<string, Object | null>();
      payload.set('versionName', bundleInfo.versionName);
      payload.set('versionCode', bundleInfo.versionCode);
      payload.set('bundleName', bundleInfo.name);
      ok(payload);
    } catch (error) {
      const caught: Object = error as Object;
      err(arktsCodeOf(caught), errorMessageOf(caught), null);
    }
  }
}

export function appMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'app.bootstrap.status', params: '', returns: 'object(phase,ready,detail)', handler: new AppBootstrapStatusHandler() },
    { name: 'app.info', params: '', returns: 'object(versionName,versionCode,bundleName)', handler: new AppInfoHandler() }
  ];
}
