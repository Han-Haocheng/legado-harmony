#!/usr/bin/env node
// cases/remote-book-wiring/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是 #796 远程书平台装配与落库桥接线卡（不产 golden），
// 判据是源级接线断言 + 平台替身/落库桥 Node 回放；产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2。
import { assertProductPins } from '../../scripts/case-product-pin.mjs';
import { resolve } from 'node:path';

const caseDir = resolve(import.meta.dirname, '.');
function fail(msg) { process.stderr.write('prepare(remote-book-wiring): ' + msg + '\n'); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, '../..'),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/service/remote/RemoteBookPlatform.ets',
     '3e0eddd5949aa7ec2ada5b7f115dad66b1fd752eab0681e34001071efa62afb8'],
    ['entry/src/main/ets/service/remote/RemoteBookImportBridge.ets',
     '808e65f895d04f3f03d43541986d63403de5796bd94c2e93294507078e9b85ed'],
    ['entry/src/main/ets/di/AppModule.ets',
     'e2026e416688d950110dd19d46c964ce1ecfcd0a71182813544b3cd0bf4a7283'],
    ['entry/src/main/ets/model/remote/RemoteBookWebDav.ets',
     '2406eb7678bc907144fffdf88897c01c62f0febb23dcd24553fc94943cc53c00'],
    ['entry/src/main/ets/model/remote/RemoteBook.ets',
     'd39449e724b0aebcd4a5cbbf9479107f62f878f265db19f36fd45f414286338f'],
    ['entry/src/main/ets/model/localBook/LocalBook.ets',
     '8ec28472de52baf5c51fffedeefed1e8c583fe50bb1b2897996ffd6e05ca5a24'],
    ['entry/src/main/ets/data/repository/RemoteBookRepository.ets',
     'e1e71a1c14350f3d7674b0a2eb7a8b978eceeb85b9cd7149930c338bae02105c'],
    ['entry/src/main/ets/ui/book/import/RemoteBookScreen.ets',
     'b197fb3a2742ef4ca8f89aab76ca9b6b7d5a877f8480c2be8df145637d1956bc'],
  ],
});
