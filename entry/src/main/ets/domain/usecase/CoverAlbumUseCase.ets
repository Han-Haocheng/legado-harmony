/**
 * 上游 domain/usecase/CoverAlbumUseCase.kt（38 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/CoverAlbumGateway.kt 与 domain/model/CoverAlbum.kt 都未移植，
 * 本文件内联声明本用例用到的模型与端口。两处已知缺口：
 *  1. `albums` / `selection` 上游是 StateFlow，这里按「Flow→Promise」降级为一次性快照（UI 侧变更要等 gateway）；
 *  2. `CoverAlbumImageInput.openStream: () -> InputStream` 没有鸿蒙等价物（选图拿到的是 uri，要用 fileIo 打开），
 *     目前只保留 displayName 字段，等封面相册文件能力层落地再补。
 */

/** 上游 `data class CoverAlbumImage` */
export class CoverAlbumImage {
  id: string;
  fileName: string;
  path: string;

  constructor(id: string, fileName: string, path: string) {
    this.id = id;
    this.fileName = fileName;
    this.path = path;
  }
}

/** 上游 `data class CoverAlbum` */
export class CoverAlbum {
  id: string;
  name: string;
  lightImages: CoverAlbumImage[];
  darkImages: CoverAlbumImage[];

  constructor(id: string, name: string, lightImages: CoverAlbumImage[], darkImages: CoverAlbumImage[]) {
    this.id = id;
    this.name = name;
    this.lightImages = lightImages;
    this.darkImages = darkImages;
  }
}

/** 上游 `data class CoverAlbumSelection` */
export class CoverAlbumSelection {
  albumId: string | null;

  constructor(albumId: string | null = null) {
    this.albumId = albumId;
  }
}

/** 上游 `data class CoverAlbumImageInput`（openStream 见文件头 TODO 2） */
export class CoverAlbumImageInput {
  displayName: string;

  constructor(displayName: string) {
    this.displayName = displayName;
  }
}

/** 上游 `interface CoverAlbumGateway`（两个 StateFlow 已按快照降级） */
export interface CoverAlbumGateway {
  albums(): Promise<CoverAlbum[]>;

  selection(): Promise<CoverAlbumSelection>;

  selectedImagePaths(isDark: boolean): string[];

  createAlbum(name: string): Promise<string>;

  importAlbum(name: string, lightImages: CoverAlbumImageInput[],
    darkImages: CoverAlbumImageInput[]): Promise<string>;

  renameAlbum(albumId: string, name: string): Promise<void>;

  deleteAlbum(albumId: string): Promise<void>;

  addImages(albumId: string, isDark: boolean, images: CoverAlbumImageInput[]): Promise<void>;

  removeImage(albumId: string, isDark: boolean, imageId: string): Promise<void>;

  selectAlbum(albumId: string | null): Promise<void>;
}

export class CoverAlbumUseCase {
  private readonly gateway: CoverAlbumGateway;

  constructor(gateway: CoverAlbumGateway) {
    this.gateway = gateway;
  }

  /** 上游 `val albums = gateway.albums`（StateFlow → 快照） */
  async albums(): Promise<CoverAlbum[]> {
    return this.gateway.albums();
  }

  /** 上游 `val selection = gateway.selection`（StateFlow → 快照） */
  async selection(): Promise<CoverAlbumSelection> {
    return this.gateway.selection();
  }

  selectedImagePaths(isDark: boolean): string[] {
    return this.gateway.selectedImagePaths(isDark);
  }

  async createAlbum(name: string): Promise<string> {
    return this.gateway.createAlbum(name);
  }

  async importAlbum(name: string, lightImages: CoverAlbumImageInput[],
    darkImages: CoverAlbumImageInput[]): Promise<string> {
    return this.gateway.importAlbum(name, lightImages, darkImages);
  }

  async renameAlbum(albumId: string, name: string): Promise<void> {
    await this.gateway.renameAlbum(albumId, name);
  }

  async deleteAlbum(albumId: string): Promise<void> {
    await this.gateway.deleteAlbum(albumId);
  }

  async addImages(albumId: string, isDark: boolean, images: CoverAlbumImageInput[]): Promise<void> {
    await this.gateway.addImages(albumId, isDark, images);
  }

  async removeImage(albumId: string, isDark: boolean, imageId: string): Promise<void> {
    await this.gateway.removeImage(albumId, isDark, imageId);
  }

  async selectAlbum(albumId: string | null): Promise<void> {
    await this.gateway.selectAlbum(albumId);
  }
}
