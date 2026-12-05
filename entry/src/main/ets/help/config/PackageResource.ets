import { fileIo as fs } from '@kit.CoreFileKit';

/**
 * 上游：app/src/main/java/io/legado/app/help/config/PackageResource.kt（173 行，同一文件含两个声明）
 *
 * 1:1：PackageResource 的字段名/顺序、PackageResourcePolicy 的常量名与取值、方法名/参数顺序/默认值逐字对齐；
 * require 的消息文本逐字保留。
 * 允许不同的部分（C 类）：File → 路径 string；canonicalFile 的符号链接规范化在鸿蒙侧未实现
 * （fileIo 无 realpath），改为「规范化 .. 后的前缀包含」判断。
 */
export class PackageResource {
  readonly alias: string;
  readonly path: string;
  readonly type: string;

  constructor(alias: string, path: string, type: string) {
    this.alias = alias;
    this.path = path;
    this.type = type;
  }
}

export class PackageResourcePolicy {
  static readonly ALIAS_PREFIX: string = 'asset://';
  static readonly TYPE_IMAGE: string = 'image';
  static readonly TYPE_FONT: string = 'font';
  static readonly MAX_RESOURCES: number = 512;
  static readonly MAX_IMAGE_BYTES: number = 64 * 1024 * 1024;
  static readonly MAX_FONT_BYTES: number = 32 * 1024 * 1024;
  static readonly MAX_SVG_BYTES: number = 4 * 1024 * 1024;
  static readonly MAX_TOTAL_BYTES: number = 256 * 1024 * 1024;

  private static readonly ALIAS_REGEX: RegExp = new RegExp('^[A-Za-z][A-Za-z0-9_.-]{0,63}$');
  private static readonly IMAGE_EXTENSIONS: string[] = ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp', 'svg'];
  private static readonly FONT_EXTENSIONS: string[] = ['ttf', 'otf'];
  private static readonly DRIVE_PREFIX: RegExp = new RegExp('^[A-Za-z]:.*');

  static normalize(resources: PackageResource[]): PackageResource[] {
    if (resources.length > PackageResourcePolicy.MAX_RESOURCES) {
      throw new Error('package contains too many resources');
    }
    const aliases: Set<string> = new Set<string>();
    const paths: Set<string> = new Set<string>();
    return resources.map((resource: PackageResource): PackageResource => {
      const alias: string = resource.alias.trim();
      if (!PackageResourcePolicy.ALIAS_REGEX.test(alias)) {
        throw new Error('invalid package resource alias: ' + alias);
      }
      if (aliases.has(alias.toLowerCase())) {
        throw new Error('duplicate package resource alias: ' + alias);
      }
      aliases.add(alias.toLowerCase());
      const path: string = PackageResourcePolicy.normalizePath(resource.path);
      if (paths.has(path.toLowerCase())) {
        throw new Error('duplicate package resource path: ' + path);
      }
      paths.add(path.toLowerCase());
      const type: string = resource.type.trim().toLowerCase();
      if (type !== PackageResourcePolicy.TYPE_IMAGE && type !== PackageResourcePolicy.TYPE_FONT) {
        throw new Error('unsupported package resource type: ' + type);
      }
      PackageResourcePolicy.requireExtension(path, type);
      return new PackageResource(alias, path, type);
    });
  }

  static validateFiles(root: string, resources: PackageResource[]): PackageResource[] {
    const normalized: PackageResource[] = PackageResourcePolicy.normalize(resources);
    let totalBytes: number = 0;
    for (const resource of normalized) {
      const file: string = PackageResourcePolicy.resolveRelativeFile(root, resource.path);
      if (!PackageResourcePolicy.isFile(file)) {
        throw new Error('package resource is missing: ' + resource.path);
      }
      PackageResourcePolicy.validateResolvedFile(file, resource.type, resource.path);
      totalBytes += fs.statSync(file).size;
      if (totalBytes > PackageResourcePolicy.MAX_TOTAL_BYTES) {
        throw new Error('package resources exceed the safety limit');
      }
    }
    return normalized;
  }

  static validateResolvedFile(file: string, type: string, label: string = ''): void {
    const name: string = label.length > 0 ? label : PackageResourcePolicy.fileName(file);
    const extension: string = PackageResourcePolicy.extensionOf(file);
    let maxBytes: number = PackageResourcePolicy.MAX_IMAGE_BYTES;
    if (type === PackageResourcePolicy.TYPE_FONT) {
      maxBytes = PackageResourcePolicy.MAX_FONT_BYTES;
    } else if (extension === 'svg') {
      maxBytes = PackageResourcePolicy.MAX_SVG_BYTES;
    }
    const size: number = PackageResourcePolicy.isFile(file) ? fs.statSync(file).size : 0;
    if (!PackageResourcePolicy.isFile(file) || size < 1 || size > maxBytes) {
      throw new Error('package resource is empty or too large: ' + name);
    }
    const header: number[] = PackageResourcePolicy.readHeader(file, 16);
    let valid: boolean;
    if (type === PackageResourcePolicy.TYPE_FONT) {
      valid = PackageResourcePolicy.startsWithInts(header, [0x00, 0x01, 0x00, 0x00])
        || PackageResourcePolicy.startsWithAscii(header, 'OTTO')
        || PackageResourcePolicy.startsWithAscii(header, 'ttcf');
    } else if (extension === 'png') {
      valid = PackageResourcePolicy.startsWithInts(header, [0x89, 0x50, 0x4e, 0x47]);
    } else if (extension === 'jpg' || extension === 'jpeg') {
      valid = PackageResourcePolicy.startsWithInts(header, [0xff, 0xd8]);
    } else if (extension === 'webp') {
      valid = PackageResourcePolicy.startsWithAscii(header, 'RIFF')
        && PackageResourcePolicy.startsWithAscii(header.slice(8, 12), 'WEBP');
    } else if (extension === 'gif') {
      valid = PackageResourcePolicy.startsWithAscii(header, 'GIF8');
    } else if (extension === 'bmp') {
      valid = PackageResourcePolicy.startsWithAscii(header, 'BM');
    } else if (extension === 'svg') {
      valid = PackageResourcePolicy.headText(file, 16).toLowerCase().indexOf('<svg') >= 0;
    } else {
      valid = false;
    }
    if (!valid) {
      throw new Error('package resource content does not match its type: ' + name);
    }
  }

  static resolve(root: string, resources: PackageResource[], reference: string | null, expectedType: string): string | null {
    const value: string = (reference === null ? '' : reference).trim();
    if (value.length === 0) return null;
    let path: string;
    if (value.toLowerCase().startsWith(PackageResourcePolicy.ALIAS_PREFIX.toLowerCase())) {
      const alias: string = value.substring(PackageResourcePolicy.ALIAS_PREFIX.length);
      let matched: PackageResource | null = null;
      for (const resource of resources) {
        if (resource.alias.toLowerCase() === alias.toLowerCase() && resource.type.toLowerCase() === expectedType.toLowerCase()) {
          matched = resource;
          break;
        }
      }
      if (matched === null) return null;
      path = matched.path;
    } else {
      const normalized: string | null = PackageResourcePolicy.normalizePathOrNull(value);
      if (normalized === null) return null;
      path = normalized;
    }
    PackageResourcePolicy.requireExtension(path, expectedType);
    try {
      const file: string = PackageResourcePolicy.resolveRelativeFile(root, path);
      return PackageResourcePolicy.isFile(file) ? file : null;
    } catch (error) {
      return null;
    }
  }

  static normalizePath(value: string): string {
    const normalized: string | null = PackageResourcePolicy.normalizePathOrNull(value);
    if (normalized === null) {
      throw new Error('invalid package resource path');
    }
    return normalized;
  }

  static isSafeReference(value: string): boolean {
    const reference: string = value.trim();
    if (reference.toLowerCase().startsWith(PackageResourcePolicy.ALIAS_PREFIX.toLowerCase())) {
      return PackageResourcePolicy.ALIAS_REGEX.test(reference.substring(PackageResourcePolicy.ALIAS_PREFIX.length));
    }
    return PackageResourcePolicy.normalizePathOrNull(reference) !== null;
  }

  private static normalizePathOrNull(value: string): string | null {
    const path: string = value.trim().replace(/\\/g, '/');
    if (path.length === 0 || path.startsWith('/') || PackageResourcePolicy.DRIVE_PREFIX.test(path)) return null;
    if (path.indexOf('?') >= 0 || path.indexOf('#') >= 0 || path.indexOf('\u0000') >= 0) return null;
    const segments: string[] = path.split('/');
    for (const segment of segments) {
      if (segment.length === 0 || segment === '.' || segment === '..') return null;
    }
    const first: string = segments[0].toLowerCase();
    if (first !== 'assets' && first !== 'images') return null;
    return segments.join('/');
  }

  private static resolveRelativeFile(root: string, path: string): string {
    const canonicalRoot: string = PackageResourcePolicy.canonicalize(root);
    const file: string = PackageResourcePolicy.canonicalize(canonicalRoot + '/' + path);
    if (!file.startsWith(canonicalRoot + '/') || file === canonicalRoot) {
      throw new Error('package resource escapes its root');
    }
    return file;
  }

  private static requireExtension(path: string, type: string): void {
    const index: number = path.lastIndexOf('.');
    const extension: string = index < 0 ? '' : path.substring(index + 1).toLowerCase();
    const allowed: string[] = type === PackageResourcePolicy.TYPE_FONT
      ? PackageResourcePolicy.FONT_EXTENSIONS
      : PackageResourcePolicy.IMAGE_EXTENSIONS;
    if (allowed.indexOf(extension) < 0) {
      throw new Error('unsupported package resource file: ' + path);
    }
  }

  private static canonicalize(path: string): string {
    const parts: string[] = path.replace(/\\/g, '/').split('/');
    const stack: string[] = [];
    for (const part of parts) {
      if (part.length === 0 || part === '.') continue;
      if (part === '..') {
        if (stack.length > 0) stack.pop();
        continue;
      }
      stack.push(part);
    }
    return '/' + stack.join('/');
  }

  private static fileName(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index < 0 ? path : path.substring(index + 1);
  }

  private static extensionOf(path: string): string {
    const name: string = PackageResourcePolicy.fileName(path);
    const index: number = name.lastIndexOf('.');
    return index < 0 ? '' : name.substring(index + 1).toLowerCase();
  }

  private static isFile(path: string): boolean {
    try {
      return fs.accessSync(path) && fs.statSync(path).isFile();
    } catch (error) {
      return false;
    }
  }

  private static readHeader(file: string, length: number): number[] {
    const handle: fs.File = fs.openSync(file, fs.OpenMode.READ_ONLY);
    try {
      const buffer: ArrayBuffer = new ArrayBuffer(length);
      const read: number = fs.readSync(handle.fd, buffer);
      const bytes: Uint8Array = new Uint8Array(buffer);
      const result: number[] = [];
      for (let i = 0; i < Math.min(read, length); i++) {
        result.push(bytes[i]);
      }
      return result;
    } finally {
      fs.closeSync(handle);
    }
  }

  private static headText(file: string, lines: number): string {
    const text: string = fs.readTextSync(file);
    return text.split('\n').slice(0, lines).join('\n');
  }

  private static startsWithInts(data: number[], values: number[]): boolean {
    if (data.length < values.length) return false;
    for (let i = 0; i < values.length; i++) {
      if ((data[i] & 0xff) !== values[i]) return false;
    }
    return true;
  }

  private static startsWithAscii(data: number[], value: string): boolean {
    const values: number[] = [];
    for (let i = 0; i < value.length; i++) {
      values.push(value.charCodeAt(i) & 0xff);
    }
    return PackageResourcePolicy.startsWithInts(data, values);
  }
}
