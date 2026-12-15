// cases/multitts-import/ReadAloudTypesStub.ts
// model/audio/ReadAloudTypes.ets 的最小替身（只保留本 case 用到的两个数据类）。
// 为什么需要替身：该文件含 export enum，Node 的 --experimental-strip-types 不能加载（enum 需要生成代码）。
// 替身可证范围：HttpTtsCatalogDraft / HttpTtsSpeakerDraft 的字段名与结构（与产品同源：产品 importer 与
//   HttpTtsRepository 就是按这三个字段构造/读取，字段名写错会在 build（arktsErrors=0）时暴露）。
// 替身失效范围：ReadAloudTypes 的其余类型、枚举语义、任何行为方法 —— 本 case 不覆盖。
export class HttpTtsSpeakerDraft {
  speakerName: string = '';
  toneID: string = '';
  tags: string[] = [];
}

export class HttpTtsCatalogDraft {
  speakers: HttpTtsSpeakerDraft[] = [];
}
