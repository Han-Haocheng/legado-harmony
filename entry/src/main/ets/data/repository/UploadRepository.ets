/**
 * 上游 data/repository/UploadRepository.kt（27 行）—— 上传端口 + 直链上传实现。
 *
 * DirectLinkUploadRepository.upload 全量委托 help/DirectLinkUpload.upLoad（help 批 H6 已落；
 * 替换掉此前「help/DirectLinkUpload 尚未移植」的占位抛错）。
 */
import { DirectLinkUpload } from '../../help/DirectLinkUpload';

/** 上游 interface UploadRepository */
export interface UploadRepository {
  /** 上游 suspend fun upload(fileName: String, file: Any, contentType: String): String */
  upload(fileName: string, file: Object, contentType: string): Promise<string>;
}

/** 上游 class DirectLinkUploadRepository : UploadRepository */
export class DirectLinkUploadRepository implements UploadRepository {
  /** 上游 override suspend fun upload(fileName, file, contentType): String =
   *    DirectLinkUpload.upLoad(fileName = fileName, file = file, contentType = contentType) */
  async upload(fileName: string, file: Object, contentType: string): Promise<string> {
    return await DirectLinkUpload.upLoad(fileName, file, contentType);
  }
}
