// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/ExthRecordType.kt（7 行）逐字段转写。
// 默认参数逐字保留：type = "string"，many = false。

export class ExthRecordType {
  readonly name: string;
  readonly type: string;
  readonly many: boolean;

  constructor(name: string, type: string = "string", many: boolean = false) {
    this.name = name;
    this.type = type;
    this.many = many;
  }
}
