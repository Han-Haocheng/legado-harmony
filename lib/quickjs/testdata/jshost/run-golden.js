/* host qjs 跑 golden：先加载 prelude，再逐条比对 golden.json */
import * as std from 'std';

var goldenPath = scriptArgs[1];
if (!goldenPath) { console.log('usage: qjs run-golden.js golden.json prelude.js'); std.exit(2); }
var preludePath = scriptArgs[2];
var goldenText = std.loadFile(goldenPath);
var cases = JSON.parse(goldenText);

if (preludePath) {
  var preludeText = std.loadFile(preludePath);
  var hostCalls = 0;
  globalThis.__hostCall = function (method, argsJson) {
    hostCalls++;
    return JSON.stringify({ ok: false, e: { n: 'Error', m: 'host not available in offline qjs run: ' + method } });
  };
  globalThis.__hostStats = function () { return { calls: hostCalls }; };
  (0, eval)(preludeText);
}

var pass = 0, fail = 0, failures = [];
function eq(a, b) { return a === b; }

function deepDiff(actual, expected, path, out) {
  var i;
  if (expected === null || expected === undefined) {
    if (!(actual === null || actual === undefined)) out.push(path + ': expected null, got ' + JSON.stringify(actual));
    return;
  }
  if (typeof expected === 'object') {
    if (Array.isArray(expected)) {
      if (!Array.isArray(actual)) { out.push(path + ': expected array, got ' + JSON.stringify(actual)); return; }
      if (actual.length !== expected.length) { out.push(path + ': array length ' + actual.length + ' != ' + expected.length); }
      for (i = 0; i < expected.length; i++) deepDiff(actual[i], expected[i], path + '[' + i + ']', out);
      return;
    }
    if (actual === null || typeof actual !== 'object') { out.push(path + ': expected object, got ' + JSON.stringify(actual)); return; }
    var keys = Object.keys(expected);
    for (i = 0; i < keys.length; i++) deepDiff(actual[keys[i]], expected[keys[i]], path + '.' + keys[i], out);
    return;
  }
  if (actual !== expected) out.push(path + ': expected ' + JSON.stringify(expected) + ', got ' + JSON.stringify(actual));
}

var known = 0;
var deviceOnly = 0;
for (var i = 0; i < cases.length; i++) {
  var c = cases[i];
  if (c.knownDivergence !== undefined) {
    known++;
    continue;   /* 已记录的已知差异，不计入 pass/fail（见 golden.json 的说明） */
  }
  if (c.fn === 'sym') {
    deviceOnly++;
    continue;   /* 对称加密只能在真机（OH 原生 crypto）上跑，见 README */
  }
  var got = null, threw = null, ok = true;
  try {
    var fn = globalThis.java[c.fn];
    if (typeof fn !== 'function') throw new Error('java.' + c.fn + ' is not a function');
    got = fn.apply(null, c.args);
  } catch (e) {
    threw = e;
  }
  var problems = [];
  if (c.throwsPart !== undefined) {
    if (threw === null) problems.push('expected throw containing "' + c.throwsPart + '", got ' + JSON.stringify(got));
    else if (String(threw.message).indexOf(c.throwsPart) < 0) problems.push('expected throw containing "' + c.throwsPart + '", got "' + threw.message + '"');
  } else if (threw !== null) {
    problems.push('unexpected throw: ' + threw.message);
  } else if (c.expectedNull !== undefined) {
    if (got !== null) problems.push('expected null, got ' + JSON.stringify(got));
  } else if (c.expectedInts !== undefined) {
    deepDiff(got, c.expectedInts, 'value', problems);
  } else if (c.expectedObject !== undefined) {
    deepDiff(got, c.expectedObject, 'value', problems);
  } else {
    deepDiff(got, c.expected, 'value', problems);
  }
  if (problems.length === 0) {
    pass++;
  } else {
    fail++;
    failures.push(c.id + ' :: ' + problems.join(' | '));
  }
}

for (var f = 0; f < failures.length; f++) console.log('FAIL ' + failures[f]);
console.log('GOLDEN pass=' + pass + ' fail=' + fail + ' knownDivergence=' + known +
  ' deviceOnly=' + deviceOnly + ' total=' + cases.length);
std.exit(fail === 0 ? 0 : 1);
