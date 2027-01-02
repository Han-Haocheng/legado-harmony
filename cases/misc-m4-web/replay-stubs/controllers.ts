// 重放边界替身：api/controller 四个控制器（与 Kotlin harness StubControllers 同口径）
import { ReturnData } from '../api/ReturnData.ts';

export const controllerCalls: string[] = [];
export let controllerFailNext: boolean = false;
export let lastAddLocalBookFileName: string = '';
export function resetControllers(): void { controllerCalls.length = 0; controllerFailNext = false; }
export function failNextController(): void { controllerFailNext = true; }
export function fmtParameters(parameters: Map<string, string[]>): string {
  const keys = Array.from(parameters.keys()).sort();
  return keys.map((k) => k + '=' + (parameters.get(k) ?? []).join(',')).join(';');
}
function record(name: string, arg: string): any {
  controllerCalls.push('call=' + name + '|arg=' + arg);
  if (controllerFailNext) { controllerFailNext = false; throw new Error('boom'); }
  if (name === 'BookController.addLocalBook') { return new ReturnData().setData(true); }
  return new ReturnData().setData('ok:' + name + ':' + arg);
}
export const BookSourceController = {
  async sources(): Promise<any> { return record('BookSourceController.sources', ''); },
  async saveSource(postData: string | null): Promise<any> { return record('BookSourceController.saveSource', postData === null ? 'null' : postData); },
  async saveSources(postData: string | null): Promise<any> { return record('BookSourceController.saveSources', postData === null ? 'null' : postData); },
  async getSource(parameters: Map<string, string[]>): Promise<any> { return record('BookSourceController.getSource', fmtParameters(parameters)); },
  async deleteSources(postData: string | null): Promise<any> { return record('BookSourceController.deleteSources', postData === null ? 'null' : postData); },
};
export const RssSourceController = {
  async sources(): Promise<any> { return record('RssSourceController.sources', ''); },
  async saveSource(postData: string | null): Promise<any> { return record('RssSourceController.saveSource', postData === null ? 'null' : postData); },
  async saveSources(postData: string | null): Promise<any> { return record('RssSourceController.saveSources', postData === null ? 'null' : postData); },
  async getSource(parameters: Map<string, string[]>): Promise<any> { return record('RssSourceController.getSource', fmtParameters(parameters)); },
  async deleteSources(postData: string | null): Promise<any> { return record('RssSourceController.deleteSources', postData === null ? 'null' : postData); },
};
export const ReplaceRuleController = {
  async allRules(): Promise<any> { return record('ReplaceRuleController.allRules', ''); },
  async saveRule(postData: string | null): Promise<any> { return record('ReplaceRuleController.saveRule', postData === null ? 'null' : postData); },
  async delete(postData: string | null): Promise<any> { return record('ReplaceRuleController.delete', postData === null ? 'null' : postData); },
  async testRule(postData: string | null): Promise<any> { return record('ReplaceRuleController.testRule', postData === null ? 'null' : postData); },
};
export const BookController = {
  async getBookshelf(parameters: Map<string, string[]>): Promise<any> { return record('BookController.getBookshelf', fmtParameters(parameters)); },
  async getChapterList(parameters: Map<string, string[]>): Promise<any> { return record('BookController.getChapterList', fmtParameters(parameters)); },
  async refreshToc(parameters: Map<string, string[]>): Promise<any> { return record('BookController.refreshToc', fmtParameters(parameters)); },
  async getBookContent(parameters: Map<string, string[]>): Promise<any> { return record('BookController.getBookContent', fmtParameters(parameters)); },
  async getCover(parameters: Map<string, string[]>): Promise<any> { return record('BookController.getCover', fmtParameters(parameters)); },
  async getImg(parameters: Map<string, string[]>): Promise<any> { return record('BookController.getImg', fmtParameters(parameters)); },
  async getWebReadConfig(): Promise<any> { return record('BookController.getWebReadConfig', ''); },
  async saveWebReadConfig(postData: string | null): Promise<any> { return record('BookController.saveWebReadConfig', postData === null ? 'null' : postData); },
  async saveBook(postData: string | null): Promise<any> { return record('BookController.saveBook', postData === null ? 'null' : postData); },
  async deleteBook(postData: string | null): Promise<any> { return record('BookController.deleteBook', postData === null ? 'null' : postData); },
  async saveBookProgress(postData: string | null): Promise<any> { return record('BookController.saveBookProgress', postData === null ? 'null' : postData); },
  async addLocalBook(parameters: Map<string, string[]>, _files: Map<string, string>): Promise<any> {
    lastAddLocalBookFileName = (parameters.get('fileName') ?? [''])[0];
    return record('BookController.addLocalBook', fmtParameters(parameters));
  },
};
