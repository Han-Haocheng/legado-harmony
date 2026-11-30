import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { CoverAlbumGateway } from '../../domain/gateway/CoverAlbumGateway';
import {
  CoverAlbum,
  CoverAlbumImage,
  CoverAlbumImageInput,
  CoverAlbumSelection
} from '../../domain/model/CoverAlbum';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';
import { PreferKey } from '../../constant/PreferKey';
import { nameUuidFromString } from '../../utils/Crypto';
import { Logger } from '../../utils/AppLog';

/**
 * 封面图集仓储。上游：`app/src/main/java/io/legado/app/data/repository/CoverAlbumRepository.kt`（508 行）。
 *
 * 三个段落与上游一一对应（文件内按注释分节）：
 *   ① 文件管理：copyImages / removeImage / deleteAlbum 的目录与文件增删、文件名=内容哈希、存在即跳过；
 *   ② 摘要：SHA-256（上游 MessageDigest + DigestInputStream 流式；本端 cryptoFramework 整段摘要）；
 *   ③ 索引 JSON：albums.json 的读写、formatVersion=2 与 v1→v2 的迁移分支、原子替换。
 *
 * C 类平台替身（可证/失效范围）：
 *   - 文件 IO：java.io.File/FileOutputStream/ATOMIC_MOVE → @kit.CoreFileKit fileIo；可证=同名同目录同内容，
 *     失效=ATOMIC_MOVE 的原子性由 fs.moveFileSync 近似（跨卷时不是原子操作）；
 *   - 摘要：MessageDigest → cryptoFramework Md('SHA256')；可证=同一字节串同一 64 位十六进制，
 *     失效=不再流式（Uint8Array 一次性读入，大图内存占用高于上游）；
 *   - 相册变更广播：StateFlow → getter + subscribe 回调（同 domain/gateway/CoverAlbumGateway 口径）。
 *
 * TODO(C 类平台差异)：上游构造函数里 runBlocking 预载 selection + albums，并在 init 里启动协程做历史封面迁移；
 *   ArkTS 构造器不能 await，本类改为「构造后调用 initialize() 才装载」，getter 在 initialize 前返回空集。
 * TODO(依赖缺口)：上游注入 SettingsRepository（getPreference/updatePreference 的 Flow 版），产品无该类；
 *   本类直接用 AppConfigStore + LocalPreferenceKeys 读写同名键，等 SettingsRepository 落地后改注入。
 * TODO(依赖缺口)：默认相册名取 R.string.default_cover（上游 context.getString）；产品资源键未核实，
 *   暂用常量 DEFAULT_COVER_ALBUM_NAME 并标此 TODO（不编造本地化）。
 */
const DEFAULT_COVER_ALBUM_NAME: string = '默认封面';

/** 上游 StoredCoverAlbumIndex（@SerializedName 字段名即 JSON 键） */
export class StoredCoverAlbumIndex {
  formatVersion: number = 2;
  albums: StoredCoverAlbum[] = [];
}

/** 上游 StoredCoverAlbum（保留 images 字段用于 v1 兼容读取） */
export class StoredCoverAlbum {
  id: string = '';
  name: string = '';
  lightImages: string[] = [];
  darkImages: string[] = [];
  images: string[] = [];
}

/** 上游 private data class InitialSelection */
class InitialSelection {
  albumId: string | null = null;
  lightAlbumId: string | null = null;
  darkAlbumId: string | null = null;
}

/**
 * ⚠️ 调用契约（与上游不同，装配时必须遵守）：
 *   构造本类后**必须先 `await initialize()`** 再读 albums/selection/selectedImagePaths，
 *   否则拿到的是一份空集（上游在构造器里 runBlocking 预载 + init 协程做迁移）。
 *
 * ⚠️ 临时绕过（待 SettingsRepository 落地后改回注入，不在生产代码长期保留）：
 *   当前直接读写 4 个配置键——SELECTED_COVER_ALBUM_ID / SELECTED_LIGHT_COVER_ALBUM_ID /
 *   SELECTED_DARK_COVER_ALBUM_ID / COVER_ALBUM_MIGRATED，以及迁移用的 defaultCover / defaultCoverDark。
 *   这四处（initialSelection、migrateLegacyCoversIfNeeded、persistSelection、syncLegacyCoverPaths）
 *   在 SettingsRepository 就绪后一律换成注入调用。
 */
export class CoverAlbumRepository implements CoverAlbumGateway {
  private static readonly FORMAT_VERSION: number = 2;
  private static readonly INDEX_FILE_NAME: string = 'albums.json';
  private static readonly LEGACY_DEFAULT_ALBUM_ID: string = 'default-cover';

  private readonly context: common.UIAbilityContext;
  private readonly rootDir: string;
  private readonly indexFile: string;
  private readonly listeners: Array<() => void> = [];

  private albumsValue: CoverAlbum[] = [];
  private selectionValue: CoverAlbumSelection = new CoverAlbumSelection(null);
  /** 操作串行化（替代上游 operationMutex） */
  private operationChain: Promise<void> = Promise.resolve();

  constructor(context: common.UIAbilityContext) {
    this.context = context;
    // 上游 rootDir = (getExternalFilesDir(null) ?: filesDir) / "cover_albums"
    this.rootDir = context.filesDir + '/cover_albums';
    this.indexFile = this.rootDir + '/' + CoverAlbumRepository.INDEX_FILE_NAME;
  }

  /** 替代上游构造期预载 + init 协程（见文件头 TODO） */
  async initialize(): Promise<void> {
    await this.withLock(async () => {
      const selection: InitialSelection = this.initialSelection();
      this.albumsValue = await this.loadAlbums(selection);
      this.selectionValue = new CoverAlbumSelection(
        selection.albumId ?? (selection.lightAlbumId ?? selection.darkAlbumId));
      await this.migrateLegacyCoversIfNeeded();
      this.notifyListeners();
    });
  }

  /** 上游 override val albums: StateFlow<List<CoverAlbum>>（本端 getter + subscribe） */
  get albums(): CoverAlbum[] {
    return this.albumsValue;
  }

  /** 上游 override val selection: StateFlow<CoverAlbumSelection> */
  get selection(): CoverAlbumSelection {
    return this.selectionValue;
  }

  /** 相册/选中态变化订阅（替代 StateFlow.collect；返回退订函数） */
  subscribe(listener: () => void): () => void {
    this.listeners.push(listener);
    return () => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) this.listeners.splice(index, 1);
    };
  }

  /** 上游 override fun selectedImagePaths(isDark): List<String> */
  async selectedImagePaths(isDark: boolean): Promise<string[]> {
    const albumId: string | null = this.selectionValue.albumId;
    for (const album of this.albumsValue) {
      if (album.id === albumId) {
        const images: CoverAlbumImage[] = isDark ? album.darkImages : album.lightImages;
        return images.map((image: CoverAlbumImage) => image.path);
      }
    }
    return [];
  }

  /** 上游 override suspend fun createAlbum(name): String */
  async createAlbum(name: string): Promise<string> {
    return await this.withLock(async (): Promise<string> => {
      const album = new CoverAlbum(this.newId(), name.trim(), [], []);
      await this.replaceAlbums(this.albumsValue.concat([album]));
      return album.id;
    });
  }

  /** 上游 override suspend fun importAlbum(name, lightImages, darkImages): String */
  async importAlbum(name: string, lightImages: CoverAlbumImageInput[],
                    darkImages: CoverAlbumImageInput[]): Promise<string> {
    return await this.withLock(async (): Promise<string> => {
      const albumId: string = this.newId();
      const importedLight: CoverAlbumImage[] = await this.copyImages(albumId, lightImages);
      const importedDark: CoverAlbumImage[] = await this.copyImages(albumId, darkImages);
      const album = new CoverAlbum(albumId, name.trim(), importedLight, importedDark);
      try {
        await this.replaceAlbums(this.albumsValue.concat([album]));
      } catch (error) {
        this.deleteRecursively(this.rootDir + '/' + albumId);
        throw error as Error;
      }
      return albumId;
    });
  }

  /** 上游 override suspend fun renameAlbum(albumId, name) */
  async renameAlbum(albumId: string, name: string): Promise<void> {
    await this.withLock(async (): Promise<void> => {
      const updated: CoverAlbum[] = [];
      for (const album of this.albumsValue) {
        updated.push(album.id === albumId ? new CoverAlbum(album.id, name.trim(), album.lightImages, album.darkImages) : album);
      }
      await this.replaceAlbums(updated);
    });
  }

  /** 上游 override suspend fun deleteAlbum(albumId) */
  async deleteAlbum(albumId: string): Promise<void> {
    await this.withLock(async (): Promise<void> => {
      const updated: CoverAlbum[] = this.albumsValue.filter((album: CoverAlbum) => album.id !== albumId);
      await this.replaceAlbums(updated);
      if (this.selectionValue.albumId === albumId) {
        await this.persistSelection(null);
      }
      this.deleteRecursively(this.rootDir + '/' + albumId);
      await this.syncLegacyCoverPaths();
    });
  }

  /** 上游 override suspend fun addImages(albumId, isDark, images) */
  async addImages(albumId: string, isDark: boolean, images: CoverAlbumImageInput[]): Promise<void> {
    if (images.length === 0) return;
    await this.withLock(async (): Promise<void> => {
      let exists: boolean = false;
      for (const album of this.albumsValue) {
        if (album.id === albumId) exists = true;
      }
      if (!exists) return;
      const imported: CoverAlbumImage[] = await this.copyImages(albumId, images);
      const updated: CoverAlbum[] = [];
      for (const album of this.albumsValue) {
        if (album.id !== albumId) {
          updated.push(album);
        } else if (isDark) {
          updated.push(new CoverAlbum(album.id, album.name,
            album.lightImages, CoverAlbumRepository.distinctById(album.darkImages.concat(imported))));
        } else {
          updated.push(new CoverAlbum(album.id, album.name,
            CoverAlbumRepository.distinctById(album.lightImages.concat(imported)), album.darkImages));
        }
      }
      await this.replaceAlbums(updated);
      await this.syncLegacyCoverPaths();
    });
  }

  /** 上游 override suspend fun removeImage(albumId, isDark, imageId) */
  async removeImage(albumId: string, isDark: boolean, imageId: string): Promise<void> {
    await this.withLock(async (): Promise<void> => {
      let target: CoverAlbum | null = null;
      for (const album of this.albumsValue) {
        if (album.id === albumId) target = album;
      }
      if (target === null) return;
      const source: CoverAlbumImage[] = isDark ? target.darkImages : target.lightImages;
      let image: CoverAlbumImage | null = null;
      for (const item of source) {
        if (item.id === imageId) image = item;
      }
      if (image === null) return;
      const updated: CoverAlbum[] = [];
      for (const album of this.albumsValue) {
        if (album.id !== albumId) {
          updated.push(album);
        } else if (isDark) {
          updated.push(new CoverAlbum(album.id, album.name, album.lightImages,
            album.darkImages.filter((item: CoverAlbumImage) => item.id !== imageId)));
        } else {
          updated.push(new CoverAlbum(album.id, album.name,
            album.lightImages.filter((item: CoverAlbumImage) => item.id !== imageId), album.darkImages));
        }
      }
      await this.replaceAlbums(updated);
      let updatedAlbum: CoverAlbum | null = null;
      for (const album of this.albumsValue) {
        if (album.id === albumId) updatedAlbum = album;
      }
      let stillUsed: boolean = false;
      if (updatedAlbum !== null) {
        for (const item of updatedAlbum.lightImages.concat(updatedAlbum.darkImages)) {
          if (item.path === (image as CoverAlbumImage).path) stillUsed = true;
        }
      }
      if (!stillUsed) this.deleteFile((image as CoverAlbumImage).path);
      await this.syncLegacyCoverPaths();
    });
  }

  /** 上游 override suspend fun selectAlbum(albumId: String?) */
  async selectAlbum(albumId: string | null): Promise<void> {
    await this.withLock(async (): Promise<void> => {
      if (albumId !== null) {
        let exists: boolean = false;
        for (const album of this.albumsValue) {
          if (album.id === albumId) exists = true;
        }
        if (!exists) return;
      }
      await this.persistSelection(albumId);
      await this.syncLegacyCoverPaths();
    });
  }

  // ───────────────────────── ② 摘要 + ① 文件管理 ─────────────────────────

  /** 上游 private fun copyImages(albumId, inputs)：文件名 = 内容 SHA-256 + 原扩展名 */
  private async copyImages(albumId: string, inputs: CoverAlbumImageInput[]): Promise<CoverAlbumImage[]> {
    const result: CoverAlbumImage[] = [];
    if (inputs.length === 0) return result;
    const albumDir: string = this.rootDir + '/' + albumId;
    this.mkdirs(albumDir);
    for (const input of inputs) {
      try {
        const extension: string = CoverAlbumRepository.extensionOf(input.displayName);
        const bytes: Uint8Array = await input.openStream();
        const id: string = await this.sha256Hex(bytes);
        const target: string = albumDir + '/' + id + '.' + extension;
        if (!this.isFile(target)) {
          // 上游先写临时文件再改名；本端同样先写 .tmp 再移动，避免半截文件被当成封面
          const temp: string = albumDir + '/.' + this.newId() + '.tmp';
          this.writeBytes(temp, bytes);
          this.moveFile(temp, target);
        }
        result.push(new CoverAlbumImage(id + '.' + extension, id + '.' + extension, target));
      } catch (error) {
        Logger.error('导入封面图集图片失败\n' + (error as Error).message);
      }
    }
    return result;
  }

  /** 上游 MessageDigest.getInstance("SHA-256") + DigestInputStream（本端整段摘要，见文件头 C 类说明） */
  private async sha256Hex(bytes: Uint8Array): Promise<string> {
    const md = cryptoFramework.createMd('SHA256');
    await md.update({ data: bytes });
    const digest = await md.digest();
    let text: string = '';
    for (const item of digest.data) {
      const part: string = item.toString(16);
      text += part.length === 1 ? '0' + part : part;
    }
    return text;
  }

  /** 上游 copyImages 的扩展名规则：substringAfterLast('.') 小写，1–8 位 [a-z0-9]，否则 "img" */
  private static extensionOf(displayName: string): string {
    const dot: number = displayName.lastIndexOf('.');
    const raw: string = dot >= 0 ? displayName.substring(dot + 1).toLowerCase() : '';
    if (raw.length >= 1 && raw.length <= 8) {
      let valid: boolean = true;
      for (let index = 0; index < raw.length; index++) {
        const code: number = raw.charCodeAt(index);
        const isDigit: boolean = code >= 48 && code <= 57;
        const isLower: boolean = code >= 97 && code <= 122;
        if (!isDigit && !isLower) valid = false;
      }
      if (valid) return raw;
    }
    return 'img';
  }

  // ───────────────────────── ③ 索引 JSON ─────────────────────────

  /** 上游 private fun replaceAlbums：先落盘再广播（落盘失败则内存不变） */
  private async replaceAlbums(albums: CoverAlbum[]): Promise<void> {
    await this.persistAlbums(albums);
    this.albumsValue = albums;
    this.notifyListeners();
  }

  /** 上游 private fun persistAlbums：写 .tmp 再原子替换 */
  private async persistAlbums(albums: CoverAlbum[]): Promise<void> {
    this.mkdirs(this.rootDir);
    const stored = new StoredCoverAlbumIndex();
    stored.formatVersion = CoverAlbumRepository.FORMAT_VERSION;
    for (const album of albums) {
      const item = new StoredCoverAlbum();
      item.id = album.id;
      item.name = album.name;
      item.lightImages = album.lightImages.map((image: CoverAlbumImage) => image.fileName);
      item.darkImages = album.darkImages.map((image: CoverAlbumImage) => image.fileName);
      stored.albums.push(item);
    }
    const temp: string = this.rootDir + '/' + CoverAlbumRepository.INDEX_FILE_NAME + '.tmp';
    this.writeText(temp, JSON.stringify(stored));
    // TODO(C 类)：上游 ATOMIC_MOVE + REPLACE_EXISTING；fileIo 无原子语义，moveFile 覆盖近似
    this.moveFile(temp, this.indexFile);
  }

  /** 上游 private fun loadAlbums(selection)：v2 直读；v1 按「亮/暗选中相册」回填并迁移 */
  private async loadAlbums(selection: InitialSelection): Promise<CoverAlbum[]> {
    if (!this.isFile(this.indexFile)) return [];
    try {
      const text: string = this.readText(this.indexFile);
      const stored: StoredCoverAlbumIndex = CoverAlbumRepository.parseIndex(text);
      const albums: CoverAlbum[] = [];
      for (const album of stored.albums) {
        const legacyImages: CoverAlbumImage[] = this.mapExistingImages(album.id, album.images);
        const lightFileNames: string[] = stored.formatVersion >= CoverAlbumRepository.FORMAT_VERSION
          ? album.lightImages
          : (album.id === selection.darkAlbumId && album.id !== selection.lightAlbumId ? [] : album.images);
        const darkFileNames: string[] = stored.formatVersion >= CoverAlbumRepository.FORMAT_VERSION
          ? album.darkImages
          : (album.id === selection.darkAlbumId ? album.images : []);
        let lightImages: CoverAlbumImage[];
        if (stored.formatVersion >= CoverAlbumRepository.FORMAT_VERSION) {
          lightImages = this.mapExistingImages(album.id, lightFileNames);
        } else if (CoverAlbumRepository.sameList(lightFileNames, album.images)) {
          lightImages = legacyImages;
        } else {
          lightImages = [];
        }
        let darkImages: CoverAlbumImage[];
        if (stored.formatVersion >= CoverAlbumRepository.FORMAT_VERSION) {
          darkImages = this.mapExistingImages(album.id, darkFileNames);
        } else if (CoverAlbumRepository.sameList(darkFileNames, album.images)) {
          darkImages = legacyImages;
        } else {
          darkImages = [];
        }
        albums.push(new CoverAlbum(album.id, album.name, lightImages, darkImages));
      }
      let result: CoverAlbum[] = albums;
      if (stored.formatVersion < CoverAlbumRepository.FORMAT_VERSION
        && selection.lightAlbumId !== null && selection.darkAlbumId !== null
        && selection.lightAlbumId !== selection.darkAlbumId) {
        let lightAlbum: CoverAlbum | null = null;
        let darkAlbum: CoverAlbum | null = null;
        for (const album of result) {
          if (album.id === selection.lightAlbumId) lightAlbum = album;
          if (album.id === selection.darkAlbumId) darkAlbum = album;
        }
        if (lightAlbum !== null && darkAlbum !== null) {
          const inputs: CoverAlbumImageInput[] = [];
          for (const image of (darkAlbum as CoverAlbum).darkImages) {
            inputs.push(new CoverAlbumImageInput(image.fileName, async (): Promise<Uint8Array> => this.readBytes(image.path)));
          }
          const copied: CoverAlbumImage[] = await this.copyImages((lightAlbum as CoverAlbum).id, inputs);
          const updated: CoverAlbum[] = [];
          for (const album of result) {
            updated.push(album.id === (lightAlbum as CoverAlbum).id
              ? new CoverAlbum(album.id, album.name, album.lightImages, copied) : album);
          }
          result = updated;
        }
      }
      if (stored.formatVersion < CoverAlbumRepository.FORMAT_VERSION) {
        await this.persistAlbums(result);
      }
      return result;
    } catch (error) {
      Logger.error('读取封面图集失败\n' + (error as Error).message);
      return [];
    }
  }

  /** 上游 private fun List<String>.mapExistingImages(albumId) */
  private mapExistingImages(albumId: string, fileNames: string[]): CoverAlbumImage[] {
    const result: CoverAlbumImage[] = [];
    for (const fileName of fileNames) {
      const path: string = this.rootDir + '/' + albumId + '/' + fileName;
      if (!this.isFile(path)) continue;
      result.push(new CoverAlbumImage(fileName, fileName, path));
    }
    return result;
  }

  /** 上游 private fun migrateLegacyCoversIfNeeded() */
  private async migrateLegacyCoversIfNeeded(): Promise<void> {
    const albumId: string | null = this.selectionValue.albumId;
    if (albumId !== null) {
      let exists: boolean = false;
      for (const album of this.albumsValue) {
        if (album.id === albumId) exists = true;
      }
      if (!exists) await this.persistSelection(null);
    }
    const migrated: boolean = CoverAlbumRepository.readBoolean(LocalPreferenceKeys.COVER_ALBUM_MIGRATED, false);
    const legacyLight: string[] = this.toExistingFiles(CoverAlbumRepository.readString(PreferKey.defaultCover));
    const legacyDark: string[] = this.toExistingFiles(CoverAlbumRepository.readString(PreferKey.defaultCoverDark));
    const needsRecovery: boolean = this.albumsValue.length === 0 && this.selectionValue.albumId === null
      && (legacyLight.length > 0 || legacyDark.length > 0);
    if (migrated && !needsRecovery) {
      AppConfigStore.putString(LocalPreferenceKeys.SELECTED_COVER_ALBUM_ID, this.selectionValue.albumId ?? '');
      await this.syncLegacyCoverPaths();
      return;
    }

    let updatedAlbums: CoverAlbum[] = this.albumsValue;
    if (legacyLight.length > 0 || legacyDark.length > 0) {
      let existing: CoverAlbum | null = null;
      for (const album of updatedAlbums) {
        if (album.id === CoverAlbumRepository.LEGACY_DEFAULT_ALBUM_ID) existing = album;
      }
      const lightInputs: CoverAlbumImageInput[] = this.toInputs(legacyLight);
      const darkInputs: CoverAlbumImageInput[] = this.toInputs(legacyDark);
      const lightImages: CoverAlbumImage[] = CoverAlbumRepository.distinctById(
        (existing !== null ? (existing as CoverAlbum).lightImages : [])
          .concat(await this.copyImages(CoverAlbumRepository.LEGACY_DEFAULT_ALBUM_ID, lightInputs)));
      const darkImages: CoverAlbumImage[] = CoverAlbumRepository.distinctById(
        (existing !== null ? (existing as CoverAlbum).darkImages : [])
          .concat(await this.copyImages(CoverAlbumRepository.LEGACY_DEFAULT_ALBUM_ID, darkInputs)));
      const album = new CoverAlbum(CoverAlbumRepository.LEGACY_DEFAULT_ALBUM_ID,
        existing !== null ? (existing as CoverAlbum).name : DEFAULT_COVER_ALBUM_NAME, lightImages, darkImages);
      const filtered: CoverAlbum[] = updatedAlbums.filter((item: CoverAlbum) => item.id !== album.id);
      updatedAlbums = filtered.concat([album]);
      await this.persistSelection(album.id);
    }
    // 上游 `updatedAlbums != _albums.value`（data class 列表结构相等）
    if (!CoverAlbumRepository.sameAlbums(updatedAlbums, this.albumsValue)) {
      await this.replaceAlbums(updatedAlbums);
    }
    AppConfigStore.putBoolean(LocalPreferenceKeys.COVER_ALBUM_MIGRATED, true);
    await this.syncLegacyCoverPaths();
  }

  /** 上游 private suspend fun persistSelection(albumId) */
  private async persistSelection(albumId: string | null): Promise<void> {
    this.selectionValue = new CoverAlbumSelection(albumId);
    AppConfigStore.putString(LocalPreferenceKeys.SELECTED_COVER_ALBUM_ID, albumId ?? '');
    this.notifyListeners();
  }

  /** 上游 private fun syncLegacyCoverPaths()：把亮/暗选中相册的图片路径写回旧键 */
  private async syncLegacyCoverPaths(): Promise<void> {
    const light: string[] = await this.selectedImagePaths(false);
    AppConfigStore.putString(PreferKey.defaultCover, light.join(','));
    const dark: string[] = await this.selectedImagePaths(true);
    AppConfigStore.putString(PreferKey.defaultCoverDark, dark.join(','));
  }

  // ───────────────────────── 平台适配小工具 ─────────────────────────

  private initialSelection(): InitialSelection {
    const selection = new InitialSelection();
    const albumId: string = CoverAlbumRepository.readString(LocalPreferenceKeys.SELECTED_COVER_ALBUM_ID).trim();
    const light: string = CoverAlbumRepository.readString(LocalPreferenceKeys.SELECTED_LIGHT_COVER_ALBUM_ID).trim();
    const dark: string = CoverAlbumRepository.readString(LocalPreferenceKeys.SELECTED_DARK_COVER_ALBUM_ID).trim();
    selection.albumId = albumId.length > 0 ? albumId : null;
    selection.lightAlbumId = light.length > 0 ? light : null;
    selection.darkAlbumId = dark.length > 0 ? dark : null;
    return selection;
  }

  private static readString(key: string): string {
    const value: ConfigValue | undefined = AppConfigStore.preferences.get(key);
    return typeof value === 'string' ? value : '';
  }

  private static readBoolean(key: string, fallback: boolean): boolean {
    const value: ConfigValue | undefined = AppConfigStore.preferences.get(key);
    return typeof value === 'boolean' ? value : fallback;
  }

  /** 上游 withLock / Mutex：把操作排进串行链 */
  private async withLock<T>(action: () => Promise<T>): Promise<T> {
    const previous: Promise<void> = this.operationChain;
    let release: () => void = () => {};
    this.operationChain = new Promise<void>((resolve: () => void) => {
      release = resolve;
    });
    await previous;
    try {
      return await action();
    } finally {
      release();
    }
  }

  private notifyListeners(): void {
    for (const listener of this.listeners) {
      try {
        listener();
      } catch (error) {
        Logger.error('CoverAlbum 监听回调异常: ' + (error as Error).message);
      }
    }
  }

  /** 上游 Uuid.random().toString()（本端名称哈希承载，形状一致、非 v4，见 AiProfile 同口径） */
  private newId(): string {
    return nameUuidFromString(Date.now().toString() + ':' + Math.random().toString());
  }

  private static distinctById(images: CoverAlbumImage[]): CoverAlbumImage[] {
    const result: CoverAlbumImage[] = [];
    const seen: Set<string> = new Set<string>();
    for (const image of images) {
      if (seen.has(image.id)) continue;
      seen.add(image.id);
      result.push(image);
    }
    return result;
  }

  /** 上游列表结构相等：id/name/亮图/暗图逐项比 */
  private static sameAlbums(left: CoverAlbum[], right: CoverAlbum[]): boolean {
    if (left.length !== right.length) return false;
    for (let index = 0; index < left.length; index++) {
      const a: CoverAlbum = left[index];
      const b: CoverAlbum = right[index];
      if (a.id !== b.id || a.name !== b.name) return false;
      if (!CoverAlbumRepository.sameImages(a.lightImages, b.lightImages)) return false;
      if (!CoverAlbumRepository.sameImages(a.darkImages, b.darkImages)) return false;
    }
    return true;
  }

  private static sameImages(left: CoverAlbumImage[], right: CoverAlbumImage[]): boolean {
    if (left.length !== right.length) return false;
    for (let index = 0; index < left.length; index++) {
      if (left[index].fileName !== right[index].fileName) return false;
    }
    return true;
  }

  private static sameList(left: string[], right: string[]): boolean {
    if (left.length !== right.length) return false;
    for (let index = 0; index < left.length; index++) {
      if (left[index] !== right[index]) return false;
    }
    return true;
  }

  private static parseIndex(text: string): StoredCoverAlbumIndex {
    const stored = new StoredCoverAlbumIndex();
    if (text.trim().length === 0) return stored;
    const raw: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
    const version: Object | undefined = raw['formatVersion'];
    if (typeof version === 'number') stored.formatVersion = Math.trunc(version);
    const albumsRaw: Object | undefined = raw['albums'];
    if (Array.isArray(albumsRaw)) {
      for (const itemRaw of albumsRaw as Object[]) {
        const item = itemRaw as Record<string, Object>;
        const album = new StoredCoverAlbum();
        const id: Object | undefined = item['id'];
        if (typeof id === 'string') album.id = id;
        const name: Object | undefined = item['name'];
        if (typeof name === 'string') album.name = name;
        album.lightImages = CoverAlbumRepository.stringList(item['lightImages']);
        album.darkImages = CoverAlbumRepository.stringList(item['darkImages']);
        album.images = CoverAlbumRepository.stringList(item['images']);
        stored.albums.push(album);
      }
    }
    return stored;
  }

  private static stringList(value: Object | undefined): string[] {
    const result: string[] = [];
    if (Array.isArray(value)) {
      for (const item of value as Object[]) {
        if (typeof item === 'string') result.push(item);
      }
    }
    return result;
  }

  private toExistingFiles(joined: string): string[] {
    const result: string[] = [];
    if (joined.length === 0) return result;
    for (const part of joined.split(',')) {
      const trimmed: string = part.trim();
      if (trimmed.length === 0) continue;
      if (this.isFile(trimmed)) result.push(trimmed);
    }
    return result;
  }

  private toInputs(files: string[]): CoverAlbumImageInput[] {
    const result: CoverAlbumImageInput[] = [];
    for (const path of files) {
      const name: string = path.substring(path.lastIndexOf('/') + 1);
      result.push(new CoverAlbumImageInput(name, async (): Promise<Uint8Array> => this.readBytes(path)));
    }
    return result;
  }

  private mkdirs(path: string): void {
    try {
      fs.mkdirSync(path, true);
    } catch (error) {
      // 目录已存在时 mkdirSync 抛错，忽略（与 File.mkdirs() 返回 false 同语义）
    }
  }

  private isFile(path: string): boolean {
    try {
      return fs.statSync(path).isFile();
    } catch (error) {
      return false;
    }
  }

  private readText(path: string): string {
    return fs.readTextSync(path);
  }

  private writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, text);
    } finally {
      fs.closeSync(file);
    }
  }

  private readBytes(path: string): Uint8Array {
    const stat = fs.statSync(path);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      fs.readSync(file.fd, buffer);
    } finally {
      fs.closeSync(file);
    }
    return new Uint8Array(buffer);
  }

  private writeBytes(path: string, bytes: Uint8Array): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, bytes.buffer);
    } finally {
      fs.closeSync(file);
    }
  }

  /** 上游 File.renameTo / Files.move（本端 fileIo.moveFileSync 近似，非原子，TODO 见文件头） */
  private moveFile(source: string, target: string): void {
    try {
      fs.moveFileSync(source, target);
    } catch (error) {
      Logger.error('移动封面文件失败: ' + (error as Error).message);
      throw error as Error;
    }
  }

  private deleteFile(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (error) {
      Logger.error('删除封面文件失败: ' + (error as Error).message);
    }
  }

  /** 上游 File.deleteRecursively() */
  private deleteRecursively(path: string): void {
    try {
      const stat = fs.statSync(path);
      if (!stat.isDirectory()) {
        fs.unlinkSync(path);
        return;
      }
      const names: string[] = fs.readdirSync(path);
      for (const name of names) {
        this.deleteRecursively(path + '/' + name);
      }
      fs.rmdirSync(path);
    } catch (error) {
      // 目录不存在即视为已完成（与 File.deleteRecursively 幂等一致）
    }
  }
}