// 边界替身：data/repository/UploadRepository 接口（实现由宿主注入）。
export class UploadRepository {
  async upload(fileName: string, file: string, contentType: string): Promise<string> {
    throw new Error('UploadRepository 未实现: ' + fileName);
  }
}
