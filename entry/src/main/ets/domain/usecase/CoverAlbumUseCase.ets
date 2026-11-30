import { CoverAlbum, CoverAlbumImageInput, CoverAlbumSelection } from '../model/CoverAlbum';
import { CoverAlbumGateway } from '../gateway/CoverAlbumGateway';

/**
 * 上游 domain/usecase/CoverAlbumUseCase.kt（38 行）的 1:1 落地。
 *
 * 模型与端口用规范定义，不再内联：
 *  - `domain/model/CoverAlbum.ets`（CoverAlbumImage / CoverAlbum / CoverAlbumSelection / CoverAlbumImageInput）；
 *  - `domain/gateway/CoverAlbumGateway.ets`（10 个成员）。
 *
 * 与上游的形态差异（都在规范文件里，本用例只承接）：
 *  1. `albums` / `selection` 上游是 StateFlow → 规范 gateway 是 readonly 属性（快照），
 *     所以本用例的 `albums()` / `selection()` 方法名不变、内容变成「读属性」的异步包装；
 *  2. `selectedImagePaths(isDark)` 上游同步返回 List<String>，规范 gateway 是 Promise<string[]>
 *     （与本批其它 gateway 口径一致），因此**本方法返回类型随之改成 Promise<string[]>，方法名不变**；
 *     这是唯一一处被迫的签名变化，调用方 await 即可；
 *  3. `CoverAlbumImageInput.openStream` 的 C 类替身（openStream: () => Promise<Uint8Array>）在模型文件里，
 *     可证/失效范围写在那里，本文件不重复。
 */
export class CoverAlbumUseCase {
  private readonly gateway: CoverAlbumGateway;

  constructor(gateway: CoverAlbumGateway) {
    this.gateway = gateway;
  }

  /** 上游 `val albums = gateway.albums`（StateFlow → 属性快照） */
  async albums(): Promise<CoverAlbum[]> {
    return this.gateway.albums;
  }

  /** 上游 `val selection = gateway.selection`（StateFlow → 属性快照） */
  async selection(): Promise<CoverAlbumSelection> {
    return this.gateway.selection;
  }

  /** 上游 `fun selectedImagePaths(isDark: Boolean): List<String>`（见文件头差异 2） */
  async selectedImagePaths(isDark: boolean): Promise<string[]> {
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
