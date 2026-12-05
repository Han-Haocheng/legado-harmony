/**
 * 书源编辑页状态/保存 —— 上游 ui/book/source/edit/BookSourceEditViewModel.kt（431 行）的核心方法对应：
 *  - load(sourceUrl)：取整行（不存在/新建用空实体）→ 草稿 = toJson 的 Record；保存 baseline 用于脏判断；
 *  - update(path, value)：写草稿（空串 = 清空该键，对齐上游 setPath）；
 *  - save()：校验 URL/名称非空 → 可选自动补全 → 写 lastUpdateTime → upsert（改 URL 时删旧行）；
 *  - Dirty：JSON.stringify(草稿) 与 baseline 比较（上游 GSON.toJson(currentSource) != baselineJson）；
 *  - importText(text)：粘贴导入（JSON 对象/数组首个；旧版 ruleSearchUrl 格式显式报错）。
 *
 * 平台边界（按规格 §5 的占位清单，未接入的子系统不伪造）：
 *  - 自动补全用本端 help/RuleComplete.ets（上游 help/RuleComplete.kt 1:1）；
 *  - 源变量编辑器、Cookie 清理、日志、帮助 Markdown 依赖 SourceConfig/CookieStore/AppLog/rawfile，
 *    本端未接 → 页面按占位渲染（见 BookSourceEditView 文件头）；
 *  - 调试/登录/搜索/分享是上游副作用，本端未接在线能力 → 占位。
 */
import { BookSource } from '../../../../data/entities/BookSource';
import type { BookSourceJson } from '../../../../data/entities/BookSource';
import { BookSourceRepository } from '../../../../data/repository/BookSourceRepository';
import { RuleComplete } from '../../../../help/RuleComplete';
import {
  draftBool,
  draftNumber,
  draftSet,
  draftSetBool,
  draftSetNumber,
  draftToSource,
  draftValue,
  sourceToDraft
} from './BookSourceEditFields';

export class BookSourceEditState {
  loading: boolean = true;
  saving: boolean = false;
  dirty: boolean = false;
  error: string = '';
}

export class BookSourceEditModel {
  private readonly repo: BookSourceRepository;
  private onState: (state: BookSourceEditState) => void;
  private draft: Record<string, Object | null> = {};
  private baseline: string = '';
  private originalUrl: string = '';
  state: BookSourceEditState = new BookSourceEditState();

  constructor(repo: BookSourceRepository, onState: (state: BookSourceEditState) => void) {
    this.repo = repo;
    this.onState = onState;
  }

  private emit(): void {
    this.onState(this.state);
  }

  /** 上游 load(sourceUrl)：sourceUrl 空 = 新建 */
  async load(sourceUrl: string): Promise<void> {
    this.state.loading = true;
    this.emit();
    try {
      let source: BookSource = new BookSource();
      if (sourceUrl.length > 0) {
        const found: BookSource | null = await this.repo.getBookSource(sourceUrl);
        if (found !== null) {
          source = found;
          this.originalUrl = found.bookSourceUrl;
        }
      }
      this.draft = sourceToDraft(source);
      this.baseline = JSON.stringify(this.draft);
      this.state.dirty = false;
      this.state.error = '';
    } catch (err) {
      this.state.error = (err as Error).message;
    } finally {
      this.state.loading = false;
      this.emit();
    }
  }

  field(path: string): string {
    return draftValue(this.draft, path);
  }

  /** 上游 updateField(path, value) */
  update(path: string, value: string): void {
    draftSet(this.draft, path, value);
    this.markDirty();
  }

  flag(key: string, fallback: boolean): boolean {
    return draftBool(this.draft, key, fallback);
  }

  setFlag(key: string, value: boolean): void {
    draftSetBool(this.draft, key, value);
    this.markDirty();
  }

  sourceType(): number {
    return draftNumber(this.draft, 'bookSourceType', 0);
  }

  setSourceType(type: number): void {
    draftSetNumber(this.draft, 'bookSourceType', type);
    this.markDirty();
  }

  private markDirty(): void {
    this.state.dirty = JSON.stringify(this.draft) !== this.baseline;
    this.emit();
  }

  /** 上游 currentSource() + completeRules()：草稿转实体，可选按 bookList 反推补全规则 */
  private buildSource(auto: boolean): BookSource {
    const source: BookSource = draftToSource(this.draft);
    if (auto) {
      const search = source.ruleSearch;
      if (search !== null) {
        search.name = RuleComplete.autoComplete(search.name, search.bookList, 1);
        search.author = RuleComplete.autoComplete(search.author, search.bookList, 1);
        search.kind = RuleComplete.autoComplete(search.kind, search.bookList, 1);
        search.wordCount = RuleComplete.autoComplete(search.wordCount, search.bookList, 1);
        search.lastChapter = RuleComplete.autoComplete(search.lastChapter, search.bookList, 1);
        search.intro = RuleComplete.autoComplete(search.intro, search.bookList, 1);
        search.coverUrl = RuleComplete.autoComplete(search.coverUrl, search.bookList, 3);
        search.bookUrl = RuleComplete.autoComplete(search.bookUrl, search.bookList, 2);
      }
      const explore = source.ruleExplore;
      if (explore !== null) {
        explore.name = RuleComplete.autoComplete(explore.name, explore.bookList, 1);
        explore.author = RuleComplete.autoComplete(explore.author, explore.bookList, 1);
        explore.kind = RuleComplete.autoComplete(explore.kind, explore.bookList, 1);
        explore.wordCount = RuleComplete.autoComplete(explore.wordCount, explore.bookList, 1);
        explore.lastChapter = RuleComplete.autoComplete(explore.lastChapter, explore.bookList, 1);
        explore.intro = RuleComplete.autoComplete(explore.intro, explore.bookList, 1);
        explore.coverUrl = RuleComplete.autoComplete(explore.coverUrl, explore.bookList, 3);
        explore.bookUrl = RuleComplete.autoComplete(explore.bookUrl, explore.bookList, 2);
      }
    }
    return source;
  }

  /**
   * 上游 save(effect)：校验 -> 补 lastUpdateTime -> 改名删旧行 -> upsert。
   * 返回保存后的 URL；失败抛 Error（页面 toast）。
   */
  async save(auto: boolean): Promise<string> {
    this.state.saving = true;
    this.emit();
    try {
      const source: BookSource = this.buildSource(auto);
      if (source.bookSourceUrl.trim().length === 0 || source.bookSourceName.trim().length === 0) {
        throw new Error('书源 URL 和名称不能为空');
      }
      if (this.state.dirty) {
        source.lastUpdateTime = Date.now();
      }
      await this.repo.upsert(source);
      const oldUrl: string = this.originalUrl;
      if (oldUrl.length > 0 && oldUrl !== source.bookSourceUrl) {
        await this.repo.delete(oldUrl);
      }
      this.originalUrl = source.bookSourceUrl;
      this.baseline = JSON.stringify(this.draft);
      this.state.dirty = false;
      this.state.error = '';
      return source.bookSourceUrl;
    } finally {
      this.state.saving = false;
      this.emit();
    }
  }

  /** 上游 importText(text)：JSON 对象 / 数组首个；旧版格式（ruleSearchUrl/ruleFindUrl）显式拒绝 */
  importText(text: string): void {
    const trimmed: string = text.trim();
    if (trimmed.indexOf('ruleSearchUrl') >= 0 || trimmed.indexOf('ruleFindUrl') >= 0) {
      throw new Error('旧版书源格式暂不支持');
    }
    let source: BookSource;
    if (trimmed.startsWith('[')) {
      const list: Object[] = JSON.parse(trimmed) as Object[];
      if (list.length === 0) {
        throw new Error('JSON 数组为空');
      }
      source = BookSource.fromJson(list[0] as BookSourceJson);
    } else if (trimmed.startsWith('{')) {
      source = BookSource.fromJson(JSON.parse(trimmed) as BookSourceJson);
    } else {
      throw new Error('格式不对');
    }
    this.draft = sourceToDraft(source);
    this.state.dirty = true;
    this.state.error = '';
    this.emit();
  }

  /** 上游 Copy / Share：整源 JSON（share 未接，仅用于复制） */
  exportJson(): string {
    return BookSource.toJson(this.buildSource(false));
  }
}