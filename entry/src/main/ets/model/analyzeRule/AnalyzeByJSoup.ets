/**
 * AnalyzeByJSoup —— 上游 model/analyzeRule/AnalyzeByJSoup.kt（521 行）的 TS 转写。
 * HTML 解析与 CSS 选择由 htmlparser2 + css-select 提供；取值语义（text/ownText/textNodes/
 * html/all/attr）与索引语法（.0 / .-1 / [0,2,-1] / [1:4] / [!0]）逐条对应上游。
 */
import { RuleAnalyzer } from './RuleAnalyzer';
import { AnyNode } from '../../lib/jsoup/Dom';
import { trimAscii } from '../../service/source/engine/Utils';
import {
  attrOf,
  childrenOf,
  dataOf,
  directTextNodes,
  elementsOuterHtml,
  isElement,
  isText,
  ownTextOf,
  parentOf,
  parseHtml,
  selectElements,
  selectInDocument,
  textOf,
} from '../../lib/jsoup/Dom';

type Elements = AnyNode[];

function normalizeWs(s: string): string {
  // jsoup StringUtil.normaliseWhitespace：空白折叠成单空格 + trim
  let out = '';
  let lastWasWhite = false;
  let reachedNonWhite = false;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    const isWs = c === 32 || c === 9 || c === 10 || c === 12 || c === 13 || c === 160;
    const invisible = c === 8203 || c === 173;
    if (isWs) {
      if (lastWasWhite) continue;
      out += ' ';
      lastWasWhite = true;
    } else if (!invisible) {
      out += s[i];
      lastWasWhite = false;
      reachedNonWhite = true;
    }
  }
  return out.trim();
}

function collectAll(root: AnyNode): AnyNode[] {
  const out: AnyNode[] = [];
  const walk = (node: AnyNode): void => {
    if (isElement(node)) out.push(node);
    for (const child of childrenOf(node)) walk(child);
  };
  walk(root);
  return out;
}

function classListOf(node: AnyNode): string[] {
  const raw = attrOf(node, 'class');
  if (raw === '') return [];
  return raw.split(/\s+/).filter((x) => x.length > 0);
}

/** jsoup Element.hasClass(className)：长度相等时整体比较，否则按空白分词比较（忽略大小写） */
function hasClass(node: AnyNode, className: string): boolean {
  const attr = attrOf(node, 'class');
  if (attr === '' || attr.length < className.length) return false;
  if (attr.length === className.length) return attr.toLowerCase() === className.toLowerCase();
  const parts = attr.split(/\s+/);
  for (const part of parts) {
    if (part.toLowerCase() === className.toLowerCase()) return true;
  }
  return false;
}

function removeNode(node: AnyNode): void {
  const p = parentOf(node);
  if (p === null || p === undefined) return;
  const arr = childrenOf(p);
  const idx = arr.indexOf(node);
  if (idx >= 0) arr.splice(idx, 1);
  node.parent = null;
}

export class AnalyzeByJSoup {
  private element: AnyNode;

  constructor(doc: Object) {
    this.element = AnalyzeByJSoup.parseContent(doc);
  }

  private static parseContent(doc: Object): AnyNode {
    if (isElement(doc)) return doc as AnyNode;
    // 上游 AnalyzeByJSoup.parse：doc 不是 Element 时走 doc.toString()。Elements.toString() 是
    // outerHtml()，所以数组也要按元素序列化；否则 setContent(getElement(init)) 解析到的是
    // "[object Object]" 而不是 HTML。
    const str: string = Array.isArray(doc) ? elementsOuterHtml(doc as AnyNode[]) : String(doc);
    return parseHtml(str);
  }

  getElements(rule: string): Elements {
    return this.getElementsFrom(this.element, rule);
  }

  getString(ruleStr: string): string | null {
    if (ruleStr.length === 0) return null;
    const list = this.getStringList(ruleStr);
    if (list.length === 0) return null;
    if (list.length === 1) return list[0];
    return list.join('\n');
  }

  getString0(ruleStr: string): string {
    const list = this.getStringList(ruleStr);
    return list.length === 0 ? '' : list[0];
  }

  getStringList(ruleStr: string): string[] {
    const textS: string[] = [];
    if (ruleStr.length === 0) return textS;
    const sourceRule = new JsoupSourceRule(ruleStr);
    if (sourceRule.elementsRule.length === 0) {
      textS.push(dataOf(this.element));
      return textS;
    }
    const ruleAnalyzes = new RuleAnalyzer(sourceRule.elementsRule);
    const ruleStrS = ruleAnalyzes.splitRule('&&', '||', '%%');
    const results: string[][] = [];
    for (const ruleStrX of ruleStrS) {
      let temp: string[] | null;
      if (sourceRule.isCss) {
        const lastIndex = ruleStrX.lastIndexOf('@');
        const selector = lastIndex < 0 ? ruleStrX : ruleStrX.substring(0, lastIndex);
        const last = lastIndex < 0 ? '' : ruleStrX.substring(lastIndex + 1);
        temp = this.getResultLast(this.select(selector), last);
      } else {
        temp = this.getResultList(ruleStrX);
      }
      if (temp !== null && temp.length > 0) {
        results.push(temp);
        if (ruleAnalyzes.elementsType === '||') break;
      }
    }
    if (results.length > 0) {
      if (ruleAnalyzes.elementsType === '%%') {
        for (let i = 0; i < results[0].length; i++) {
          for (const temp of results) {
            if (i < temp.length) textS.push(temp[i]);
          }
        }
      } else {
        for (const temp of results) for (const item of temp) textS.push(item);
      }
    }
    return textS;
  }

  private select(selector: string): Elements {
    const root = this.element;
    if (root !== null && root !== undefined && root.type === 'root') {
      return selectInDocument(root, selector);
    }
    return selectElements(root, selector);
  }

  private getElementsFrom(temp: AnyNode | null, rule: string): Elements {
    if (temp === null || temp === undefined || rule.length === 0) return [];
    const elements: Elements = [];
    const sourceRule = new JsoupSourceRule(rule);
    const ruleAnalyzes = new RuleAnalyzer(sourceRule.elementsRule);
    const ruleStrS = ruleAnalyzes.splitRule('&&', '||', '%%');
    const elementsList: Elements[] = [];
    if (sourceRule.isCss) {
      for (const ruleStr of ruleStrS) {
        const tempS = selectElements(temp, ruleStr);
        elementsList.push(tempS);
        if (tempS.length > 0 && ruleAnalyzes.elementsType === '||') break;
      }
    } else {
      for (const ruleStr of ruleStrS) {
        const rsRule = new RuleAnalyzer(ruleStr);
        rsRule.trim();
        const rs = rsRule.splitRule('@');
        let el: Elements;
        if (rs.length > 1) {
          el = [temp];
          for (const rl of rs) {
            const es: Elements = [];
            for (const et of el) {
              for (const found of this.getElementsFrom(et, rl)) es.push(found);
            }
            el = es;
          }
        } else {
          el = new ElementsSingle().getElementsSingle(temp, ruleStr);
        }
        elementsList.push(el);
        if (el.length > 0 && ruleAnalyzes.elementsType === '||') break;
      }
    }
    if (elementsList.length > 0) {
      if (ruleAnalyzes.elementsType === '%%') {
        for (let i = 0; i < elementsList[0].length; i++) {
          for (const es of elementsList) {
            if (i < es.length) elements.push(es[i]);
          }
        }
      } else {
        for (const es of elementsList) for (const item of es) elements.push(item);
      }
    }
    return elements;
  }

  private getResultList(ruleStr: string): string[] | null {
    if (ruleStr.length === 0) return null;
    let elements: Elements = [this.element];
    const rule = new RuleAnalyzer(ruleStr);
    rule.trim();
    const rules = rule.splitRule('@');
    const last = rules.length - 1;
    for (let i = 0; i < last; i++) {
      const es: Elements = [];
      for (const elt of elements) {
        for (const found of new ElementsSingle().getElementsSingle(elt, rules[i])) es.push(found);
      }
      elements = es;
    }
    if (elements.length === 0) return null;
    return this.getResultLast(elements, rules[last]);
  }

  private getResultLast(elements: Elements, lastRule: string): string[] {
    const textS: string[] = [];
    if (lastRule === 'text') {
      for (const element of elements) {
        const text = textOf(element);
        if (text.length > 0) textS.push(text);
      }
    } else if (lastRule === 'textNodes') {
      for (const element of elements) {
        const tn: string[] = [];
        for (const item of directTextNodes(element)) {
          const text = trimAscii(normalizeWs(item));
          if (text.length > 0) tn.push(text);
        }
        if (tn.length > 0) textS.push(tn.join('\n'));
      }
    } else if (lastRule === 'ownText') {
      for (const element of elements) {
        const text = ownTextOf(element);
        if (text.length > 0) textS.push(text);
      }
    } else if (lastRule === 'html') {
      for (const element of elements) {
        for (const s of selectElements(element, 'script')) removeNode(s);
        for (const s of selectElements(element, 'style')) removeNode(s);
      }
      const html = elementsOuterHtml(elements);
      if (html.length > 0) textS.push(html);
    } else if (lastRule === 'all') {
      textS.push(elementsOuterHtml(elements));
    } else {
      for (const element of elements) {
        const url = attrOf(element, lastRule);
        if (url === '' || textS.indexOf(url) >= 0) continue;
        textS.push(url);
      }
    }
    return textS;
  }
}

class JsoupSourceRule {
  isCss: boolean = false;
  elementsRule: string;
  constructor(ruleStr: string) {
    if (ruleStr.toLowerCase().startsWith('@css:')) {
      this.isCss = true;
      this.elementsRule = ruleStr.substring(5).trim();
    } else {
      this.elementsRule = ruleStr;
    }
  }
}

export class ElementsSingle {
  split: string = '.';
  beforeRule: string = '';
  indexDefault: number[] = [];
  indexes: ((number | null)[] | number)[] = [];

  getElementsSingle(temp: AnyNode, rule: string): Elements {
    this.findIndexSet(rule);
    let elements: Elements;
    if (this.beforeRule.length === 0) {
      elements = childrenOf(temp).filter((n) => isElement(n));
    } else {
      const rules = this.beforeRule.split('.');
      if (rules[0] === 'children') {
        elements = childrenOf(temp).filter((n) => isElement(n));
      } else if (rules[0] === 'class') {
        elements = collectAll(temp).filter((n) => hasClass(n, rules[1]));
      } else if (rules[0] === 'tag') {
        elements = collectAll(temp).filter((n) => String(n.name).toLowerCase() === String(rules[1]).toLowerCase());
      } else if (rules[0] === 'id') {
        elements = collectAll(temp).filter((n) => attrOf(n, 'id') === rules[1]);
      } else if (rules[0] === 'text') {
        const needle = String(rules[1]).toLowerCase();
        elements = collectAll(temp).filter((n) => ownTextOf(n).toLowerCase().indexOf(needle) >= 0);
      } else {
        elements = selectElements(temp, this.beforeRule);
      }
    }

    const len = elements.length;
    const lastIndexes = this.indexDefault.length - 1 !== -1 ? this.indexDefault.length - 1 : this.indexes.length - 1;
    const indexSet: Set<number> = new Set<number>();

    if (this.indexes.length === 0) {
      for (let ix = lastIndexes; ix >= 0; ix--) {
        const it = this.indexDefault[ix];
        if (it >= 0 && it < len) indexSet.add(it);
        else if (it < 0 && len >= -it) indexSet.add(it + len);
      }
    } else {
      for (let ix = lastIndexes; ix >= 0; ix--) {
        const entry = this.indexes[ix];
        if (Array.isArray(entry)) {
          const range: (number | null)[] = entry as (number | null)[];
          const startX = range[0];
          const endX = range[1];
          // 原 TS 的 stepX 可能是 null（"[a:b]" 省略步长位时 curList[0] 为空）。
          // null 与 0 在后面的比较/算式里等价：null > 0 为假、null + len 等于 len，故统一按 0 处理。
          const stepRaw = range[2];
          const stepX: number = stepRaw === null || stepRaw === undefined ? 0 : stepRaw;
          let start = startX === null || startX === undefined ? 0 : startX;
          if (start < 0) start += len;
          let end = endX === null || endX === undefined ? len - 1 : endX;
          if (end < 0) end += len;
          if ((start < 0 && end < 0) || (start >= len && end >= len)) continue;
          if (start >= len) start = len - 1;
          else if (start < 0) start = 0;
          if (end >= len) end = len - 1;
          else if (end < 0) end = 0;
          if (start === end || stepX >= len) {
            indexSet.add(start);
            continue;
          }
          const step = stepX > 0 ? stepX : (-stepX < len ? stepX + len : 1);
          if (end > start) {
            for (let v = start; v <= end; v += step) indexSet.add(v);
          } else {
            for (let v = start; v >= end; v -= step) indexSet.add(v);
          }
        } else {
          const it = entry as number;
          if (it >= 0 && it < len) indexSet.add(it);
          else if (it < 0 && len >= -it) indexSet.add(it + len);
        }
      }
    }

    if (this.split === '!') {
      const keep: Elements = [];
      for (let i = 0; i < elements.length; i++) if (!indexSet.has(i)) keep.push(elements[i]);
      elements = keep;
    } else if (this.split === '.') {
      const es: Elements = [];
      for (const pcInt of indexSet) {
        if (pcInt >= 0 && pcInt < elements.length) es.push(elements[pcInt]);
      }
      elements = es;
    }
    return elements;
  }

  private findIndexSet(rule: string): void {
    const rus = rule.trim();
    if (rus.length === 0) {
      this.split = ' ';
      this.beforeRule = rus;
      return;
    }
    let len = rus.length;
    let curInt: number | null = null;
    let curMinus = false;
    const curList: (number | null)[] = [];
    let l = '';
    const head = rus[rus.length - 1] === ']';
    if (head) {
      len = len - 1;
      while (true) {
        const checked = len;
        if (!(checked >= 0)) break;
        len = checked - 1;
        let rl = rus[len];
        if (rl === ' ') continue;
        if (rl >= '0' && rl <= '9') {
          l = rl + l;
        } else if (rl === '-') {
          curMinus = true;
        } else {
          curInt = l.length === 0 ? null : (curMinus ? -parseInt(l, 10) : parseInt(l, 10));
          if (rl === ':') {
            curList.push(curInt);
          } else {
            if (curList.length === 0) {
              if (curInt === null) break;
              this.indexes.push(curInt);
            } else {
              this.indexes.push([
                curInt,
                curList[curList.length - 1],
                curList.length === 2 ? curList[0] : 1,
              ]);
              curList.length = 0;
            }
            if (rl === '!') {
              this.split = '!';
              do {
                len = len - 1;
                rl = rus[len];
              } while (len > 0 && rl === ' ');
            }
            if (rl === '[') {
              this.beforeRule = rus.substring(0, len);
              return;
            }
            if (rl !== ',') break;
          }
          l = '';
          curMinus = false;
        }
      }
    } else {
      while (true) {
        const checked = len;
        if (!(checked >= 0)) break;
        len = checked - 1;
        const rl = rus[len];
        if (rl === ' ') continue;
        if (rl >= '0' && rl <= '9') {
          l = rl + l;
        } else if (rl === '-') {
          curMinus = true;
        } else {
          if (rl === '!' || rl === '.' || rl === ':') {
            this.indexDefault.push(curMinus ? -parseInt(l, 10) : parseInt(l, 10));
            if (rl !== ':') {
              this.split = rl;
              this.beforeRule = rus.substring(0, len);
              return;
            }
          } else break;
          l = '';
          curMinus = false;
        }
      }
    }
    this.split = ' ';
    this.beforeRule = rus;
  }
}
