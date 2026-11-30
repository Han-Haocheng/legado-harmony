/**
 * CoverAlbum —— 上游 domain/model/CoverAlbum.kt（25 行，4 个 data class）逐项复刻。
 *
 * 形态差异：data class -> 带只读字段与默认值构造参数的类；String? -> string | null。
 * CoverAlbumImageInput.openStream: () -> InputStream 没有鸿蒙等价物（本端选图拿到的是 uri，
 * 要经 fileIo 打开），按本仓 C 类替身写为 openStream: () => Promise<Uint8Array>：
 *   可证范围：调用方给出「打开即得整段图片字节」的异步读取；
 *   失效范围：丢失上游 InputStream 的流式/随机读能力（大图会一次性读入内存）。
 * 注意：domain/usecase/CoverAlbumUseCase.ets 内联声明过同名 4 个类，本文件是规范定义，
 * 该 usecase 文件应改为 import 本文件（跨域改动留给 gate-impl，本文件不代改）。
 */
export class CoverAlbumImage {
  readonly id: string;
  readonly fileName: string;
  readonly path: string;

  constructor(id: string, fileName: string, path: string) {
    this.id = id;
    this.fileName = fileName;
    this.path = path;
  }
}

export class CoverAlbum {
  readonly id: string;
  readonly name: string;
  readonly lightImages: CoverAlbumImage[];
  readonly darkImages: CoverAlbumImage[];

  constructor(id: string, name: string, lightImages: CoverAlbumImage[], darkImages: CoverAlbumImage[]) {
    this.id = id;
    this.name = name;
    this.lightImages = lightImages;
    this.darkImages = darkImages;
  }
}

export class CoverAlbumSelection {
  readonly albumId: string | null;

  constructor(albumId: string | null = null) {
    this.albumId = albumId;
  }
}

export class CoverAlbumImageInput {
  readonly displayName: string;
  /** 上游 openStream: () -> InputStream；本端见文件头 C 类替身说明 */
  readonly openStream: () => Promise<Uint8Array>;

  constructor(displayName: string, openStream: () => Promise<Uint8Array>) {
    this.displayName = displayName;
    this.openStream = openStream;
  }
}
