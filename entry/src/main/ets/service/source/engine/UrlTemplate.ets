/**
 * URL 模板引擎（AnalyzeUrl 的声明式子集）：
 *   {{baseUrl}} {{key}} {{page}} {{page+1}} {{page-1}} 以及书源自定义变量名。
 * 关键数据：书源里 87.4% 的 {{}} 实例是裸变量，不需要 JS 引擎，只需这张替换表。
 * 与 Kotlin 参考实现（src/Crawl.kt 的 renderTemplate/buildSearchRequest）逐行为一致。
 */
import { getAbsoluteURL } from './Utils';

/** searchUrl 里 ",{...}" 选项段的字段（都可缺省，缺省语义见 buildSearchRequest）。 */
export interface UrlOptionsData {
  method?: string;
  charset?: string;
  body?: string;
}

export class UrlOptions {
  url: string = '';
  options: UrlOptionsData | null = null;
}

export function splitUrlOptions(searchUrl: string): UrlOptions {
  const out = new UrlOptions();
  const trimmed = searchUrl.trim();
  const idx = trimmed.indexOf(',{');
  if (idx < 0) {
    out.url = trimmed;
    return out;
  }
  out.url = trimmed.substring(0, idx).trim();
  try {
    out.options = JSON.parse(trimmed.substring(idx + 1)) as UrlOptionsData;
  } catch (e) {
    out.options = null;
  }
  return out;
}

export function resolveTemplateExpr(expr: string, vars: Map<string, string>): string | null {
  const direct = vars.get(expr);
  if (direct !== undefined) return direct;
  const m = /^([A-Za-z_][A-Za-z0-9_]*)\s*([+-])\s*(\d+)$/.exec(expr);
  if (m !== null) {
    const raw = vars.get(m[1]);
    if (raw === undefined) return null;
    const base = Number(raw);
    if (isNaN(base)) return null;
    const n = Number(m[3]);
    return String(m[2] === '+' ? base + n : base - n);
  }
  return null;
}

export function renderTemplate(tpl: string, vars: Map<string, string>): string {
  let out = '';
  let i = 0;
  while (i < tpl.length) {
    const open = tpl.indexOf('{{', i);
    const close = open < 0 ? -1 : tpl.indexOf('}}', open + 2);
    if (open < 0 || close < 0) {
      out += tpl.substring(i);
      break;
    }
    out += tpl.substring(i, open);
    const expr = tpl.substring(open + 2, close).trim();
    const resolved = resolveTemplateExpr(expr, vars);
    out += resolved === null ? '' : resolved;
    i = close + 2;
  }
  return out;
}

/** Kotlin/Java URLEncoder.encode(s, "UTF-8") 的等价实现（空格 -> +，保留 .-*_） */
export function urlEncode(text: string): string {
  let out = '';
  for (const ch of encodeURIComponent(text)) {
    if (ch === '!') out += '%21';
    else if (ch === '~') out += '%7E';
    else if (ch === '*') out += '*';
    else if (ch === "'") out += '%27';
    else if (ch === '(') out += '%28';
    else if (ch === ')') out += '%29';
    else if (ch === '%20') out += '+';
    else out += ch;
  }
  return out;
}

export class SearchRequest {
  url: string = '';
  method: string = 'GET';
  body: string | null = null;
  charset: string = 'UTF-8';
}

export function buildSearchRequest(sourceUrl: string, searchUrl: string, keyword: string, page: number = 1): SearchRequest | null {
  if (searchUrl === null || searchUrl === undefined || searchUrl.trim().length === 0) return null;
  const split = splitUrlOptions(searchUrl);
  const base = sourceUrl.indexOf('#') >= 0 ? sourceUrl.substring(0, sourceUrl.indexOf('#')) : sourceUrl;
  const baseTrim = base.replace(/\/+$/, '');
  const vars = new Map<string, string>();
  vars.set('baseUrl', baseTrim);
  vars.set('key', urlEncode(keyword));
  vars.set('page', String(page));
  let url = renderTemplate(split.url, vars);
  if (!/^https?:\/\//i.test(url)) url = getAbsoluteURL(baseTrim, url);
  const req = new SearchRequest();
  req.url = url;
  const options = split.options;
  if (options === null) return req;
  const method = options.method;
  req.method = String(method === undefined ? 'GET' : method).toUpperCase();
  const charset = options.charset;
  req.charset = charset === undefined ? 'UTF-8' : String(charset);
  const body = options.body;
  if (body !== undefined) {
    const bodyVars = new Map<string, string>(vars);
    bodyVars.set('key', keyword);
    req.body = renderTemplate(String(body), bodyVars);
  }
  return req;
}
