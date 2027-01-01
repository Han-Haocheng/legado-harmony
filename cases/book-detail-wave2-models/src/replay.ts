// 重放：与 harness/Main.kt 的 9 个场景一一对应，输入相同、行格式相同。
// 本文件不含期望值：期望值冻结在 golden.json，由 verify-fidelity 比对。
import {
  baseBookGetCustomVariable,
  baseBookPutCustomVariable,
  baseBookPutVariable,
  getBookCopyReadTime,
  getDisplayVariableComment,
  ruleDataGetVariable,
  ruleDataPutVariable,
  SourceVariableCache,
  type RuleDataLike,
} from "./store.ts";
// model 批 M-2（#642）：s10–s12 直接重放产品 canonical RuleData.ets（prepare 复制为 .ts）
import { RuleData } from "../.tmp/tree/entry/src/main/ets/model/analyzeRule/RuleData.ts";

interface Scenario {
  scenario: string;
  pages: { text: string }[];
}

const out: Scenario[] = [];

function scenario(name: string, lines: string[]): void {
  out.push({ scenario: name, pages: lines.map((text) => ({ text })) });
}

/** SimpleBook 的 ArkTS 对应物（harness/Main.kt SimpleBook 同构） */
class SimpleBook implements RuleDataLike {
  variableMap: Map<string, string> = new Map<string, string>();
  variable: string | null = null;

  putBigVariable(key: string, value: string | null): void {
    if (value === null) this.variableMap.delete(key);
    else this.variableMap.set(key, value);
  }

  getBigVariable(key: string): string | null {
    const v = this.variableMap.get(key);
    return v === undefined ? null : v;
  }

  putVariable(key: string, value: string | null): boolean {
    // 上游 BaseBook.kt:19-24：super.putVariable 先改表（null 删除返回 keyExist；小变量写入 true），
    // 返回 true 时回写 GSON；接口最后恒返回 true。
    const keyExistBefore: boolean = this.variableMap.has(key);
    ruleDataPutVariable(this, key, value);
    const shouldWrite: boolean = (value !== null && value.length < 10000) || (value === null && keyExistBefore);
    if (shouldWrite) {
      this.variable = gsonSorted(this.variableMap);
    }
    return true;
  }

  putCustomVariable(value: string | null): void {
    baseBookPutCustomVariable(this, value, (json) => {
      this.variable = json;
    });
  }

  getCustomVariable(): string {
    return baseBookGetCustomVariable(this);
  }

  getVariable(key: string): string {
    return ruleDataGetVariable(this, key);
  }

  observe(): string {
    return Array.from(this.variableMap.keys()).sort()
      .map((k) => k + "=" + this.variableMap.get(k)).join(",");
  }
}

/** gsonSorted 的本地别名（store.ts 导出面） */
function gsonSorted(map: Map<string, string>): string {
  const keys: string[] = Array.from(map.keys()).sort();
  const plain: Record<string, string> = {};
  for (const k of keys) plain[k] = map.get(k) as string;
  return JSON.stringify(plain);
}

// 场景 1
{
  const b = new SimpleBook();
  scenario("s1", ["s1.getCustom=" + b.getCustomVariable()]);
}

// 场景 2
{
  const b = new SimpleBook();
  b.putCustomVariable("hello");
  scenario("s2", [
    "s2.read=" + b.getCustomVariable(),
    "s2.variable=" + b.variable,
  ]);
}

// 场景 3
{
  const b = new SimpleBook();
  b.putCustomVariable("x");
  const existed = b.putVariable("custom", null);
  scenario("s3", [
    "s3.existed=" + existed,
    "s3.read=" + b.getCustomVariable(),
    "s3.variable=" + b.variable,
  ]);
}

// 场景 4
{
  const b = new SimpleBook();
  b.variable = '{"keep":"1"}';
  const existed = b.putVariable("custom", null);
  scenario("s4", [
    "s4.existed=" + existed,
    "s4.variable=" + b.variable,
  ]);
}

// 场景 5
{
  const b = new SimpleBook();
  b.putVariable("b", "2");
  b.putVariable("a", "1");
  scenario("s5", [
    "s5.map=" + b.observe(),
    "s5.variable=" + b.variable,
  ]);
}

// 场景 6
{
  const b = new SimpleBook();
  b.putVariable("big", "x".repeat(10000));
  const bigLen = b.getVariable("big").length;
  b.putVariable("big", "y".repeat(9999));
  scenario("s6", [
    "s6.read=" + bigLen,
    "s6.small=" + b.getVariable("big").length,
  ]);
}

// 场景 7
{
  scenario("s7", [
    "s7.empty=" + getDisplayVariableComment(null, "other"),
    "s7.join=" + getDisplayVariableComment("note", "other"),
  ]);
}

// 场景 8
{
  const cache = new SourceVariableCache();
  cache.setVariable("src1", "sv");
  const got = cache.getVariable("src1");
  cache.setVariable("src1", null);
  scenario("s8", [
    "s8.key=sourceVariable_src1",
    "s8.get=" + got,
    "s8.after-null=" + cache.getVariable("src1"),
  ]);
}

// 场景 9
{
  const sum = getBookCopyReadTime([
    { startTime: 1000, endTime: 2000 },
    { startTime: 3000, endTime: 4000 },
    { startTime: 5000, endTime: 5500 },
  ]);
  scenario("s9", ["s9.sum=" + sum]);
}

// 场景 10：RuleData 小变量读写与删除
{
  const rd = new RuleData();
  const emptyJson = rd.getVariableJson();
  const missing = rd.getVariable("missing");
  const put = rd.putVariable("a", "1");
  const read = rd.getVariable("a");
  const json = rd.getVariableJson();
  const existed = rd.putVariable("a", null);
  const after = rd.getVariable("a");
  const jsonAfter = rd.getVariableJson();
  scenario("s10_rule_data_basic", [
    "s10.empty=" + emptyJson,
    "s10.miss=" + missing,
    "s10.put=" + put,
    "s10.read=" + read,
    "s10.json=" + json,
    "s10.existed=" + existed,
    "s10.after=" + after,
    "s10.jsonAfter=" + jsonAfter,
  ]);
}

// 场景 11：RuleData 大变量边界
{
  const rd = new RuleData();
  const first = rd.putVariable("big", "x".repeat(10000));
  const len = rd.getVariable("big").length;
  const second = rd.putVariable("big", "y".repeat(10001));
  const bigGet = rd.getBigVariable("big");
  const small = rd.putVariable("big", "small");
  const after = rd.getVariable("big");
  const jsonHas = rd.getVariableJson()?.includes('"big":"small"');
  scenario("s11_rule_data_big", [
    "s11.first=" + first,
    "s11.len=" + len,
    "s11.second=" + second,
    "s11.big=" + bigGet,
    "s11.small=" + small,
    "s11.after=" + after,
    "s11.json-has=" + jsonHas,
  ]);
}

// 场景 12：RuleData.putBigVariable 直接写入 / 删除
{
  const rd = new RuleData();
  rd.putBigVariable("k", "v");
  const read = rd.getVariable("k");
  const json = rd.getVariableJson();
  rd.putBigVariable("k", null);
  const missing = rd.getVariable("k");
  const jsonEmpty = rd.getVariableJson();
  scenario("s12_rule_data_put_big", [
    "s12.read=" + read,
    "s12.json=" + json,
    "s12.missing=" + missing,
    "s12.empty=" + jsonEmpty,
  ]);
}

console.log(JSON.stringify(out));
