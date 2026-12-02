import { ThemeExportData } from '../../domain/model/settings/ThemeExportData';
import { ThemeExportDataJson } from './ThemeExportDataJson';

/**
 * 主题包清单 —— 上游 ThemePackageManager.kt:1217-1254 的四个 @Keep data class 逐项复刻。
 *
 * 为什么单独成文件：SavedTheme（ThemeImportExport.kt:376）持有上列清单，清单持有 ThemeExportData，
 * 若把清单放进 ThemeImportExport 或 ThemePackageManager 都会形成循环 import；类名/字段名/JSON 字段名不变。
 *
 * JSON 口径 = GSON + @SerializedName：键名 = 属性名，null 省略（formatVersion 1 起固定）。
 */
export class ThemePackageCoverImage {
  /** @SerializedName("path") */
  path: string = '';
}

export class ThemePackageCoverAlbum {
  /** @SerializedName("ref") */
  ref: string = '';
  /** @SerializedName("name") */
  name: string = '';
  /** @SerializedName("lightImages") */
  lightImages: ThemePackageCoverImage[] = [];
  /** @SerializedName("darkImages") */
  darkImages: ThemePackageCoverImage[] = [];
}

export class ThemePackageCoverSelection {
  /** @SerializedName("albumRef") */
  albumRef: string | null = null;
}

export class ThemePackageManifest {
  /** @SerializedName("formatVersion") 上游 FORMAT_VERSION = 1 */
  formatVersion: number = 1;
  /** @SerializedName("name") */
  name: string | null = null;
  /** @SerializedName("config") */
  config: ThemeExportData = new ThemeExportData();
  /** @SerializedName("assets") 资源 key → 包内相对路径（如 assets/background/light.jpg） */
  assets: Map<string, string> = new Map<string, string>();
  /** @SerializedName("coverAlbums") */
  coverAlbums: ThemePackageCoverAlbum[] = [];
  /** @SerializedName("coverSelection") */
  coverSelection: ThemePackageCoverSelection = new ThemePackageCoverSelection();

  /** GSON.toJson(manifest)：键序与 data class 声明序一致，null 字段省略 */
  toJsonObject(): Record<string, Object> {
    const out: Record<string, Object> = {};
    out['formatVersion'] = this.formatVersion;
    if (this.name !== null) {
      out['name'] = this.name;
    }
    out['config'] = ThemeExportDataJson.toJsonObject(this.config);
    const assets: Record<string, Object> = {};
    this.assets.forEach((value: string, key: string) => {
      assets[key] = value;
    });
    out['assets'] = assets;
    const albums: Object[] = [];
    for (let i: number = 0; i < this.coverAlbums.length; i++) {
      const album: ThemePackageCoverAlbum = this.coverAlbums[i];
      const item: Record<string, Object> = {};
      item['ref'] = album.ref;
      item['name'] = album.name;
      item['lightImages'] = ThemePackageManifest.imagesToJson(album.lightImages);
      item['darkImages'] = ThemePackageManifest.imagesToJson(album.darkImages);
      albums.push(item);
    }
    out['coverAlbums'] = albums;
    const selection: Record<string, Object> = {};
    if (this.coverSelection.albumRef !== null) {
      selection['albumRef'] = this.coverSelection.albumRef;
    }
    out['coverSelection'] = selection;
    return out;
  }

  toJson(): string {
    return JSON.stringify(this.toJsonObject());
  }

  /** GSON.fromJson(json, ThemePackageManifest::class.java) */
  static fromJson(text: string): ThemePackageManifest {
    return ThemePackageManifest.fromJsonObject(
      JSON.parse(text) as Record<string, Object | null>);
  }

  static fromJsonObject(raw: Record<string, Object | null>): ThemePackageManifest {
    const manifest: ThemePackageManifest = new ThemePackageManifest();
    const version: Object | null | undefined = raw['formatVersion'];
    manifest.formatVersion = version === null || version === undefined
      ? 1 : Number(version);
    const name: Object | null | undefined = raw['name'];
    manifest.name = name === null || name === undefined ? null : String(name);
    const config: Object | null | undefined = raw['config'];
    if (config !== null && config !== undefined) {
      manifest.config = ThemeExportDataJson.fromJsonObject(
        config as Record<string, Object | null>);
    }
    const assets: Object | null | undefined = raw['assets'];
    if (assets !== null && assets !== undefined) {
      const assetMap: Record<string, Object> = assets as Record<string, Object>;
      const keys: string[] = Object.keys(assetMap);
      for (let i: number = 0; i < keys.length; i++) {
        manifest.assets.set(keys[i], String(assetMap[keys[i]]));
      }
    }
    const albums: Object | null | undefined = raw['coverAlbums'];
    if (albums !== null && albums !== undefined) {
      const list: Object[] = albums as Object[];
      for (let i: number = 0; i < list.length; i++) {
        manifest.coverAlbums.push(
          ThemePackageManifest.albumFromJson(list[i] as Record<string, Object | null>));
      }
    }
    const selection: Object | null | undefined = raw['coverSelection'];
    if (selection !== null && selection !== undefined) {
      const rawSelection: Record<string, Object | null> = selection as Record<string, Object | null>;
      const albumRef: Object | null | undefined = rawSelection['albumRef'];
      manifest.coverSelection.albumRef =
        albumRef === null || albumRef === undefined ? null : String(albumRef);
    }
    return manifest;
  }

  private static imagesToJson(images: ThemePackageCoverImage[]): Object[] {
    const out: Object[] = [];
    for (let i: number = 0; i < images.length; i++) {
      const item: Record<string, Object> = {};
      item['path'] = images[i].path;
      out.push(item);
    }
    return out;
  }

  private static albumFromJson(raw: Record<string, Object | null>): ThemePackageCoverAlbum {
    const album: ThemePackageCoverAlbum = new ThemePackageCoverAlbum();
    const ref: Object | null | undefined = raw['ref'];
    album.ref = ref === null || ref === undefined ? '' : String(ref);
    const name: Object | null | undefined = raw['name'];
    album.name = name === null || name === undefined ? '' : String(name);
    album.lightImages = ThemePackageManifest.imagesFromJson(raw['lightImages']);
    album.darkImages = ThemePackageManifest.imagesFromJson(raw['darkImages']);
    return album;
  }

  private static imagesFromJson(value: Object | null | undefined): ThemePackageCoverImage[] {
    const out: ThemePackageCoverImage[] = [];
    if (value === null || value === undefined) {
      return out;
    }
    const list: Object[] = value as Object[];
    for (let i: number = 0; i < list.length; i++) {
      const raw: Record<string, Object | null> = list[i] as Record<string, Object | null>;
      const image: ThemePackageCoverImage = new ThemePackageCoverImage();
      const path: Object | null | undefined = raw['path'];
      image.path = path === null || path === undefined ? '' : String(path);
      out.push(image);
    }
    return out;
  }
}
