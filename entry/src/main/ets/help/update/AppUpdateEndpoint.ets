/**
 * 上游：app/src/main/java/io/legado/app/help/update/AppUpdateEndpoint.kt（46 行）
 *
 * 更新清单与安装包的获取渠道（AUTO/GITHUB/MIRROR）与 manifest URL 构造。
 * 1:1：渠道 value、尝试顺序（AUTO=github→mirror / GITHUB / MIRROR）、usesGitHubApi、of 的缺省回落、
 * 镜像前缀常量与 githubManifestUrl / mirrorUrl 幂等包装逐字对齐。
 *
 * 平台边界：Kotlin enum class 带成员方法/属性 → ArkTS enum 不支持方法，改用类 + 静态常量实例 + 实例方法/只读 getter；
 * 上游 internal 可见性 → 本端 export（跨文件调用）。
 */
export const UPDATE_MIRROR_PREFIX: string = 'https://ghfast.top/';

/** 上游 internal fun githubManifestUrl(repoPath, channel) */
export function githubManifestUrl(repoPath: string, channel: string): string {
  return 'https://raw.githubusercontent.com/' + repoPath + '/update-manifests/' + channel + '.json';
}

/** 上游 internal fun mirrorUrl(url)：已带前缀时保持幂等 */
export function mirrorUrl(url: string): string {
  return url.startsWith(UPDATE_MIRROR_PREFIX) ? url : UPDATE_MIRROR_PREFIX + url;
}

export class AppUpdateEndpoint {
  static readonly AUTO: AppUpdateEndpoint = new AppUpdateEndpoint('auto');
  static readonly GITHUB: AppUpdateEndpoint = new AppUpdateEndpoint('github');
  static readonly MIRROR: AppUpdateEndpoint = new AppUpdateEndpoint('mirror');

  readonly value: string;

  private constructor(value: string) {
    this.value = value;
  }

  /** 上游 fun manifestUrls(repoPath, channel): List<String>（顺序即优先级） */
  manifestUrls(repoPath: string, channel: string): string[] {
    const github: string = githubManifestUrl(repoPath, channel);
    if (this === AppUpdateEndpoint.GITHUB) {
      return [github];
    }
    if (this === AppUpdateEndpoint.MIRROR) {
      return [mirrorUrl(github)];
    }
    return [github, mirrorUrl(github)];
  }

  /** 上游 val usesGitHubApi: Boolean get() = this != MIRROR */
  get usesGitHubApi(): boolean {
    return this !== AppUpdateEndpoint.MIRROR;
  }

  /** 上游 companion object fun of(value: String?): AppUpdateEndpoint（entries 顺序 AUTO/GITHUB/MIRROR，未命中回落 AUTO） */
  static of(value: string | null): AppUpdateEndpoint {
    if (value === AppUpdateEndpoint.AUTO.value) {
      return AppUpdateEndpoint.AUTO;
    }
    if (value === AppUpdateEndpoint.GITHUB.value) {
      return AppUpdateEndpoint.GITHUB;
    }
    if (value === AppUpdateEndpoint.MIRROR.value) {
      return AppUpdateEndpoint.MIRROR;
    }
    return AppUpdateEndpoint.AUTO;
  }
}
