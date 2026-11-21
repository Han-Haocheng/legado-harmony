/**
 * 规则引擎用到的最小工具（对齐上游 io.legado.app.utils 的对应函数）。
 */

/** Java/Kotlin String.trim()：只去掉 <= U+0020 的字符（不像 JS trim 去掉 U+3000 等） */
export function trimAscii(value: string): string {
  let a = 0;
  let b = value.length;
  while (a < b && value.charCodeAt(a) <= 32) a++;
  while (b > a && value.charCodeAt(b - 1) <= 32) b--;
  return value.substring(a, b);
}

export function isJsonText(s: string): boolean {
  const str = s.trim();
  return (str.startsWith('{') && str.endsWith('}')) || (str.startsWith('[') && str.endsWith(']'));
}

export function splitNotBlank(s: string, sep: string): string[] {
  return s.split(sep).map((x) => x.trim()).filter((x) => x.length > 0);
}

export function getAbsoluteURL(base: string | null, relativePath: string): string {
  const rel = relativePath.trim();
  if (base === null || base === undefined || base === '') return rel;
  if (/^https?:\/\//i.test(rel)) return rel;
  if (/^data:.*?;base64,/.test(rel)) return rel;
  if (rel.startsWith('javascript')) return '';
  const baseTrim = base.indexOf(',') >= 0 ? base.substring(0, base.indexOf(',')) : base;
  return resolveUrl(baseTrim, rel);
}

/**
 * RFC 3986 相对地址解析（只覆盖书源里出现的形态：绝对 / 协议相对 / 绝对路径 / 相对路径 / ? #）。
 * 平台边界：ArkTS 没有 Web 的 URL 全局对象，这里用纯字符串实现，行为与 Java URL(base, rel) 对齐。
 */
export function resolveUrl(base: string, rel: string): string {
  const m = /^([a-zA-Z][a-zA-Z0-9+.\-]*:)\/\/([^/?#]*)([^?#]*)(\?[^#]*)?(#.*)?$/.exec(base);
  if (m === null) return rel;
  const scheme = m[1];
  const authority = m[2];
  const basePath = m[3];
  // 空相对地址：Java 的 new URL(base, "") 返回 base 本身（RFC 3986 §5.2 空引用 = 基准 URI）。
  // 早先落到下面的「相对路径拼接」分支，dir 会取成 basePath 的目录（/list → /），
  // 于是 ruleLink 取空时返回 origin（https://h/）而不是 base（https://h/list）——
  // 这是 RSS 的 known-deviations.md 里记录的那个缺陷。
  if (rel.length === 0) return base;
  if (rel.startsWith('//')) return scheme + rel;
  if (/^[a-zA-Z][a-zA-Z0-9+.\-]*:/.test(rel)) return rel;
  const split = (value: string): string[] => {
    const q = value.indexOf('?');
    const h = value.indexOf('#');
    let end = value.length;
    if (q >= 0 && q < end) end = q;
    if (h >= 0 && h < end) end = h;
    const path = value.substring(0, end);
    const rest = value.substring(end);
    return [path, rest];
  };
  if (rel.startsWith('?')) return scheme + '//' + authority + basePath + rel;
  if (rel.startsWith('#')) return scheme + '//' + authority + basePath + (base.indexOf('?') >= 0 ? '' : '') + rel;
  const parts = split(rel);
  let path = parts[0];
  const rest = parts[1];
  if (path.startsWith('/')) {
    return scheme + '//' + authority + normalizePath(path) + rest;
  }
  const dir = basePath.substring(0, basePath.lastIndexOf('/') + 1);
  path = dir + path;
  return scheme + '//' + authority + normalizePath(path) + rest;
}

function normalizePath(path: string): string {
  const segs = path.split('/');
  const out: string[] = [];
  for (let i = 0; i < segs.length; i++) {
    const seg = segs[i];
    if (seg === '.') continue;
    if (seg === '..') {
      if (out.length > 1) out.pop();
      continue;
    }
    out.push(seg);
  }
  let result = out.join('/');
  if (result.length === 0) result = '/';
  return result;
}

/**
 * commons-text StringEscapeUtils.unescapeHtml4 的等价实现：
 * 数字实体 + HTML4 命名实体（常用集合），未知实体保持原样。
 * 平台说明：上游直接用 commons-text；这里手写，覆盖 HTML4 常用命名实体与全部数字实体。
 */
const HTML4: Map<string, string> = (() => {
  const m = new Map<string, string>();
  const put = (k: string, v: string) => m.set(k, v);
  put('amp', '&'); put('lt', '<'); put('gt', '>'); put('quot', '"'); put('apos', "'");
  put('nbsp', '\u00a0'); put('iexcl', '\u00a1'); put('cent', '\u00a2'); put('pound', '\u00a3');
  put('curren', '\u00a4'); put('yen', '\u00a5'); put('brvbar', '\u00a6'); put('sect', '\u00a7');
  put('uml', '\u00a8'); put('copy', '\u00a9'); put('ordf', '\u00aa'); put('laquo', '\u00ab');
  put('not', '\u00ac'); put('shy', '\u00ad'); put('reg', '\u00ae'); put('macr', '\u00af');
  put('deg', '\u00b0'); put('plusmn', '\u00b1'); put('sup2', '\u00b2'); put('sup3', '\u00b3');
  put('acute', '\u00b4'); put('micro', '\u00b5'); put('para', '\u00b6'); put('middot', '\u00b7');
  put('cedil', '\u00b8'); put('sup1', '\u00b9'); put('ordm', '\u00ba'); put('raquo', '\u00bb');
  put('frac14', '\u00bc'); put('frac12', '\u00bd'); put('frac34', '\u00be'); put('iquest', '\u00bf');
  put('times', '\u00d7'); put('divide', '\u00f7'); put('ndash', '\u2013'); put('mdash', '\u2014');
  put('lsquo', '\u2018'); put('rsquo', '\u2019'); put('sbquo', '\u201a'); put('ldquo', '\u201c');
  put('rdquo', '\u201d'); put('bdquo', '\u201e'); put('dagger', '\u2020'); put('Dagger', '\u2021');
  put('bull', '\u2022'); put('hellip', '\u2026'); put('permil', '\u2030'); put('prime', '\u2032');
  put('Prime', '\u2033'); put('lsaquo', '\u2039'); put('rsaquo', '\u203a'); put('oline', '\u203e');
  put('frasl', '\u2044'); put('euro', '\u20ac'); put('trade', '\u2122'); put('larr', '\u2190');
  put('uarr', '\u2191'); put('rarr', '\u2192'); put('darr', '\u2193'); put('harr', '\u2194');
  put('spades', '\u2660'); put('clubs', '\u2663'); put('hearts', '\u2665'); put('diams', '\u2666');
  put('loz', '\u25ca'); put('circ', '\u02c6'); put('tilde', '\u02dc'); put('ensp', '\u2002');
  put('emsp', '\u2003'); put('thinsp', '\u2009'); put('zwnj', '\u200c'); put('zwj', '\u200d');
  put('lrm', '\u200e'); put('rlm', '\u200f'); put('sbquo2', '\u201a');
  const accented: string[] = [
    'agrave:a-grave', 'aacute:a-acute', 'acirc:a-circ', 'atilde:a-tilde', 'auml:a-uml', 'aring:a-ring',
    'aelig:ae-lig', 'ccedil:c-cedil', 'egrave:e-grave', 'eacute:e-acute', 'ecirc:e-circ', 'euml:e-uml',
    'igrave:i-grave', 'iacute:i-acute', 'icirc:i-circ', 'iuml:i-uml', 'ntilde:n-tilde',
    'ograve:o-grave', 'oacute:o-acute', 'ocirc:o-circ', 'otilde:o-tilde', 'ouml:o-uml',
    'ugrave:u-grave', 'uacute:u-acute', 'ucirc:u-circ', 'uuml:u-uml', 'yacute:y-acute', 'yuml:y-uml',
    'szlig:sz-lig',
    'Agrave:A-grave', 'Aacute:A-acute', 'Acirc:A-circ', 'Atilde:A-tilde', 'Auml:A-uml', 'Aring:A-ring',
    'AElig:AE-lig', 'Ccedil:C-cedil', 'Egrave:E-grave', 'Eacute:E-acute', 'Ecirc:E-circ', 'Euml:E-uml',
    'Igrave:I-grave', 'Iacute:I-acute', 'Icirc:I-circ', 'Iuml:I-uml', 'Ntilde:N-tilde',
    'Ograve:O-grave', 'Oacute:O-acute', 'Ocirc:O-circ', 'Otilde:O-tilde', 'Ouml:O-uml',
    'Ugrave:U-grave', 'Uacute:U-acute', 'Ucirc:U-circ', 'Uuml:U-uml', 'Yacute:Y-acute',
    'alpha:alpha', 'beta:beta', 'gamma:gamma', 'delta:delta', 'epsilon:epsilon', 'zeta:zeta',
    'eta:eta', 'theta:theta', 'lambda:lambda', 'mu:mu', 'pi:pi', 'rho:rho', 'sigma:sigma',
    'tau:tau', 'phi:phi', 'chi:chi', 'psi:psi', 'omega:omega',
    'Alpha:Alpha', 'Beta:Beta', 'Gamma:Gamma', 'Delta:Delta', 'Theta:Theta', 'Lambda:Lambda',
    'Pi:Pi', 'Sigma:Sigma', 'Phi:Phi', 'Psi:Psi', 'Omega:Omega',
    'forall:forall', 'part:part', 'exist:exist', 'empty:empty', 'nabla:nabla', 'isin:isin',
    'notin:notin', 'ni:ni', 'prod:prod', 'sum:sum', 'minus:minus', 'lowast:lowast', 'radic:radic',
    'prop:prop', 'infin:infin', 'ang:ang', 'and:and', 'or:or', 'cap:cap', 'cup:cup', 'int:int',
    'there4:there4', 'sim:sim', 'cong:cong', 'asymp:asymp', 'ne:ne', 'equiv:equiv', 'le:le',
    'ge:ge', 'sub:sub', 'sup:sup', 'nsub:nsub', 'sube:sube', 'supe:supe', 'oplus:oplus',
    'otimes:otimes', 'perp:perp', 'sdot:sdot',
  ];
  const cp: Map<string, number> = new Map<string, number>();
  cp.set('agrave', 0xe0);
  cp.set('aacute', 0xe1);
  cp.set('acirc', 0xe2);
  cp.set('atilde', 0xe3);
  cp.set('auml', 0xe4);
  cp.set('aring', 0xe5);
  cp.set('aelig', 0xe6);
  cp.set('ccedil', 0xe7);
  cp.set('egrave', 0xe8);
  cp.set('eacute', 0xe9);
  cp.set('ecirc', 0xea);
  cp.set('euml', 0xeb);
  cp.set('igrave', 0xec);
  cp.set('iacute', 0xed);
  cp.set('icirc', 0xee);
  cp.set('iuml', 0xef);
  cp.set('ntilde', 0xf1);
  cp.set('ograve', 0xf2);
  cp.set('oacute', 0xf3);
  cp.set('ocirc', 0xf4);
  cp.set('otilde', 0xf5);
  cp.set('ouml', 0xf6);
  cp.set('ugrave', 0xf9);
  cp.set('uacute', 0xfa);
  cp.set('ucirc', 0xfb);
  cp.set('uuml', 0xfc);
  cp.set('yacute', 0xfd);
  cp.set('yuml', 0xff);
  cp.set('szlig', 0xdf);
  cp.set('Agrave', 0xc0);
  cp.set('Aacute', 0xc1);
  cp.set('Acirc', 0xc2);
  cp.set('Atilde', 0xc3);
  cp.set('Auml', 0xc4);
  cp.set('Aring', 0xc5);
  cp.set('AElig', 0xc6);
  cp.set('Ccedil', 0xc7);
  cp.set('Egrave', 0xc8);
  cp.set('Eacute', 0xc9);
  cp.set('Ecirc', 0xca);
  cp.set('Euml', 0xcb);
  cp.set('Igrave', 0xcc);
  cp.set('Iacute', 0xcd);
  cp.set('Icirc', 0xce);
  cp.set('Iuml', 0xcf);
  cp.set('Ntilde', 0xd1);
  cp.set('Ograve', 0xd2);
  cp.set('Oacute', 0xd3);
  cp.set('Ocirc', 0xd4);
  cp.set('Otilde', 0xd5);
  cp.set('Ouml', 0xd6);
  cp.set('Ugrave', 0xd9);
  cp.set('Uacute', 0xda);
  cp.set('Ucirc', 0xdb);
  cp.set('Uuml', 0xdc);
  cp.set('Yacute', 0xdd);
  cp.set('alpha', 0x3b1);
  cp.set('beta', 0x3b2);
  cp.set('gamma', 0x3b3);
  cp.set('delta', 0x3b4);
  cp.set('epsilon', 0x3b5);
  cp.set('zeta', 0x3b6);
  cp.set('eta', 0x3b7);
  cp.set('theta', 0x3b8);
  cp.set('lambda', 0x3bb);
  cp.set('mu', 0x3bc);
  cp.set('pi', 0x3c0);
  cp.set('rho', 0x3c1);
  cp.set('sigma', 0x3c3);
  cp.set('tau', 0x3c4);
  cp.set('phi', 0x3c6);
  cp.set('chi', 0x3c7);
  cp.set('psi', 0x3c8);
  cp.set('omega', 0x3c9);
  cp.set('Alpha', 0x391);
  cp.set('Beta', 0x392);
  cp.set('Gamma', 0x393);
  cp.set('Delta', 0x394);
  cp.set('Theta', 0x398);
  cp.set('Lambda', 0x39b);
  cp.set('Pi', 0x3a0);
  cp.set('Sigma', 0x3a3);
  cp.set('Phi', 0x3a6);
  cp.set('Psi', 0x3a8);
  cp.set('Omega', 0x3a9);
  cp.set('forall', 0x2200);
  cp.set('part', 0x2202);
  cp.set('exist', 0x2203);
  cp.set('empty', 0x2205);
  cp.set('nabla', 0x2207);
  cp.set('isin', 0x2208);
  cp.set('notin', 0x2209);
  cp.set('ni', 0x220b);
  cp.set('prod', 0x220f);
  cp.set('sum', 0x2211);
  cp.set('minus', 0x2212);
  cp.set('lowast', 0x2217);
  cp.set('radic', 0x221a);
  cp.set('prop', 0x221d);
  cp.set('infin', 0x221e);
  cp.set('ang', 0x2220);
  cp.set('and', 0x2227);
  cp.set('or', 0x2228);
  cp.set('cap', 0x2229);
  cp.set('cup', 0x222a);
  cp.set('int', 0x222b);
  cp.set('there4', 0x2234);
  cp.set('sim', 0x223c);
  cp.set('cong', 0x2245);
  cp.set('asymp', 0x2248);
  cp.set('ne', 0x2260);
  cp.set('equiv', 0x2261);
  cp.set('le', 0x2264);
  cp.set('ge', 0x2265);
  cp.set('sub', 0x2282);
  cp.set('sup', 0x2283);
  cp.set('nsub', 0x2284);
  cp.set('sube', 0x2286);
  cp.set('supe', 0x2287);
  cp.set('oplus', 0x2295);
  cp.set('otimes', 0x2297);
  cp.set('perp', 0x22a5);
  cp.set('sdot', 0x22c5);
  cp.forEach((code: number, key: string) => {
    put(key, String.fromCodePoint(code));
  });
  return m;
})();

export function unescapeHtml4(input: string): string {
  if (input.indexOf('&') < 0) return input;
  return input.replace(/&(#x?[0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);/g, (whole: string, body: string) => {
    if (body.startsWith('#')) {
      let code: number;
      if (body[1] === 'x' || body[1] === 'X') code = parseInt(body.substring(2), 16);
      else code = parseInt(body.substring(1), 10);
      if (isNaN(code)) return whole;
      try {
        return String.fromCodePoint(code);
      } catch (e) {
        return whole;
      }
    }
    const v = HTML4.get(body);
    return v === undefined ? whole : v;
  });
}
