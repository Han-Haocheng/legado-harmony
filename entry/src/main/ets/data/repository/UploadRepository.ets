/**
 * 上游 data/repository/UploadRepository.kt（27 行）—— 上传端口 + 直链上传实现。
 *
 * TODO(缺 help/DirectLinkUpload)：上游 DirectLinkUploadRepository.upload 全部委托
 *   DirectLinkUpload.upLoad(fileName, file, contentType)（直链上传到配置好的 WebDAV/HTTP 端点），
 *   本端 help/ 下没有 DirectLinkUpload（OtherConfigAuxiliaryRepositories 里的 DirectLinkSettingsRepository 同样缺它）。
 *   端口接口本身可以先落（它不依赖具体实现），实现类留空待接入。
 */

/** 上游 interface UploadRepository */
export interface UploadRepository {
  /** 上游 suspend fun upload(fileName: String, file: Any, contentType: String): String */
  upload(fileName: string, file: Object, contentType: string): Promise<string>;
}

export class DirectLinkUploadRepository implements UploadRepository {
  /*
   * TODO(缺 help/DirectLinkUpload)：上游唯一实现是
   *   override suspend fun upload(fileName, file, contentType): String =
   *     DirectLinkUpload.upLoad(fileName = fileName, file = file, contentType = contentType)
   * 依赖未移植，故不写方法体（写一个恒空串/恒抛错的替身会把「上传失败」伪装成成功/可预期失败）。
   * 接入时：补 DirectLinkUpload 后在此实现三行委托即可，接口形状已对齐。
   */
  async upload(_fileName: string, _file: Object, _contentType: string): Promise<string> {
    throw new Error('UploadRepository: help/DirectLinkUpload 尚未移植，直链上传不可用');
  }
}
