/**
 * MangaKotlinFloat —— Kotlin/Java `Float.toString()` 的等价物，单列成文件以消除「3 行纯函数住在
 * 1200 行仓库文件里、被多条车道跨文件依赖」的耦合。
 *
 * 搬迁来源：data/repository/manga/translation/MangaTranslationRepository.ets（c1dd510 的 L188–265），
 * 函数体逐字未改（字节不变）。调用方：MangaTranslationRepository（renderKey / JSON Float 字段）、
 * MangaAiAnchors（anchorHints / resolve）。
 * 对拍：.tmp-work/json-codec/float.mjs（3015 个位模式 + 8 条边界 vs 真实 java.lang.Float.toString）。
 */

/**
 * 上游 "${settings.fontScale}" 与 JSON 里所有 Float 字段的文本（Java/Kotlin Float.toString）：
 * float32 的**最短往返**十进制；十进制指数 >= 7 或 < -3 用 1.0E7 / 1.234E-4 的 E 记法；整数补 .0；-0.0 保号。
 * 算法：p = 1..9 逐个试 toExponential(p-1)，取第一个能经 Math.fround 还原的位数（= 最短），再按 Java 呈现规则排版。
 * 对拍：.tmp-work/json-codec（3015 个位模式 vs 真实 java.lang.Float.toString）。
 */
export function mangaKotlinFloatText(value: number): string {
  const single = Math.fround(value);
  if (Number.isNaN(single)) {
    return 'NaN';
  }
  if (!Number.isFinite(single)) {
    return single > 0 ? 'Infinity' : '-Infinity';
  }
  if (single === 0) {
    return (1 / single) < 0 ? '-0.0' : '0.0';
  }
  const negative = single < 0;
  const abs = Math.abs(single);
  let digits = '';
  let exponent = 0;
  for (let precision = 1; precision <= 9; precision++) {
    const text = abs.toExponential(precision - 1);
    if (Math.fround(Number(text)) !== abs) {
      continue;
    }
    const parts = text.split('e');
    digits = parts[0].split('.').join('');
    exponent = Number(parts[1]);
    digits = mangaFloatEvenDigits(abs, digits, exponent);
    break;
  }
  const body = mangaFloatBody(digits, exponent);
  return negative ? '-' + body : body;
}

/** Java 的平局规则：p 位数四舍五入正好落在两个候选正中时，取末位为偶数者（3962022.25 → 3962022.2）。 */
function mangaFloatEvenDigits(abs: number, digits: string, exponent: number): string {
  const step = Math.pow(10, exponent - (digits.length - 1));
  if (!Number.isFinite(step) || step === 0) {
    return digits;
  }
  const scaled = abs / step;
  const lower = Math.floor(scaled);
  const remainder = scaled - lower;
  const tolerance = Math.max(1e-12, scaled * 1e-15);
  if (Math.abs(remainder - 0.5) > tolerance) {
    return digits;
  }
  const chosen = lower % 2 === 0 ? lower : lower + 1;
  const text = String(chosen);
  return text.length === digits.length ? text : digits;
}

/** Java Float.toString 的呈现规则：十进制指数 [-3, 7) 用普通写法，其余用 E 记法；尾数至少一位小数。 */
function mangaFloatBody(digits: string, exponent: number): string {
  if (exponent >= -3 && exponent < 7) {
    if (exponent >= 0) {
      const integerLength = exponent + 1;
      const integerPart = digits.length > integerLength
        ? digits.substring(0, integerLength)
        : digits + mangaFloatRepeat('0', integerLength - digits.length);
      const fraction = digits.length > integerLength ? digits.substring(integerLength) : '';
      return fraction.length === 0 ? integerPart + '.0' : integerPart + '.' + fraction;
    }
    return '0.' + mangaFloatRepeat('0', -exponent - 1) + digits;
  }
  const mantissa = digits.length > 1 ? digits.charAt(0) + '.' + digits.substring(1) : digits + '.0';
  return mantissa + 'E' + String(exponent);
}

function mangaFloatRepeat(text: string, count: number): string {
  let out = '';
  for (let i = 0; i < count; i++) {
    out += text;
  }
  return out;
}
