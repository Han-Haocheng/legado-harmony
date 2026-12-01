import { CoverAlbum, CoverAlbumImageInput, CoverAlbumSelection } from '../model/CoverAlbum';

/**
 * CoverAlbumGateway —— 上游 domain/gateway/CoverAlbumGateway.kt（30 行，10 个成员）逐项复刻。
 *
 * 形态差异（与 domain/gateway/BookExportSettingsGateway.ets 同构）：
 *  - val albums: StateFlow<List<CoverAlbum>> -> readonly 属性 + subscribe 回调；
 *  - val selection: StateFlow<CoverAlbumSelection> -> readonly 属性 + subscribe 回调；
 *  - fun selectedImagePaths(isDark: Boolean): List<String> -> Promise<string[]>（与同批 gateway 口径一致）；
 *  - suspend -> async。
 *
 * 注意：domain/usecase/CoverAlbumUseCase.ets 内联声明过同名接口（含 Flow->Promise 降级），
 * 本文件是规范定义，该 usecase 文件应改为 import 本文件（跨域改动留给 gate-impl）。
 */
export interface CoverAlbumGateway {
  /** 上游 val albums: StateFlow<List<CoverAlbum>>（本端 getter + subscribe） */
  readonly albums: CoverAlbum[];

  /** 上游 val selection: StateFlow<CoverAlbumSelection>（本端 getter + subscribe） */
  readonly selection: CoverAlbumSelection;

  /** 上游 fun selectedImagePaths(isDark: Boolean): List<String> */
  selectedImagePaths(isDark: boolean): Promise<string[]>;

  /** 上游 suspend fun createAlbum(name: String): String */
  createAlbum(name: string): Promise<string>;

  /** 上游 suspend fun importAlbum(name, lightImages, darkImages): String */
  importAlbum(name: string, lightImages: CoverAlbumImageInput[],
    darkImages: CoverAlbumImageInput[]): Promise<string>;

  /** 上游 suspend fun renameAlbum(albumId: String, name: String) */
  renameAlbum(albumId: string, name: string): Promise<void>;

  /** 上游 suspend fun deleteAlbum(albumId: String) */
  deleteAlbum(albumId: string): Promise<void>;

  /** 上游 suspend fun addImages(albumId, isDark, images) */
  addImages(albumId: string, isDark: boolean, images: CoverAlbumImageInput[]): Promise<void>;

  /** 上游 suspend fun removeImage(albumId: String, isDark: Boolean, imageId: String) */
  removeImage(albumId: string, isDark: boolean, imageId: string): Promise<void>;

  /** 上游 suspend fun selectAlbum(albumId: String?) */
  selectAlbum(albumId: string | null): Promise<void>;

  /** 相册/选中态变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
