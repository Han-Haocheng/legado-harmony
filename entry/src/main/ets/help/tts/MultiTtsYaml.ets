import { MultiTtsPackError, MultiTtsErrorCode } from '../../model/tts/MultiTtsModels';

/**
 * MultiTTS 语音包用的**手写逐行 YAML 子集解析器**（不引任何 YAML 库）。
 *
 * 为什么不引库：包里的文件带 `!!org.nobody.multitts.tts.*` 全局标签，通用解析器按未知类型直接抛错
 * （上游 legado 侧 help/readaloud/cast/VoicePoolTransfer.kt:453 已说明同一件事；本机 SnakeYAML 2.6
 * 实测默认 `Global tag is not allowed`）。所以四个文件都逐行读。
 *
 * 覆盖的 YAML 子集（只覆盖这四类文件实际用到的语法，超出即显式报错，不静默吞）：
 *   - 文档级 `!!tag` 独占一行；序列项 `- !!tag`；
 *   - 映射 key: value / key:（子块）/ 序列项 `- key: value`（后续同缩进字段续写）；
 *   - 块标量 `|` `|-` `|+` `>` `>-` `>+`（含缩进剥离与 chomping）；
 *   - 标量：纯量、单引号（`''` 转义）、双引号（\\ \" \n \t \r \uXXXX）、null/~、空串、空映射/空序列；
 *   - 注释 `#`（行首、或前面有空白）、空行、\r\n。
 * 不支持：锚点/别名/非空流式集合/多文档/制表符缩进；命中即 E_MALFORMED。
 */

/** 节点种类（静态常量而不是 enum：golden 走 Node 的 strip-only 模式，enum 会生成代码）。 */
export class MultiTtsYamlKind {
  static readonly Scalar: number = 0;
  static readonly Mapping: number = 1;
  static readonly Sequence: number = 2;
}

export class MultiTtsYamlEntry {
  key: string = '';
  node: MultiTtsYamlNode;

  constructor(key: string, node: MultiTtsYamlNode) {
    this.key = key;
    this.node = node;
  }
}

export class MultiTtsYamlNode {
  kind: number = MultiTtsYamlKind.Scalar;
  tag: string | null = null;
  scalar: string | null = null;
  entries: MultiTtsYamlEntry[] = [];
  items: MultiTtsYamlNode[] = [];
  line: number = 0;

  static ofScalar(value: string | null, line: number): MultiTtsYamlNode {
    const node = new MultiTtsYamlNode();
    node.kind = MultiTtsYamlKind.Scalar;
    node.scalar = value;
    node.line = line;
    return node;
  }

  static ofMapping(line: number): MultiTtsYamlNode {
    const node = new MultiTtsYamlNode();
    node.kind = MultiTtsYamlKind.Mapping;
    node.line = line;
    return node;
  }

  static ofSequence(line: number): MultiTtsYamlNode {
    const node = new MultiTtsYamlNode();
    node.kind = MultiTtsYamlKind.Sequence;
    node.line = line;
    return node;
  }

  get(key: string): MultiTtsYamlNode | null {
    for (const entry of this.entries) {
      if (entry.key === key) return entry.node;
    }
    return null;
  }
}

interface MultiTtsYamlToken {
  index: number;
  indent: number;
  content: string;
}

export class MultiTtsYamlParser {
  private lines: string[] = [];
  private pos: number = 0;

  parse(text: string): MultiTtsYamlNode {
    this.lines = text.split('\n');
    this.pos = 0;
    const first = this.nextContent();
    if (first < 0) return MultiTtsYamlNode.ofMapping(1);
    let tag: string | null = null;
    const content = this.contentAt(first);
    if (content.startsWith('!!') && this.readTag(content) === content) {
      tag = content;
      this.pos = first + 1;
    }
    const node = this.parseNodeAt(0);
    const result = node === null ? MultiTtsYamlNode.ofMapping(1) : node;
    result.tag = tag;
    return result;
  }

  private indentAt(index: number): number {
    const raw = this.lines[index];
    let n = 0;
    while (n < raw.length && raw.charAt(n) === ' ') n++;
    return n;
  }

  private contentAt(index: number): string {
    const raw = this.lines[index].replace(/\r$/, '');
    return raw.slice(this.indentAt(index)).replace(/\s+$/, '');
  }

  private isContent(index: number): boolean {
    const content = this.contentAt(index);
    if (content.length === 0) return false;
    return !content.startsWith('#');
  }

  private nextContent(): number {
    let i = this.pos;
    while (i < this.lines.length) {
      if (this.isContent(i)) return i;
      i++;
    }
    return -1;
  }

  private readTag(content: string): string {
    let end = 2;
    while (end < content.length && 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$.'.indexOf(content.charAt(end)) >= 0) {
      end++;
    }
    return content.slice(0, end);
  }

  private checkTag(content: string, line: number): void {
    if (!content.startsWith('!!')) return;
    const tag = this.readTag(content);
    if (content.slice(tag.length).trim().length !== 0) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, 'tag must stand alone (line ' + line + ')');
    }
  }

  private parseNodeAt(minIndent: number): MultiTtsYamlNode | null {
    const index = this.nextContent();
    if (index < 0) return null;
    const indent = this.indentAt(index);
    if (indent < minIndent) return null;
    const content = this.contentAt(index);
    if (this.isSequenceItem(content)) return this.parseSequence(indent);
    return this.parseMapping(indent);
  }

  private isSequenceItem(content: string): boolean {
    return content === '-' || content.startsWith('- ');
  }

  private parseSequence(indent: number): MultiTtsYamlNode {
    const node = MultiTtsYamlNode.ofSequence(this.nextContent() + 1);
    while (true) {
      const index = this.nextContent();
      if (index < 0) break;
      if (this.indentAt(index) !== indent) break;
      const content = this.contentAt(index);
      if (!this.isSequenceItem(content)) break;
      const rest = content === '-' ? '' : content.slice(2).trim();
      this.pos = index + 1;
      let item: MultiTtsYamlNode | null = null;
      let itemTag: string | null = null;
      if (rest.startsWith('!!')) {
        this.checkTag(rest, index + 1);
        itemTag = rest;
        item = this.parseChildBlock(indent);
      } else if (rest.length === 0) {
        item = this.parseChildBlock(indent);
      } else if (this.keyColon(rest) >= 0) {
        const mapping = MultiTtsYamlNode.ofMapping(index + 1);
        this.fillEntry(mapping, rest, indent, index + 1);
        const next = this.nextContent();
        if (next >= 0 && this.indentAt(next) > indent && !this.isSequenceItem(this.contentAt(next))) {
          this.fillMapping(mapping, this.indentAt(next));
        }
        item = mapping;
      } else {
        item = MultiTtsYamlNode.ofScalar(this.scalarValue(rest), index + 1);
      }
      if (item === null) item = MultiTtsYamlNode.ofMapping(index + 1);
      if (itemTag !== null && item.tag === null) item.tag = itemTag;
      node.items.push(item);
    }
    return node;
  }

  private parseMapping(indent: number): MultiTtsYamlNode {
    const node = MultiTtsYamlNode.ofMapping(this.nextContent() + 1);
    this.fillMapping(node, indent);
    return node;
  }

  private fillMapping(node: MultiTtsYamlNode, indent: number): void {
    while (true) {
      const index = this.nextContent();
      if (index < 0) break;
      if (this.indentAt(index) !== indent) break;
      const content = this.contentAt(index);
      if (this.isSequenceItem(content)) break;
      if (content.startsWith('!!')) break;
      if (this.keyColon(content) < 0) {
        throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, 'expected "key:" (line ' + (index + 1) + ')');
      }
      this.pos = index + 1;
      this.fillEntry(node, content, indent, index + 1);
    }
  }

  private fillEntry(node: MultiTtsYamlNode, content: string, indent: number, line: number): void {
    const colon = this.keyColon(content);
    if (colon < 0) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, 'expected "key:" (line ' + line + ')');
    }
    const key = content.slice(0, colon).trim();
    const rest = content.slice(colon + 1).trim();
    let value: MultiTtsYamlNode | null;
    if (this.blockIndicator(rest) !== null) {
      value = MultiTtsYamlNode.ofScalar(this.readBlockScalar(indent, rest), line);
    } else if (rest.length === 0) {
      value = this.parseChildBlock(indent);
    } else if (rest === '{}') {
      value = MultiTtsYamlNode.ofMapping(line);
    } else if (rest === '[]') {
      value = MultiTtsYamlNode.ofSequence(line);
    } else {
      value = MultiTtsYamlNode.ofScalar(this.scalarValue(rest), line);
    }
    node.entries.push(new MultiTtsYamlEntry(key, value === null ? MultiTtsYamlNode.ofScalar(null, line) : value));
  }

  private parseChildBlock(parentIndent: number): MultiTtsYamlNode | null {
    const index = this.nextContent();
    if (index < 0) return null;
    const indent = this.indentAt(index);
    const content = this.contentAt(index);
    if (this.isSequenceItem(content) && indent >= parentIndent) return this.parseSequence(indent);
    if (indent > parentIndent) return this.parseNodeAt(indent);
    return null;
  }

  /**
   * 找 "key:" 的那个冒号：冒号后必须是空白或行尾（YAML 的映射键判据），键非空且不含空白。
   * 键允许非 ASCII（voice_pool.yaml 的顶层分组名就是中文）；`https://…` 这种冒号后跟 `/` 的不算键。
   */
  private keyColon(content: string): number {
    for (let i = 0; i < content.length; i++) {
      if (content.charAt(i) !== ':') continue;
      const next = i + 1 < content.length ? content.charAt(i + 1) : '';
      if (next !== '' && next !== ' ' && next !== '\t') continue;
      const key = content.slice(0, i);
      if (key.length === 0 || /\s/.test(key)) continue;
      return i;
    }
    return -1;
  }

  private blockIndicator(rest: string): string | null {
    if (/^[|>][+-]?$/.test(rest)) return rest;
    return null;
  }

  private readBlockScalar(parentIndent: number, indicator: string): string {
    const collected: string[] = [];
    let contentIndent = -1;
    let i = this.pos;
    while (i < this.lines.length) {
      const raw = this.lines[i].replace(/\r$/, '');
      if (raw.trim().length === 0) {
        collected.push('');
        i++;
        continue;
      }
      const indent = this.indentAt(i);
      if (indent <= parentIndent) break;
      if (contentIndent < 0) contentIndent = indent;
      collected.push(raw.length > contentIndent ? raw.slice(contentIndent) : '');
      i++;
    }
    this.pos = i;
    while (collected.length > 0 && collected[collected.length - 1].length === 0) collected.pop();
    const folded = indicator.charAt(0) === '>';
    let body = '';
    if (folded) {
      for (let k = 0; k < collected.length; k++) {
        if (k > 0) body += collected[k].length === 0 ? '\n' : ' ';
        body += collected[k];
      }
    } else {
      body = collected.join('\n');
    }
    const chomp = indicator.length > 1 ? indicator.charAt(1) : '';
    if (chomp === '-' || body.length === 0) return body;
    return body + '\n';
  }

  private scalarValue(text: string): string | null {
    if (text === 'null' || text === '~') return null;
    if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
      return this.unquoteDouble(text.slice(1, text.length - 1));
    }
    if (text.length >= 2 && text.startsWith("'") && text.endsWith("'")) {
      return text.slice(1, text.length - 1).replace(/''/g, "'");
    }
    if (/^[&*]/.test(text)) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, 'anchors are not supported: ' + text);
    }
    const hash = this.inlineCommentAt(text);
    const plain = hash < 0 ? text : text.slice(0, hash);
    return plain.replace(/\s+$/, '');
  }

  private inlineCommentAt(text: string): number {
    for (let i = 1; i < text.length; i++) {
      if (text.charAt(i) === '#' && (text.charAt(i - 1) === ' ' || text.charAt(i - 1) === '\t')) return i;
    }
    return -1;
  }

  private unquoteDouble(body: string): string {
    let out = '';
    let i = 0;
    while (i < body.length) {
      const c = body.charAt(i);
      if (c !== '\\' || i + 1 >= body.length) {
        out += c;
        i++;
        continue;
      }
      const next = body.charAt(i + 1);
      if (next === 'n') {
        out += '\n';
      } else if (next === 't') {
        out += '\t';
      } else if (next === 'r') {
        out += '\r';
      } else if (next === 'u' && i + 5 < body.length) {
        out += String.fromCharCode(parseInt(body.slice(i + 2, i + 6), 16));
        i += 6;
        continue;
      } else {
        out += next;
      }
      i += 2;
    }
    return out;
  }
}

/** 包内四个 yaml 的固定顺序（engines 决定「未知引擎」判据）。 */
export const MULTITTS_YAML_FILES: string[] = ['engines.yaml', 'config.yaml', 'voice_pool.yaml', 'roles.yaml'];

/** 允许的全局标签白名单；其余标签一律 E_UNKNOWN_TAG（不静默丢）。 */
export const MULTITTS_KNOWN_TAGS: string[] = [
  '!!org.nobody.multitts.tts.engine.EngineConfig',
  '!!org.nobody.multitts.tts.speaker.Speaker',
  '!!org.nobody.multitts.tts.role.VoiceItem',
  '!!org.nobody.multitts.tts.role.RoleConfig',
];

/** 按行扫第一个不认识的 !! 标签；命中返回 `<tag> (line N)`，否则 null。 */
export function scanUnknownTag(text: string): string | null {
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const trimmed = lines[i].replace(/\r$/, '').trim();
    if (trimmed.startsWith('#')) continue;
    const at = trimmed.indexOf('!!');
    if (at < 0) continue;
    let end = at + 2;
    while (end < trimmed.length && 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$.'.indexOf(trimmed.charAt(end)) >= 0) {
      end++;
    }
    const tag = trimmed.slice(at, end);
    if (MULTITTS_KNOWN_TAGS.indexOf(tag) < 0) return tag + ' (line ' + (i + 1) + ')';
  }
  return null;
}

export class MultiTtsYaml {
  static parse(text: string): MultiTtsYamlNode {
    return new MultiTtsYamlParser().parse(text);
  }
}
