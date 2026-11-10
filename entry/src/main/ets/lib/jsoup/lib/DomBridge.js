// DomBridge：ArkTS 与 htmlparser2 / css-select 之间的薄门面（不含业务逻辑）。
// 1) 用 JS 承担两件 ArkTS 侧难写的事：解析选项、选择器兼容（jsoup 的 :eq/:gt/:lt 与 [attr~=regex]）；
// 2) 用非泛型 d.ts 把节点暴露成单一名义类型 DomNode，避开 ArkTS 对联合类型/双泛型约束的误报
//    （与 .refs/ohpm-spike 已验证的 css-select 门面同一做法：不改包源码，只包一层）。
import { parseDocument } from '@ohos/htmlparser2';
import { selectAll as cssSelectAll } from 'css-select';

const XML_RE = /xml/i;

function siblings(node) {
  const parent = node === null || node === undefined ? null : node.parent;
  if (parent === null || parent === undefined || parent.children === undefined) return null;
  return parent.children;
}

/** jsoup Element.elementSiblingIndex()：只数元素兄弟 */
function elementSiblingIndex(node) {
  const list = siblings(node);
  if (list === null) return 0;
  let n = 0;
  for (let i = 0; i < list.length; i++) {
    if (list[i] === node) return n;
    if (list[i] !== null && (list[i].type === 'tag' || list[i].type === 'script' || list[i].type === 'style')) n++;
  }
  return n;
}

// jsoup 的 [attr~=regex] 是正则匹配；css-select 的 ~= 是 CSS 分词匹配。
// 对只由字面量交替组成的正则（书源里的绝大多数）改写为 :is([attr*=a],[attr*=b])。
const TILDE_RE = /\[([^\[\]~|^$*!]+?)~=([^\[\]]+?)\]/g;

function normalizeSelector(selector) {
  return selector.replace(TILDE_RE, (whole, attr, re) => {
    const parts = re.split('|').map((x) => x.trim()).filter((x) => x.length > 0);
    if (parts.length === 0) return '[' + attr + ']';
    const plain = parts.every((p) => !/[.*+?^$()\[\]{}\\]/.test(p));
    if (!plain) return '[' + attr + ']';
    if (parts.length === 1) return '[' + attr + '*=' + JSON.stringify(parts[0]) + ']';
    return ':is(' + parts.map((p) => '[' + attr + '*=' + JSON.stringify(p) + ']').join(',') + ')';
  });
}

const JSOUP_PSEUDOS = {
  eq: (elem, value) => elementSiblingIndex(elem) === Number(value),
  gt: (elem, value) => elementSiblingIndex(elem) > Number(value),
  lt: (elem, value) => elementSiblingIndex(elem) < Number(value),
};

function rootsOf(nodes) {
  if (Array.isArray(nodes)) return nodes;
  if (nodes.type === 'root') return nodes.children === undefined ? [] : nodes.children;
  return [nodes];
}

export function parseHtmlNative(html) {
  const text = String(html).replace(/^\uFEFF/, '');
  const isXml = text.toLowerCase().startsWith('<?xml');
  const doc = isXml
    ? parseDocument(text, { xmlMode: true })
    : parseDocument(text, {
      decodeEntities: true,
      lowerCaseTags: true,
      lowerCaseAttributeNames: true,
      recognizeSelfClosing: true,
    });
  doc.xmlMode = isXml;
  return doc;
}

export function selectAllNative(selector, nodes, xmlMode) {
  const options = {
    xmlMode: xmlMode === true,
    lowerCaseTags: false,
    lowerCaseAttributeNames: false,
    pseudos: JSOUP_PSEUDOS,
  };
  return cssSelectAll(normalizeSelector(selector), rootsOf(nodes), options);
}
