// cases/help-h6-update/src/scenarios.ts —— 重放（help 批 H6：AppReleaseInfo / AppUpdate / AppUpdateGitHub）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts，
// 边界（@ohos.deviceInfo、AppConst、SettingsGateways、Coroutine、OkHttpUtils/HttpHelper）为同形替身。
import * as nodefs from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const DL = await import(join(ETS, 'help/update/AppReleaseInfo.ts'));
const UA = await import(join(ETS, 'help/update/AppUpdate.ts'));
const UG = await import(join(ETS, 'help/update/AppUpdateGitHub.ts'));
const AC = await import(join(ETS, 'constant/AppConst.ts'));
const CR = await import(join(ETS, 'help/coroutine/Coroutine.ts'));
const SG = await import(join(ETS, 'help/config/settings/SettingsGateways.ts'));
const HT = await import(join(ETS, 'help/http/OkHttpUtils.ts'));

const variantName = (v: any): string => {
  for (const k of Object.keys(DL.AppVariant)) { if (DL.AppVariant[k] === v) return k; }
  return String(v);
};
const infoRow = (info: any): string => info.tagName + '|' + info.updateLog + '|' + info.downloadUrl + '|' + info.fileName;
const errMsg = (e: any): string => String(e.name) + ':' + String(e.message);

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}
function mkdirp(path: string): void { nodefs.mkdirSync(path, { recursive: true }); }

// 场景侧脚本化 HTTP（与 golden 侧 HttpStubState 同形）
const httpState = HT.__httpState;
const assetJson = (name: string, valid: boolean = true, createdAt: string = '2024-01-01T00:00:00Z'): string => {
  const ct = valid ? 'application/vnd.android.package-archive' : 'application/octet-stream';
  const st = valid ? 'uploaded' : 'pending';
  return JSON.stringify({ browser_download_url: 'https://dl/' + name, content_type: ct, created_at: createdAt,
    download_count: 7, id: 1, name, state: st, url: 'https://asset/' + name });
};
const releaseJson = (tag: string, pre: boolean, createdAt: string, body: string | null, assets: string[] | null): string => {
  const parts: string[] = [];
  parts.push('{"tag_name":' + JSON.stringify(tag) + ',"prerelease":' + (pre ? 'true' : 'false'));
  parts.push(',"name":' + JSON.stringify('n-' + tag) + ',"created_at":' + JSON.stringify(createdAt) + ',"body":');
  parts.push(body === null ? 'null' : JSON.stringify(body));
  parts.push(',"assets":');
  parts.push(assets === null ? 'null' : '[' + assets.join(',') + ']');
  parts.push('}');
  return parts.join('');
};
const reply = (code: number, body: string, headers: [string, string][] = []): any => ({ code, headers, body });
const reset = (): void => {
  httpState.queue.length = 0;
  httpState.requests.length = 0;
  httpState.failWith = null;
  SG.__otherSettings.updateToVariant = 'official_version';
  SG.__otherSettings.updateEndpoint = 'auto';
  AC.__appConstState.appInfo = { versionCode: 1, versionName: '1.0.0', appVariant: DL.AppVariant.OFFICIAL };
};
const urls = (): string => httpState.requests.map((r: any): string => r.url).join(',');
const hdrNames = (index: number): string => httpState.requests[index].headers.map((p: string[]): string => p[0]).sort().join('+');
async function runCheck(): Promise<string> {
  try { const info = await UG.AppUpdateGitHub.checkNow(); return 'ok:' + infoRow(info); }
  catch (e) { return 'err:' + errMsg(e); }
}
async function runCheckClass(): Promise<string> {
  try { const info = await UG.AppUpdateGitHub.checkNow(); return 'ok:' + info.tagName; }
  catch (e: any) {
    const text: string = String(e.message ?? '');
    const norm: string = text.startsWith('解析失败 ') ? '解析失败 ' : 'other:' + String(e.name) + ':' + text;
    return 'err:' + norm;
  }
}
const mkHeaders = (pairs: [string, string][]): any => ({
  get(name: string): string | null {
    const lower: string = name.toLowerCase();
    let found: string | null = null;
    for (const p of pairs) { if (p[0].toLowerCase() === lower) found = p[1]; }
    return found;
  },
});
function mkAsset(pkg: string, name: string, ct: string = pkg, state: string = 'uploaded'): any {
  return new DL.Asset('u', ct, '2024-01-01T00:00:00Z', 0, 1, name, state, 'a');
}

async function main(): Promise<void> {
  try {
    // s01 AppVariant / AppProduct 成员序与当前构建
    {
      const variantKeys: string[] = Object.keys(DL.AppVariant);
      rec('s01_variant_product', 'variants=' + variantKeys.map((k: string): string => k + '=' + DL.AppVariant[k]).join(','));
      rec('s01_variant_product', 'products=' + DL.AppProduct.entries.map((p: any): string => p.name + ':' + p.tag).join(','));
      rec('s01_variant_product', 'current=' + DL.AppProduct.current.name);
    }

    // s02 Asset 字段/isValid 与手写 JSON 解析（含缺字段）
    {
      const pkg = 'application/vnd.android.package-archive';
      const a0 = new DL.Asset('https://dl/a.apk', pkg, '2024-01-01T00:00:00Z', 3, 9, 'a.apk', 'uploaded', 'https://asset/a');
      rec('s02_asset_fields', 'valid=' + a0.isValid);
      rec('s02_asset_fields', 'fields=' + [a0.apkUrl, a0.contentType, a0.createdAt, String(a0.downloadCount), String(a0.id), a0.name, a0.state, a0.url].join('|'));
      const badCt = new DL.Asset('u', 'application/octet-stream', '2024-01-01T00:00:00Z', 0, 1, 'b.apk', 'uploaded', 'au');
      const badState = new DL.Asset('u', pkg, '2024-01-01T00:00:00Z', 0, 1, 'c.apk', 'pending', 'au');
      const bothBad = new DL.Asset('u', 'x', '2024-01-01T00:00:00Z', 0, 1, 'd.apk', 'pending', 'au');
      rec('s02_asset_fields', 'validFlags=' + badCt.isValid + '|' + badState.isValid + '|' + bothBad.isValid);
      const parsed = DL.Asset.fromJsonObject(JSON.parse(assetJson('p.apk', true, '2024-02-03T04:05:06Z')));
      rec('s02_asset_fields', 'parsed=' + [parsed.apkUrl, parsed.contentType, parsed.createdAt, String(parsed.downloadCount), String(parsed.id), parsed.name, parsed.state, parsed.url, String(parsed.isValid)].join('|'));
      const missing = DL.Asset.fromJsonObject(JSON.parse('{"name":"m.apk"}'));
      rec('s02_asset_fields', 'missing=' + [missing.apkUrl, missing.contentType, missing.createdAt, String(missing.downloadCount), String(missing.id), missing.name, missing.state, missing.url, String(missing.isValid)].join('|'));
    }

    // s03 selectCompatibleAssets：ABI 优先级 + 合法性过滤
    {
      const pkg = 'application/vnd.android.package-archive';
      const bad = 'application/octet-stream';
      const mk = (name: string, ct: string = pkg, state: string = 'uploaded'): any => mkAsset(pkg, name, ct, state);
      const assets = [
        mk('app-arm64-v8a.apk'),
        mk('app-armeabi-v7a.apk'),
        mk('app-x86_64.apk'),
        mk('app-x86.apk'),
        mk('app-armeabi.apk'),
        mk('app-universal.apk'),
        mk('app-arm64-v8a-bad.apk', bad),
        mk('APP-ARM64-V8A.apk')
      ];
      const combos: string[][] = [
        ['arm64-v8a'],
        ['arm64-v8a', 'armeabi-v7a'],
        ['armeabi-v7a', 'arm64-v8a'],
        ['x86_64'],
        ['x86'],
        ['armeabi', 'armeabi-v7a'],
        ['mips']
      ];
      combos.forEach((abis: string[]): void => {
        rec('s03_select_abi', abis.join('+') + '=' + DL.selectCompatibleAssets(assets, abis).map((x: any): string => x.name).join(','));
      });
    }

    // s04 产品标记过滤（core/comic/无标记/旧包）
    {
      const pkg = 'application/vnd.android.package-archive';
      const mk = (name: string): any => mkAsset(pkg, name);
      const tagged = [mk('app-1.0-core-arm64-v8a.apk'), mk('app-1.0-comic-arm64-v8a.apk'), mk('app-1.0-arm64-v8a.apk')];
      const abis = ['arm64-v8a'];
      rec('s04_product_filter', 'core=' + DL.selectCompatibleAssets(tagged, abis, DL.AppProduct.CORE).map((x: any): string => x.name).join(','));
      rec('s04_product_filter', 'comic=' + DL.selectCompatibleAssets(tagged, abis, DL.AppProduct.COMIC).map((x: any): string => x.name).join(','));
      rec('s04_product_filter', 'null=' + DL.selectCompatibleAssets(tagged, abis, null).map((x: any): string => x.name).join(','));
      const old = [mk('app-0.9-arm64-v8a.apk')];
      rec('s04_product_filter', 'old=' + DL.selectCompatibleAssets(old, abis, DL.AppProduct.CORE).map((x: any): string => x.name).join(','));
      const mix = [mk('app-1.0-comic-arm64-v8a.apk'), mk('app-1.0-CORE-arm64-v8a.apk'), mk('app-1.0-extra-arm64-v8a.apk')];
      rec('s04_product_filter', 'upper=' + DL.selectCompatibleAssets(mix, abis, DL.AppProduct.CORE).map((x: any): string => x.name).join(','));
      const noTag = [mk('app-1.0-extra-arm64-v8a.apk')];
      rec('s04_product_filter', 'noTagComic=' + DL.selectCompatibleAssets(noTag, abis, DL.AppProduct.COMIC).map((x: any): string => x.name).join(','));
    }

    // s05 gitReleaseToAppReleaseInfo（JSON → AppReleaseInfo）
    {
      const json = releaseJson('v2.1.0', false, '2024-05-06T07:08:09Z', 'note body',
        [assetJson('app-2.1.0-core-arm64-v8a.apk'), assetJson('app-2.1.0-core-armeabi-v7a.apk')]);
      const release = DL.GithubRelease.fromJsonOrNull(json);
      const infos = release.gitReleaseToAppReleaseInfo(['arm64-v8a'], DL.AppProduct.CORE);
      rec('s05_release_to_info', 'count=' + infos.length);
      const info = infos[0];
      rec('s05_release_to_info', 'info=' + [variantName(info.appVariant), String(info.createdAt), info.note, info.name, info.downloadUrl, info.assetUrl, info.versionName].join('|'));
      const betaJson = releaseJson('v2.2.0-beta', true, '2024-06-01T00:00:00Z', null, [assetJson('app-2.2.0-beta-arm64-v8a.apk')]);
      const beta = DL.GithubRelease.fromJsonOrNull(betaJson);
      const betaInfos = beta.gitReleaseToAppReleaseInfo();
      rec('s05_release_to_info', 'betaCount=' + betaInfos.length);
      rec('s05_release_to_info', 'beta=' + [variantName(betaInfos[0].appVariant), String(betaInfos[0].createdAt), betaInfos[0].note, betaInfos[0].name, betaInfos[0].versionName].join('|'));
      const noAbi = release.gitReleaseToAppReleaseInfo(['mips'], DL.AppProduct.CORE);
      rec('s05_release_to_info', 'noAbi=' + noAbi.length);
      const allAbis = release.gitReleaseToAppReleaseInfo(['arm64-v8a', 'armeabi-v7a'], DL.AppProduct.CORE);
      rec('s05_release_to_info', 'allAbis=' + allAbis.length);
    }

    // s06 无资产 / 空资产
    {
      const nullAssets = new DL.GithubRelease(null, null, false, 'v1.0.0', null, null);
      let e1 = 'NO_THROW';
      try { nullAssets.gitReleaseToAppReleaseInfo(['arm64-v8a'], DL.AppProduct.CORE); } catch (e) { e1 = errMsg(e); }
      rec('s06_release_no_assets', 'nullAssets=' + e1);
      const emptyAssets = new DL.GithubRelease([], null, false, 'v1.0.0', null, null);
      rec('s06_release_no_assets', 'emptyAssets=' + emptyAssets.gitReleaseToAppReleaseInfo(['arm64-v8a'], DL.AppProduct.CORE).length);
    }

    // s07 assetToAppReleaseInfo：Instant 解析与 variant 分流
    {
      const mk = (createdAt: string): any => new DL.Asset('https://dl/a.apk', 'ct', createdAt, 0, 1, 'a.apk', 'uploaded', 'https://api/a');
      const base = mk('2024-01-02T03:04:05Z').assetToAppReleaseInfo(false, 'n', 'v1');
      rec('s07_instant', 'utc=' + base.createdAt);
      rec('s07_instant', 'fields=' + [variantName(base.appVariant), base.note, base.name, base.downloadUrl, base.assetUrl, base.versionName].join('|'));
      rec('s07_instant', 'frac=' + mk('2024-01-02T03:04:05.123Z').assetToAppReleaseInfo(false, 'n', 'v1').createdAt);
      rec('s07_instant', 'offset=' + mk('2024-01-02T03:04:05+08:00').assetToAppReleaseInfo(false, 'n', 'v1').createdAt);
      rec('s07_instant', 'betaVariant=' + variantName(mk('2024-01-02T03:04:05Z').assetToAppReleaseInfo(true, 'n', 'v1').appVariant));
      let bad = 'NO_THROW';
      try { mk('2024-01-02 03:04:05').assetToAppReleaseInfo(false, 'n', 'v1'); } catch (e) { bad = 'THROW'; }
      rec('s07_instant', 'invalid=' + bad);
    }

    // s08 SemVer / versionCompare 矩阵
    {
      const pairs: string[][] = [
        ['1.2.3', '1.2.3'],
        ['1.2.3', '1.2.4'],
        ['1.10.0', '1.9.9'],
        ['2.0.0', '1.9.9'],
        ['1.2.3-beta', '1.2.3'],
        ['1.2.3', '1.2.3-beta'],
        ['1.2.3-alpha', '1.2.3-beta'],
        ['1.2.3-alpha.1', '1.2.3-alpha.2'],
        ['1.2.3-alpha.1', '1.2.3-alpha'],
        ['1.2.3-alpha.beta', '1.2.3-alpha.2'],
        ['v1.2.3', '1.2.3'],
        ['1.2.3_beta', '1.2.3'],
        ['1.2.3-rc_1', '1.2.3-rc_1']
      ];
      pairs.forEach((p: string[]): void => {
        rec('s08_version_compare', p[0] + ' vs ' + p[1] + '=' + UG.AppUpdateGitHub.versionCompare(p[0], p[1]));
      });
      let err = '';
      try { UG.AppUpdateGitHub.versionCompare('abc', '1.2.3'); } catch (e: any) { err = 'THROW:' + String(e.message ?? ''); }
      rec('s08_version_compare', 'invalid=' + err);
    }

    // s09 githubApiException 文案
    {
      const zone = (name: string): number => name === 'UTC' ? 0 : 480;
      const msg = (code: number, headers: any, body: string, zoneName: string): string =>
        String(UG.githubApiException(code, headers, body, zone(zoneName)).message ?? '');
      rec('s09_github_api_exception', 'retryAfter=' + msg(403, mkHeaders([['Retry-After', '30']]), '', 'UTC'));
      rec('s09_github_api_exception', 'rateLimitUtc=' + msg(429, mkHeaders([['Retry-After', 'abc'], ['X-RateLimit-Remaining', '0'], ['X-RateLimit-Reset', '1700000000']]), '', 'UTC'));
      rec('s09_github_api_exception', 'rateLimitShanghai=' + msg(403, mkHeaders([['X-RateLimit-Remaining', '0'], ['X-RateLimit-Reset', '1700000000']]), '', 'Asia/Shanghai'));
      rec('s09_github_api_exception', 'rateLimitNoReset=' + msg(403, mkHeaders([['X-RateLimit-Remaining', '0']]), '', 'UTC'));
      rec('s09_github_api_exception', 'forbiddenOther=' + msg(403, mkHeaders([['X-RateLimit-Remaining', '5']]), '', 'UTC'));
      rec('s09_github_api_exception', 'notFoundDetail=' + msg(404, mkHeaders([]), '{"message":"Not Found"}', 'UTC'));
      rec('s09_github_api_exception', 'badJson=' + msg(500, mkHeaders([]), '{broken', 'UTC'));
      rec('s09_github_api_exception', 'blankDetail=' + msg(500, mkHeaders([]), '{"message":"  "}', 'UTC'));
      rec('s09_github_api_exception', 'noBody=' + msg(500, mkHeaders([]), '', 'UTC'));
      rec('s09_github_api_exception', 'retryAfterNegative=' + msg(429, mkHeaders([['Retry-After', '-5']]), '', 'UTC'));
      const e = UG.githubApiException(404, mkHeaders([]), '{}', 0);
      rec('s09_github_api_exception', 'exceptionName=' + String(e.name));
      const headers = mkHeaders([['Retry-After', '30']]);
      rec('s09_github_api_exception', 'headersGet=' + String(headers.get('Retry-After')) + '|' + String(headers.get('retry-after')) + '|' + String(headers.get('missing')));
    }

    // s10 更新渠道/变体路由
    {
      reset();
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-01-01T00:00:00Z', 'official note', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      rec('s10_variant_routing', 'official=' + await runCheck());
      rec('s10_variant_routing', 'official.urls=' + urls());
      rec('s10_variant_routing', 'official.headers=' + hdrNames(0));
      reset();
      SG.__otherSettings.updateToVariant = 'beta_release_version';
      httpState.queue.push(reply(200, releaseJson('v2.1.0-beta', true, '2024-02-01T00:00:00Z', 'beta note', [assetJson('app-2.1.0-beta-core-arm64-v8a.apk')])));
      rec('s10_variant_routing', 'beta=' + await runCheck());
      rec('s10_variant_routing', 'beta.urls=' + urls());
      reset();
      SG.__otherSettings.updateToVariant = 'all_version';
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-01-01T00:00:00Z', 'o', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      httpState.queue.push(reply(200, releaseJson('v3.0.0-beta', true, '2024-02-01T00:00:00Z', 'b', [assetJson('app-3.0.0-beta-core-arm64-v8a.apk', true, '2024-02-01T00:00:00Z')])));
      rec('s10_variant_routing', 'all=' + await runCheck());
      rec('s10_variant_routing', 'all.urls=' + urls());
      reset();
      SG.__otherSettings.updateToVariant = 'weird';
      AC.__appConstState.appInfo = { versionCode: 1, versionName: '1.0.0', appVariant: DL.AppVariant.BETA_RELEASE };
      httpState.queue.push(reply(200, releaseJson('v2.2.0-beta', true, '2024-03-01T00:00:00Z', 'b2', [assetJson('app-2.2.0-beta-core-arm64-v8a.apk')])));
      rec('s10_variant_routing', 'fallback=' + await runCheck());
      rec('s10_variant_routing', 'fallback.urls=' + urls());
    }

    // s11 清单选择：预发布不匹配/镜像/IO 回落/无效资产/非 2xx/已是最新/非法版本
    {
      reset();
      httpState.queue.push(reply(200, releaseJson('v2.0.0-beta', true, '2024-01-01T00:00:00Z', 'mismatch', [assetJson('app-2.0.0-beta-core-arm64-v8a.apk')])));
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-02-01T00:00:00Z', 'mirror note', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      rec('s11_manifest_selection', 'mirror=' + await runCheck());
      rec('s11_manifest_selection', 'mirror.urls=' + urls());
      reset();
      httpState.failWith = Object.assign(new Error('net down'), { name: 'IOException' });
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-07-01T00:00:00Z', 'mirror after io', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      rec('s11_manifest_selection', 'ioThenMirror=' + await runCheck());
      rec('s11_manifest_selection', 'ioThenMirror.urls=' + urls());
      reset();
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-01-01T00:00:00Z', 'bad asset', [assetJson('app-2.0.0-core-arm64-v8a.apk', false)])));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-03-01T00:00:00Z', 'api note', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      rec('s11_manifest_selection', 'fallbackApi=' + await runCheck());
      rec('s11_manifest_selection', 'fallbackApi.urls=' + urls());
      rec('s11_manifest_selection', 'fallbackApi.headers=' + hdrNames(2));
      reset();
      httpState.queue.push(reply(500, '{}'));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-04-01T00:00:00Z', 'api note 2', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      rec('s11_manifest_selection', 'non2xx=' + await runCheck());
      rec('s11_manifest_selection', 'non2xx.urls=' + urls());
      reset();
      AC.__appConstState.appInfo = { versionCode: 1, versionName: '2.0.0', appVariant: DL.AppVariant.OFFICIAL };
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-01-01T00:00:00Z', 'same', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      rec('s11_manifest_selection', 'upToDate=' + await runCheck());
      reset();
      httpState.queue.push(reply(200, releaseJson('nightly', false, '2024-01-01T00:00:00Z', 'nightly', [assetJson('app-nightly-core-arm64-v8a.apk')])));
      rec('s11_manifest_selection', 'invalidVersion=' + await runCheck());
    }

    // s12 API 回落：beta 列表过滤 / ALL 合并去重 / 解析失败前缀 / 403 / 空 body
    {
      const betaList = '[' + releaseJson('v2.2.0-beta', true, '2024-02-01T00:00:00Z', 'b', [assetJson('app-2.2.0-beta-core-arm64-v8a.apk')]) + ',' +
        releaseJson('v2.0.0', false, '2024-01-01T00:00:00Z', 'o', [assetJson('app-2.0.0-core-arm64-v8a.apk')]) + ']';
      reset();
      SG.__otherSettings.updateToVariant = 'beta_release_version';
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, betaList));
      rec('s12_api_variants', 'betaList=' + await runCheck());
      rec('s12_api_variants', 'betaList.urls=' + urls());
      rec('s12_api_variants', 'betaList.apiHeaders=' + hdrNames(2));
      reset();
      SG.__otherSettings.updateToVariant = 'all_version';
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, betaList));
      httpState.queue.push(reply(200, releaseJson('v3.0.0', false, '2024-05-01T00:00:00Z', 'latest official', [assetJson('app-3.0.0-core-arm64-v8a.apk')])));
      rec('s12_api_variants', 'allApi=' + await runCheck());
      rec('s12_api_variants', 'allApi.urls=' + urls());
      reset();
      SG.__otherSettings.updateToVariant = 'all_version';
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, betaList));
      httpState.queue.push(reply(200, '{broken'));
      rec('s12_api_variants', 'allApiBadLatest=' + await runCheckClass());
      reset();
      SG.__otherSettings.updateToVariant = 'beta_release_version';
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, 'not-json'));
      rec('s12_api_variants', 'betaBadList=' + await runCheckClass());
      reset();
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, '{broken'));
      rec('s12_api_variants', 'officialBadLatest=' + await runCheckClass());
      reset();
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(403, '{"message":"rate"}', [['Retry-After', '10']]));
      rec('s12_api_variants', 'api403=' + await runCheck());
      reset();
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, '   '));
      rec('s12_api_variants', 'apiBlank=' + await runCheck());
    }

    // s13 getReleaseByTag：清单反查（beta 优先/镜像包装/API 兜底/404/无资产）
    {
      reset();
      const tag = 'v2.0.0-beta';
      const rel = releaseJson(tag, true, '2024-02-01T00:00:00Z', 'tag note', [assetJson('app-2.0.0-beta-core-arm64-v8a.apk')]);
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, rel));
      const info1 = await UG.AppUpdateGitHub.getReleaseByTag(tag);
      rec('s13_get_release_by_tag', 'beta=' + (info1 === null ? 'null' : infoRow(info1)));
      rec('s13_get_release_by_tag', 'beta.urls=' + urls());
      reset();
      const tag2 = 'v2.0.0';
      httpState.queue.push(reply(200, releaseJson(tag2, false, '2024-01-01T00:00:00Z', 'stable note', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      const info2 = await UG.AppUpdateGitHub.getReleaseByTag(tag2);
      rec('s13_get_release_by_tag', 'stable=' + (info2 === null ? 'null' : infoRow(info2)));
      rec('s13_get_release_by_tag', 'stable.urls=' + urls());
      reset();
      SG.__otherSettings.updateEndpoint = 'github';
      const tag3 = 'v9.9.9';
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, releaseJson(tag3, false, '2024-06-01T00:00:00Z', 'api tag', [assetJson('app-9.9.9-core-arm64-v8a.apk')])));
      const info3 = await UG.AppUpdateGitHub.getReleaseByTag(tag3);
      rec('s13_get_release_by_tag', 'apiTag=' + (info3 === null ? 'null' : infoRow(info3)));
      rec('s13_get_release_by_tag', 'apiTag.urls=' + urls());
      rec('s13_get_release_by_tag', 'apiTag.headers=' + hdrNames(2));
      reset();
      SG.__otherSettings.updateEndpoint = 'github';
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      const info4 = await UG.AppUpdateGitHub.getReleaseByTag('v0.0.0');
      rec('s13_get_release_by_tag', 'notFound=' + (info4 === null ? 'null' : infoRow(info4)));
      reset();
      SG.__otherSettings.updateEndpoint = 'github';
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(404, ''));
      httpState.queue.push(reply(200, releaseJson('v1.0.0', false, '2024-01-01T00:00:00Z', 'empty assets', [])));
      const info5 = await UG.AppUpdateGitHub.getReleaseByTag('v1.0.0');
      rec('s13_get_release_by_tag', 'noAssets=' + (info5 === null ? 'null' : infoRow(info5)));
    }

    // s14 check(scope) / AppUpdate.gitHubUpdate 接口 / 取消异常外抛
    {
      reset();
      rec('s14_check_coroutine', 'gitHubUpdateNonNull=' + (UA.AppUpdate.gitHubUpdate !== null));
      httpState.queue.push(reply(200, releaseJson('v2.0.0', false, '2024-01-01T00:00:00Z', 'c note', [assetJson('app-2.0.0-core-arm64-v8a.apk')])));
      const c1 = UG.AppUpdateGitHub.check(new CR.CoroutineScope());
      rec('s14_check_coroutine', 'directCheck=' + infoRow(await c1.promise));
      reset();
      httpState.queue.push(reply(200, releaseJson('v2.0.1', false, '2024-01-01T00:00:00Z', 'if note', [assetJson('app-2.0.1-core-arm64-v8a.apk')])));
      const iface = UA.AppUpdate.gitHubUpdate;
      const c2 = iface === null ? null : iface.check(new CR.CoroutineScope());
      rec('s14_check_coroutine', 'ifaceCheck=' + (c2 === null ? 'null' : infoRow(await c2.promise)));
      reset();
      httpState.failWith = new CR.CancellationException('cancel');
      rec('s14_check_coroutine', 'cancel=' + await runCheck());
    }
  } finally {
  }

  const target = join(REPO, 'out/case/help-h6-update/actual.json');
  mkdirp(dirname(target));
  nodefs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, sc: { pages: unknown[] }): number => n + sc.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
