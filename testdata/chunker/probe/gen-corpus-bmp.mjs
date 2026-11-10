// 生成「全 BMP 码点」差分语料，专测 isBlank / 段落过滤 / 句界符的 JVM 语义：
//   1) 单字符文本 maxChars=3 -> 空串打包（isBlank 判定）
//   2) "a\n\n" + 该字符 + "\n\nb" maxChars=10 -> 段落 filter 与二次拼接
import { writeFileSync } from "node:fs";

const lines = [];
for (let code = 0; code <= 0xffff; code++) {
  const ch = String.fromCharCode(code);
  lines.push("3\t" + Buffer.from(ch, "utf8").toString("base64"));
}
const sampled = [];
for (let code = 0; code <= 0x2fff; code++) sampled.push(code);
for (const extra of [0x3000, 0xfeff, 0x0085, 0x180e, 0x200b, 0x2028, 0x2029, 0xfffd, 0x4e2d, 0x3002]) {
  sampled.push(extra);
}
for (const code of sampled) {
  const ch = String.fromCharCode(code);
  const text = "a\n\n" + ch + "\n\nb";
  lines.push("10\t" + Buffer.from(text, "utf8").toString("base64"));
}

writeFileSync(new URL("./corpus-bmp.txt", import.meta.url), lines.join("\n") + "\n", "utf8");
console.log("corpus-bmp: " + lines.length + " cases");
