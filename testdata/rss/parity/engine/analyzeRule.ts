// 重放用的规则引擎：直接复用 .refs/source-l1a/ts（同一份已对上游 Kotlin 100% 验证的实现）。
// 生产代码 import 的是 harmony 自己的 model/analyzeRule/AnalyzeRule；重放时只替换 import 路径。
export * from '../../../../../.refs/source-l1a/ts/analyzeRule.ts';
