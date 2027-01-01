// cases/manga-page-source-extract/src/oracle.mjs
// 独立 oracle（不复用产品实现）：按上游语义手写「<img> src 抽取 + getAbsoluteURL 绝对化 + distinctUntilChanged 去连续重复」的期望值。
//
// 上游出处（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）：
//   AppPattern.kt        imgPattern = Regex("<img[^>]*src=\"([^\"]*(?:\"[^>]+\})?)\"[^>]*>")
//   BookHelp.kt:352-359  flowImages：逐 match 取 groupValues[1]，空串 continue，NetworkUtils.getAbsoluteURL(chapter.url, src)
//   MangaChapterPageLoader.kt:33-35  load 的取页列表 = flowImages(...).distinctUntilChanged().toList()
//                        → kotlinx distinctUntilChanged 只去掉**连续重复**（与上一项比较，非全量去重）
//   NetworkUtils.kt:166-176  baseURL 为空 -> relativePath.trim()；否则 substringBefore(",") 后交 URL(base, rel)
//   NetworkUtils.kt:180-200  isAbsUrl/dataUrl/javascript 短路；URL(base, rel) 的 RFC 3986 解析；解析失败回落到 rel
//
// 输出 canonical results 形状 [{ scenario, results: [{ case, value }] }]，与 cases/_shared/runner.mjs
// 重放的 actual 同 shape，供 verify-fidelity --items results --field value 比对。

const IMG_PATTERN = new RegExp('<img[^>]*src="([^"]*(?:"[^>]+\\})?)"[^>]*>', 'g');

function isAbsUrl(s) { return /^https?:\/\//i.test(s); }
function isDataUrl(s) { return /^data:.*?;base64,/.test(s); }

function normPath(path) {
  const segs = path.split('/');
  const out = [];
  for (let i = 0; i < segs.length; i++) {
    const seg = segs[i];
    if (seg === '.') continue;
    if (seg === '..') { if (out.length > 1) out.pop(); continue; }
    out.push(seg);
  }
  let result = out.join('/');
  if (result.length === 0) result = '/';
  return result;
}

// Java URL.toString 对空 authority 的序列化：丢了 //（如 file:///a/b + d → file:/a/b/d；
// 证据：U6 golden c23 http:// + x → http:/x，与 Java 探针一致）。
function authPrefix(scheme, auth) {
  return auth.length > 0 ? scheme + '//' + auth : scheme;
}

// Java new URL(base, rel) 的 RFC 3986 §5 解析（oracle 侧独立手写，不看产品实现）。
function rfc3986Resolve(base, rel) {
  if (rel.length === 0) return base;
  const m = /^([a-z][a-z0-9+.\-]*:)\/(\/)?([^\/?#]*)?([^?#]*)(?:\?([^#]*))?(?:#(.*))?/i.exec(base);
  if (m === null) return rel;
  const scheme = m[1];
  const auth = m[3] || '';
  const basePath = m[4] || '';
  if (rel.startsWith('//')) return scheme + rel;
  if (/^[a-z][a-z0-9+.\-]*:/i.test(rel)) return rel;
  const q = rel.indexOf('?');
  const h = rel.indexOf('#');
  let end = rel.length;
  if (q >= 0 && q < end) end = q;
  if (h >= 0 && h < end) end = h;
  const path = rel.substring(0, end);
  const rest = rel.substring(end);
  if (path.startsWith('/')) return authPrefix(scheme, auth) + normPath(path) + rest;
  const dir = basePath.substring(0, basePath.lastIndexOf('/') + 1);
  return authPrefix(scheme, auth) + normPath(dir + path) + rest;
}

function getAbsoluteURL(base, relRaw) {
  const rel = relRaw.trim();
  if (base === null || base === undefined || base === '') return rel;
  if (isAbsUrl(rel)) return rel;
  if (isDataUrl(rel)) return rel;
  if (rel.startsWith('javascript')) return '';
  const baseNoOpt = base.indexOf(',') >= 0 ? base.substring(0, base.indexOf(',')) : base;
  return rfc3986Resolve(baseNoOpt, rel);
}

function flowImages(chapterUrl, content) {
  const out = [];
  IMG_PATTERN.lastIndex = 0;
  let m = IMG_PATTERN.exec(content);
  while (m !== null) {
    const src = m[1];
    if (src.length > 0) out.push(getAbsoluteURL(chapterUrl, src));
    m = IMG_PATTERN.exec(content);
  }
  return out;
}

// kotlinx.coroutines.flow.distinctUntilChanged：只过滤**相邻**重复，非全量去重（[A,B,A] 三项全留）。
function distinctUntilChanged(values) {
  return values.filter((u, i) => i === 0 || u !== values[i - 1]);
}

function esc(v) { return JSON.stringify(v === undefined ? null : v); }

const scenarios = [];
function scenario(name, chapterUrl, content, flag) {
  // 产品口径 = 上游 load 的取页列表：flowImages(...).distinctUntilChanged().toList()（kt:33-35）
  const urls = distinctUntilChanged(flowImages(chapterUrl, content));
  // 上游订阅侧对照列：同一条链（#375 修复后两列收敛，s02/s13 断言相等）
  const distinct = distinctUntilChanged(flowImages(chapterUrl, content));
  const results = [
    { case: 'urls', value: urls.map(esc).join('|') },
    { case: 'distinct', value: distinct.map(esc).join('|') },
    { case: 'n', value: String(urls.length) },
    { case: 'nd', value: String(distinct.length) }
  ];
  if (flag !== undefined) results.push({ case: 'flag', value: flag });
  scenarios.push({ scenario: name, results });
}

scenario('s01_mixed_relative', 'https://a.example.com/manga/ch1.html',
  '<img src="p1.jpg"><img src="/g/2.jpg"><img src="//cdn.example.net/3.jpg"><img src="https://z.example.com/4.jpg">');
scenario('s02_consecutive_dups', 'https://a.example.com/m/',
  '<img src="1.png"><img src="1.png"><img src="2.png"><img src="2.png"><img src="2.png"><img src="3.png">');
scenario('s03_quote_and_empty', 'https://a.example.com/m/',
  "<img src='x.png'><img data-src=\"y.png\"><img src=\"\"><img src=\"\" ><img src=\"z.png\">");
scenario('s04_trim_js_data', 'https://a.example.com/dir/list,{method:\"get\"}',
  '<img src="   a.png   "><img src="javascript:void(0)"><img src="data:image/png;base64,AA=="><img src="b.png">');
scenario('s05_empty_base', '',
  '<img src="   rel.png   ">');
scenario('s06_base_relative', 'ch1.html',
  '<img src="p.png">');
scenario('s07_attrs_after_src', 'https://a.example.com/m/',
  '<img src="a.png" class="x" alt="t"><img alt="\"quoted\"" src="b.png">');
scenario('s08_no_img', 'https://a.example.com/m/',
  '<p>纯文本</p><div>no images</div>', 'empty-underlying-content');
scenario('s09_case_and_query', 'https://a.example.com/m/',
  '<img src="HTTP://UP.example.com/a.png"><img src="p2.png?v=2">');
scenario('s10_file_base', 'file:///manga/ch1.html',
  '<img src="p.png"><img src="file:///abs/q.png">');
scenario('s11_multiline_tags', 'https://a.example.com/m/',
  '<img\nsrc="m1.png"\nclass="a">\n<img src="m2.png">');
scenario('s12_fragment_and_empty_rel', 'https://a.example.com/m/x.html#frag',
  '<img src=""><img src="n.png">');
scenario('s13_nonconsecutive_dups', 'https://a.example.com/m/',
  '<img src="1.png"><img src="2.png"><img src="1.png">');

process.stdout.write(JSON.stringify(scenarios));
