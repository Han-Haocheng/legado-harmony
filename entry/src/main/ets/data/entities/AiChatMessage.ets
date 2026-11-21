/**
 * AiChatMessage — 上游 data/entities/AiChatMessage.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 ai_chat_messages；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class AiChatMessage {
  id: string = '';
  conversationId: string = '';
  role: string = '';
  partsJson: string = '';
  createdAt: number = Date.now();
  branchIndex: number = 0;
  isSelected: boolean = true;
  parentMessageId: string | null = null;
  thinkingDuration: number = 0;
}
