# cases/js-jsonpath-p2 —— JSONPath 最小子集 golden（Goal #183 P2）

## 1. 被测对象与边界

- 实现：`model/analyzeRule/AnalyzeByJSonPath.ets` 最小子集（$.key / $.a.b / [0] 索引 / $['quoted'] /
  $ 整文档；缺失键 → null；数字/布尔 → 字符串化；数组 getString → JSON 文本）。../*/?(filters)
  保持 JsonPathUnsupportedError 显式报错（不静默）。
- replay：AnalyzeByJSonPath 纯类直放（product 内未使用的 RuleAnalyzer import 在 replay 剥离）。
- 判据：verify-fidelity verdict=PASS / fidelityPct=100 / totalItems=12；阳性对照生效。

## 2. golden 向量 → 上游出处

上游 = jsonpath 库（AnalyzeByJSonPath.kt 委托）；向量按 jsonpath 标准语义推导（$.a.b[0] 索引、
缺失 null、标量字符串化、$['quoted key']、../* 不支持报错）。影响面：28 个真实源全部 CSS 模式，
@json: 只在接口类书源（README 原记录）。

## 3. 缺口（最小子集边界）
递归下降 ..、通配 *、过滤器 ?()、多索引 [0,1]、切片 [0:2] 不支持（显式报错）；数组内对象键访问
$.a[0].b 未实现（追加批次）；put/getVariable 等宿主面无关本 case。

## 证据边界

js-jsonpath-p2 证据边界：golden = jsonpath 标准语义人工推导 oracle + 产品 AnalyzeByJSonPath.ets 重放
对拍（12 向量）——**不等于**与原 Android 实现等价（上游依赖 jsonpath 库整面，本端为最小子集）；
设备回归项由 Lead 构建树门禁兜底。

## 复现

```bash
node cases/_shared/runner.mjs --case js-jsonpath-p2
apk2hap verify-fidelity --golden cases/js-jsonpath-p2/golden.json --actual out/js-jsonpath-p2/actual.json --key scenario --items pages --field text --json
node cases/js-jsonpath-p2/poison.mjs
```

golden.json sha256: dbafec7d70bf84d859af43358794199491a3ba694dbacb42c0ca654f5950f8d1774b150bec75b50abe5866852ecfc6d1f7a36ed82d2c039e1467
