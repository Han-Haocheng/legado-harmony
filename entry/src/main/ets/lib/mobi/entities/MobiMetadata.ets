// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/MobiMetadata.kt（13 行）逐字段转写。
// 上游 data class 的字段名/构造参数顺序逐字保留；未转 data class 生成的 equals/hashCode/toString/copy/componentN
// （本域 34 文件无消费者，见 README「证据边界」）。

export class MobiMetadata {
  readonly identifier: string;
  readonly title: string;
  readonly author: Array<string>;
  readonly publisher: string;
  readonly language: string;
  readonly published: string;
  readonly description: string;
  readonly subject: Array<string>;
  readonly rights: string;

  constructor(identifier: string, title: string, author: Array<string>, publisher: string,
    language: string, published: string, description: string, subject: Array<string>, rights: string) {
    this.identifier = identifier;
    this.title = title;
    this.author = author;
    this.publisher = publisher;
    this.language = language;
    this.published = published;
    this.description = description;
    this.subject = subject;
    this.rights = rights;
  }
}
