// 生成差分语料：每行 "maxChars<TAB>base64(UTF-8 text)"。
// 覆盖：空/空白/CRLF/连续空行/尾部空行/超长单段/句界符/代理对/各种 Unicode 空白。
import { writeFileSync } from "node:fs";

let seed = 20261110;
function rnd() {
  seed = (seed * 1103515245 + 12345) % 2147483648;
  return seed / 2147483648;
}
function pick(items) {
  return items[Math.floor(rnd() * items.length)];
}

const pieces = [
  "段落", "一", "二", "很长很长很长的句子", "abc", "x", " ", "\t",
  "。", "！", "？", ".", "!", "?", "；", ";",
  "\n", "\n", "\n\n", "\r\n", "\r\n\r\n", "\n\n\n",
  "\u00a0", "\u3000", "\u2007", "\u202f", "\u2000", "\u200a", "\u2028",
  "\ufeff", "\u200b", "\u0085", "\u001c", "\u001f", "\u000b", "\u000c",
  "😀", "𝄞", "中文标点：", "……", "~", "%s", "$&", "\\"
];
const maxCharsList = [1, 2, 3, 4, 5, 8, 12, 20, 50, 100, 3000];

const cases = [];
// 手工边界
cases.push({ text: "", maxChars: 3000 });
cases.push({ text: " ", maxChars: 3000 });
cases.push({ text: "\u00a0", maxChars: 3000 });
cases.push({ text: "\ufeff", maxChars: 3000 });
cases.push({ text: "\u200b", maxChars: 3000 });
cases.push({ text: "\u3000\u3000", maxChars: 5 });
cases.push({ text: "\n\n\n", maxChars: 3000 });
cases.push({ text: "a\n\n", maxChars: 3000 });
cases.push({ text: "\n\na", maxChars: 3000 });
cases.push({ text: "a\r\n\r\nb", maxChars: 3000 });
cases.push({ text: "a\r\n\r\n", maxChars: 3 });
cases.push({ text: "😀😀😀😀", maxChars: 1 });
cases.push({ text: "𝄞𝄞𝄞𝄞", maxChars: 2 });
cases.push({ text: "无句界符的超长段落".repeat(30), maxChars: 7 });
cases.push({ text: "句。".repeat(100), maxChars: 9 });
cases.push({ text: "句。".repeat(100) + "尾巴", maxChars: 9 });
cases.push({ text: "短段\n\n超长段" + "很长".repeat(50) + "。\n\n尾段", maxChars: 10 });
cases.push({ text: "短段\n\n超长段" + "很长".repeat(50) + "。\n\n尾段", maxChars: 100 });
cases.push({ text: "甲\n\n乙\n\n丙\n\n丁", maxChars: 4 });

// 随机 300 例
for (let n = 0; n < 300; n++) {
  const count = Math.floor(rnd() * 14);
  let text = "";
  for (let i = 0; i < count; i++) {
    text = text + pick(pieces);
  }
  cases.push({ text: text, maxChars: pick(maxCharsList) });
}

const lines = [];
for (const c of cases) {
  lines.push(c.maxChars + "\t" + Buffer.from(c.text, "utf8").toString("base64"));
}
writeFileSync(new URL("./corpus.txt", import.meta.url), lines.join("\n") + "\n", "utf8");
console.log("corpus: " + lines.length + " cases");
