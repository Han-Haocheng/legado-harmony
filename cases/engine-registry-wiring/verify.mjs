#!/usr/bin/env node
'use strict';
// cases/engine-registry-wiring/verify.mjs -- #407 引擎通道接线：源级接线契约断言（无 golden）
//
// 断言的是「接线是否成立」，不是「实现是否等价」：
//   1) 启动装配里存在 registerShell（TtsEngineRegistry.register 族调用点 0->1）；
//   2) 两处装配点走 createShell() 且不再直接 new SystemTtsEngine()；
//   3) 注册表两槽位分开（shell/platform），SystemTtsEngine.create() 只读 createPlatform()；
//   4) createShell() 为 null 时调用方显式报原因（不静默回落）；
//   5) 端口形态边界（引擎自带播放 / 合成落盘 不被覆盖）有书面记录。
//
// 用法：node cases/engine-registry-wiring/verify.mjs [--json]
//   exit 0 = 全部断言通过；1 = 有断言失败。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', '..');
const AS_JSON = process.argv.includes('--json');

function read(rel) { return fs.readFileSync(path.join(ROOT, rel), 'utf8'); }

function codeOnly(rel) {
  const out = [];
  let inBlock = false;
  for (const line of read(rel).split('\n')) {
    let s = line;
    if (!inBlock) {
      const open = s.indexOf('/*');
      if (open >= 0) {
        const close = s.indexOf('*/', open + 2);
        if (close >= 0) { out.push(s.slice(0, open) + s.slice(close + 2)); continue; }
        inBlock = true;
        s = s.slice(0, open);
      }
    }
    if (inBlock) {
      const close = s.indexOf('*/');
      if (close >= 0) { inBlock = false; s = s.slice(close + 2); } else { continue; }
    }
    const i = s.indexOf('//');
    if (i >= 0 && !s.includes('://')) s = s.slice(0, i);
    out.push(s);
  }
  return out.join('\n');
}

const SVC = 'entry/src/main/ets/service/audio/TTSReadAloudService.ets';
const TTS = 'entry/src/main/ets/help/audio/TTS.ets';
const SYS = 'entry/src/main/ets/help/audio/SystemTtsEngine.ets';
const PORT = 'entry/src/main/ets/help/audio/TtsEnginePort.ets';
const ENT = 'entry/src/main/ets/entryability/EntryAbility.ets';
// 产品依赖显式钉（check-case-pin-drift 钉形①：成对 [路径, sha256]）。
// 本 case 断言启动装配行 `TtsEngineRegistry.registerShell(...)` 仍在位；改 EntryAbility 后必须刷这一行。
const PINS = [
  ['entry/src/main/ets/entryability/EntryAbility.ets', '42b77e6b7be51871e9f77d60939535b2a2ef4bba23b7717fb4f35e8ed3385529'],
];
const INV = 'entry/src/main/ets/help/audio/INVENTORY.md';

const checks = [];
function ck(scenario, name, pass, detail) { checks.push({ scenario, name, pass: !!pass, detail: String(detail) }); }

const ent = read(ENT);
const registerFamily = ent.match(/TtsEngineRegistry\.register[A-Za-z]*/g) ?? [];
ck('s1-assembly-register', 'EntryAbility 装配行调用 TtsEngineRegistry.register 族', registerFamily.length >= 1, 'found=' + JSON.stringify(registerFamily));
ck('s1-assembly-register', '注册的是系统外壳工厂（registerShell + () => new SystemTtsEngine()）', /TtsEngineRegistry\.registerShell\(\(\)\s*=>\s*new\s+SystemTtsEngine\(\)\)/.test(ent), 'anchor present');
ck('s1-assembly-register', '装配行有说明注释指向 #407（可追溯）', /#407/.test(ent), 'issue ref');

const svcSrc = codeOnly(SVC);
ck('s2-two-call-sites', 'TTSReadAloudService 走 TtsEngineRegistry.createShell()', /TtsEngineRegistry\.createShell\(\)/.test(svcSrc), 'svc');
ck('s2-two-call-sites', 'TTS.ets 走 TtsEngineRegistry.createShell()', /TtsEngineRegistry\.createShell\(\)/.test(codeOnly(TTS)), 'tts');
ck('s2-two-call-sites', 'createShell() 总调用点 = 2', (svcSrc.match(/TtsEngineRegistry\.createShell/g) ?? []).length + (codeOnly(TTS).match(/TtsEngineRegistry\.createShell/g) ?? []).length === 2, 'count');
ck('s2-two-call-sites', '两处直连 new SystemTtsEngine() 已归零', !/new\s+SystemTtsEngine\(\)/.test(svcSrc) && !/new\s+SystemTtsEngine\(\)/.test(codeOnly(TTS)), 'direct new removed');

const sysSrc = codeOnly(SYS);
ck('s3-two-slots-no-recursion', 'SystemTtsEngine.create() 读 createPlatform()', /TtsEngineRegistry\.createPlatform\(\)/.test(sysSrc), 'sys');
ck('s3-two-slots-no-recursion', 'SystemTtsEngine 不再调用 TtsEngineRegistry.create()', !/TtsEngineRegistry\.create\(\)/.test(sysSrc), 'no self-recursion');
ck('s3-two-slots-no-recursion', 'TtsEnginePort 定义 shellFactory 独立槽位', /private\s+static\s+shellFactory\s*:\s*\(\(\)\s*=>\s*SystemTtsEngine\s*\|\s*null\)\s*\|\s*null/.test(read(PORT)), 'slot');
ck('s3-two-slots-no-recursion', 'registry 提供 createShell 与 createPlatform 两个入口', /static\s+createShell\(/.test(read(PORT)) && /static\s+createPlatform\(/.test(read(PORT)), 'entries');

ck('s4-explicit-reason', '两处调用点均有 createShell() 为 null 的显式原因', /unavailableReasonText/.test(svcSrc) && /unavailableReasonText/.test(codeOnly(TTS)), 'reason');
ck('s4-explicit-reason', 'TTS.ets 走 reportError 出口（UI 可见）', /TTS\.reportError\(/.test(codeOnly(TTS)), 'reporter');

const portTxt = read(PORT);
ck('s5-port-shape-boundary', '端口只承载「文本→平台发声」一种形态（有书面边界）', /文本 → 平台自己发声/.test(portTxt), 'form1');
ck('s5-port-shape-boundary', '「引擎自带播放」与「合成落盘」两种形态被记为未覆盖', /引擎自带播放/.test(portTxt) && /合成落盘/.test(portTxt) && /都不被覆盖/.test(portTxt), 'forms2-3');
ck('s5-port-shape-boundary', 'INVENTORY 6.1 已改为平台槽位口径（registerPlatform）', /registerPlatform/.test(read(INV)), 'inventory');
ck('s5-port-shape-boundary', '端口文件不再指示绕过注册表的 register() 用法', !/TtsEngineRegistry\.register\(\(\)\s*=>\s*new\s+CoreSpeechKitTtsEngine\(\)\)/.test(portTxt), 'stale comment fixed');

const failed = checks.filter((c) => !c.pass);
const passed = checks.length - failed.length;
const scenarios = Array.from(new Set(checks.map((c) => c.scenario)));
const report = { case: 'engine-registry-wiring', total: checks.length, passed, failed: failed.length, scenarios: scenarios.length, checks: AS_JSON ? checks : undefined };
if (AS_JSON) {
  process.stdout.write(JSON.stringify(report, null, 2) + '\n');
} else {
  for (const c of checks) console.log((c.pass ? 'PASS' : 'FAIL') + ' [' + c.scenario + '] ' + c.name + ' -- ' + c.detail);
  console.log('total=' + checks.length + ' passed=' + passed + ' failed=' + failed.length);
}
process.exit(failed.length === 0 ? 0 : 1);
