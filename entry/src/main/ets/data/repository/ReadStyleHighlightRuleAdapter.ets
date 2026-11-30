import { ReadHighlightRule } from '../../help/config/ReadBookConfig';
import { HighlightRule } from '../entities/HighlightRule';
import { HighlightRuleRepository } from './HighlightRuleRepository';
import { ReadStyleHighlightRulePort } from './ReadBookStyleConfigRepository';
import { Logger } from '../../utils/AppLog';

/**
 * `ReadStyleHighlightRulePort` → `HighlightRuleRepository` 的薄适配。
 *
 * 为什么需要适配而不是直接注入仓储：端口是**同步**契约（上面 ReadBookStyleConfigRepository 的
 * deleteStylesAt / exportConfigsJson 都是同步方法，网关 ReadStyleGateway 也是同步签名），
 * 而 `HighlightRuleRepository` 三个方法返回 Promise（DAO 只有异步形态）。同步方法里无法 await，
 * 因此本适配器持有一份规则快照：
 *   - 读（load）走内存快照，判据与仓储内部 `matchesConfig` 一致
 *     （configName 为空 = 全局规则；否则按 JSON 数组里是否含该名字）；
 *   - 写（removeConfigBinding / saveForConfig）串行排队交给真实仓储，成功后重取快照。
 *
 * ⚠️ 与上游的唯一语义差异（C 类，本端平台形态所致）：写操作在同步返回之后才真正落库，
 *   同一事件循环轮次内紧接着的 load 读到的仍是写前快照。上游是同步落库、立即可读。
 *   装配点必须 `await adapter.initialize()` 一次，否则快照为空（load 返回空数组 = 导出丢规则）。
 */
export class ReadStyleHighlightRuleAdapter implements ReadStyleHighlightRulePort {
  private readonly repository: HighlightRuleRepository;
  private rules: ReadHighlightRule[] = [];
  private writeChain: Promise<void> = Promise.resolve();

  constructor(repository: HighlightRuleRepository) {
    this.repository = repository;
  }

  /** 预热快照：装配点必须 await 一次（否则 load 返回空） */
  async initialize(): Promise<void> {
    await this.refresh();
  }

  /** 端口 load：同步读取快照（判据同 HighlightRuleRepository.matchesConfig） */
  load(configName: string): ReadHighlightRule[] {
    const result: ReadHighlightRule[] = [];
    for (const rule of this.rules) {
      if (ReadStyleHighlightRuleAdapter.matchesConfig(rule, configName)) result.push(rule);
    }
    return result;
  }

  /** 端口 removeConfigBinding：排队落库，成功后刷新快照 */
  removeConfigBinding(configName: string): void {
    this.enqueue(async (): Promise<void> => {
      await this.repository.removeConfigBinding(configName);
      await this.refresh();
    }, 'removeConfigBinding(' + configName + ')');
  }

  /** 端口 saveForConfig：排队落库，成功后刷新快照 */
  saveForConfig(rules: ReadHighlightRule[], configName: string | null): void {
    const entities: HighlightRule[] = [];
    for (const rule of rules) entities.push(ReadStyleHighlightRuleAdapter.toEntity(rule));
    this.enqueue(async (): Promise<void> => {
      await this.repository.saveForConfig(entities, configName);
      await this.refresh();
    }, 'saveForConfig(' + String(configName) + ')');
  }

  private async refresh(): Promise<void> {
    const all: HighlightRule[] = await this.repository.loadAll();
    const mapped: ReadHighlightRule[] = [];
    for (const rule of all) mapped.push(ReadStyleHighlightRuleAdapter.toReadRule(rule));
    this.rules = mapped;
  }

  /** 串行写队列：端口方法是同步的，落库顺序仍需与调用顺序一致 */
  private enqueue(task: () => Promise<void>, label: string): void {
    this.writeChain = this.writeChain.then(task).catch((error: Error) => {
      Logger.error('ReadStyleHighlightRuleAdapter 写失败 ' + label + ': ' + error.message);
    });
  }

  /** 上游 HighlightRule.matchesConfig(configName)：configName 为空即全局规则 */
  private static matchesConfig(rule: ReadHighlightRule, configName: string): boolean {
    const bound: string | null = rule.configName;
    if (bound === null || bound.trim().length === 0) return true;
    return HighlightRuleRepository.configNames(bound).indexOf(configName) >= 0;
  }

  /** 实体 → 排版用规则（字段一一对应，纯搬运） */
  private static toReadRule(rule: HighlightRule): ReadHighlightRule {
    const out: ReadHighlightRule = new ReadHighlightRule();
    out.id = rule.id;
    out.name = rule.name;
    out.pattern = rule.pattern;
    out.sampleText = rule.sampleText;
    out.targetScope = rule.targetScope;
    out.enabled = rule.enabled;
    out.position = rule.position;
    out.textColor = rule.textColor;
    out.bgColor = rule.bgColor;
    out.underlineMode = rule.underlineMode;
    out.underlineColor = rule.underlineColor;
    out.underlineWidth = rule.underlineWidth;
    out.underlineOffset = rule.underlineOffset;
    out.underlineSvgPath = rule.underlineSvgPath;
    out.bgImage = rule.bgImage;
    out.bgImageFit = rule.bgImageFit;
    out.bgImageScale = rule.bgImageScale;
    out.configName = rule.configName;
    out.fontPath = rule.fontPath;
    out.fontWeight = rule.fontWeight;
    out.isItalic = rule.isItalic;
    out.fontSizeOffset = rule.fontSizeOffset;
    out.npLeft = rule.npLeft;
    out.npRight = rule.npRight;
    out.npTop = rule.npTop;
    out.npBottom = rule.npBottom;
    out.manualNineSlice = rule.manualNineSlice;
    out.letterSpacingBefore = rule.letterSpacingBefore;
    out.letterSpacingAfter = rule.letterSpacingAfter;
    out.lineSpacingTop = rule.lineSpacingTop;
    out.lineSpacingBottom = rule.lineSpacingBottom;
    out.bgLengthOffsetLeft = rule.bgLengthOffsetLeft;
    out.bgLengthOffsetRight = rule.bgLengthOffsetRight;
    out.borderColor = rule.borderColor;
    out.borderWidth = rule.borderWidth;
    out.borderRadius = rule.borderRadius;
    return out;
  }

  /** 排版用规则 → 实体（saveForConfig 的反向搬运） */
  private static toEntity(rule: ReadHighlightRule): HighlightRule {
    const out: HighlightRule = new HighlightRule();
    out.id = rule.id;
    out.name = rule.name;
    out.pattern = rule.pattern;
    out.sampleText = rule.sampleText;
    out.targetScope = rule.targetScope;
    out.enabled = rule.enabled;
    out.position = rule.position;
    out.textColor = rule.textColor;
    out.bgColor = rule.bgColor;
    out.underlineMode = rule.underlineMode;
    out.underlineColor = rule.underlineColor;
    out.underlineWidth = rule.underlineWidth;
    out.underlineOffset = rule.underlineOffset;
    out.underlineSvgPath = rule.underlineSvgPath;
    out.bgImage = rule.bgImage;
    out.bgImageFit = rule.bgImageFit;
    out.bgImageScale = rule.bgImageScale;
    out.configName = rule.configName;
    out.fontPath = rule.fontPath;
    out.fontWeight = rule.fontWeight;
    out.isItalic = rule.isItalic;
    out.fontSizeOffset = rule.fontSizeOffset;
    out.npLeft = rule.npLeft;
    out.npRight = rule.npRight;
    out.npTop = rule.npTop;
    out.npBottom = rule.npBottom;
    out.manualNineSlice = rule.manualNineSlice;
    out.letterSpacingBefore = rule.letterSpacingBefore;
    out.letterSpacingAfter = rule.letterSpacingAfter;
    out.lineSpacingTop = rule.lineSpacingTop;
    out.lineSpacingBottom = rule.lineSpacingBottom;
    out.bgLengthOffsetLeft = rule.bgLengthOffsetLeft;
    out.bgLengthOffsetRight = rule.bgLengthOffsetRight;
    out.borderColor = rule.borderColor;
    out.borderWidth = rule.borderWidth;
    out.borderRadius = rule.borderRadius;
    return out;
  }
}
