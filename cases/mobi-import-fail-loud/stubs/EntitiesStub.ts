// 实体 / DAO 重放替身：ImportService 只把 Book/BookChapter 当类型（strip-types 擦除），
// BookRepository/BookChapterDao 是构造参数（拒识场景零调用；loadBooks([]) 不触达 getBook）。
// 可证范围：导入绑定名可解析。失效范围：实体字段、DAO/RDB 语义（repoimpl 域 case 覆盖）。
export class Book {}
export class BookChapter {}
export class BookGroup {}
export class TagGroupRule {}
export class BookRepository {}
export class BookChapterDao {}
export class BookDao {}
export class BookGroupDao {}
