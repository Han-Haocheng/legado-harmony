/**
 * DomBridge 的类型声明：ArkTS 只看到单一名义类型 DomNode。
 * 运行时对象来自 htmlparser2 / css-select 的 DOM，字段一一对应；
 * 用非泛型声明避开 ArkTS 对 css-select 双泛型约束与联合类型的误报。
 */
export interface DomNode {
  /** 'root' | 'tag' | 'script' | 'style' | 'text' | 'comment' | 'cdata' | 'directive' */
  type: string;
  name: string;
  data: string;
  attribs: Record<string, string>;
  children: DomNode[];
  parent: DomNode | null;
  /** 由 parseHtmlNative 写入：根节点是否为 XML 解析模式（jsoup Parser.xmlParser） */
  xmlMode: boolean;
}

export declare function parseHtmlNative(html: string): DomNode;
export declare function selectAllNative(selector: string, nodes: DomNode | DomNode[], xmlMode: boolean): DomNode[];
