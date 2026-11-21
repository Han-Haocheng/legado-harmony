import { relationalStore } from '@kit.ArkData';
import { AiChatConversation } from './entities/AiChatConversation';
import { AiChatMessage } from './entities/AiChatMessage';
import { BranchCount } from './entities/BranchCount';
import { AiChatDao } from './dao/AiChatDao';

/**
 * AiChatDao 的 RDB 实现（上游 data/dao/AiChatDao.kt）。
 *
 * SQL 常量都由上游 @Query 经「Kotlin 常量内联 → 1.0 历史表列名改写 → 命名参数换 ? 」生成，
 * 不要在方法体里另写 SQL：改了上游查询就重跑 .agents 里的生成器。
 * 历史表的结果集列名是 snake_case，read() 按 LegacyColumnMap 的上游列 → 本端列取列；
 * book_sources_part 视图是 camelCase，两者都可能是 BookSourcePart 的来源，所以按双名列解析。
 */

const SQL_OBSERVE_CONVERSATIONS: string = "SELECT * FROM ai_chat_conversations ORDER BY updatedAt DESC";

const SQL_OBSERVE_MESSAGES: string = "SELECT * FROM ai_chat_messages WHERE conversationId = ? ORDER BY createdAt ASC";

const SQL_OBSERVE_SELECTED_MESSAGES: string = "SELECT * FROM ai_chat_messages WHERE conversationId = ? AND isSelected = 1 ORDER BY createdAt ASC";

const SQL_COUNT_BRANCHES: string = "SELECT COUNT(*) FROM ai_chat_messages WHERE parentMessageId = ?";

const SQL_GET_BRANCHES: string = "SELECT * FROM ai_chat_messages WHERE parentMessageId = ? ORDER BY branchIndex ASC";

const SQL_GET_BRANCH_COUNTS: string = "SELECT parentMessageId, COUNT(*) as cnt FROM ai_chat_messages WHERE conversationId = ? AND parentMessageId IS NOT NULL GROUP BY parentMessageId";

const SQL_DESELECT_ASSISTANT_AFTER: string = "UPDATE ai_chat_messages SET isSelected = 0 WHERE conversationId = ? AND createdAt > ? AND role = 'assistant'";

const SQL_SELECT_BRANCH: string = "UPDATE ai_chat_messages SET isSelected = 1 WHERE id = ?";

const SQL_DESELECT_ALL: string = "UPDATE ai_chat_messages SET isSelected = 0 WHERE conversationId = ?";

const SQL_GET_CONVERSATION: string = "SELECT * FROM ai_chat_conversations WHERE id = ?";

const SQL_GET_MESSAGE: string = "SELECT * FROM ai_chat_messages WHERE id = ?";

const SQL_UPDATE_CONVERSATION_TITLE: string = "UPDATE ai_chat_conversations SET title = ?, updatedAt = ? WHERE id = ?";

const SQL_UPDATE_CONVERSATION_REASONING_LEVEL: string = "UPDATE ai_chat_conversations SET reasoningLevel = ?, updatedAt = ? WHERE id = ?";

const SQL_TOUCH_CONVERSATION: string = "UPDATE ai_chat_conversations SET updatedAt = ? WHERE id = ?";

const SQL_DELETE_CONVERSATION: string = "DELETE FROM ai_chat_conversations WHERE id = ?";

const SQL_DELETE_MESSAGES_BY_CONVERSATION: string = "DELETE FROM ai_chat_messages WHERE conversationId = ?";

export class AiChatDaoImpl implements AiChatDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async observeConversations(): Promise<AiChatConversation[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_OBSERVE_CONVERSATIONS, []);
    try {
      const list: AiChatConversation[] = [];
      while (rs.goToNextRow()) {
        list.push(AiChatDaoImpl.read("AiChatConversation", rs) as AiChatConversation);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async observeMessages(conversationId: string): Promise<AiChatMessage[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_OBSERVE_MESSAGES, [conversationId]);
    try {
      const list: AiChatMessage[] = [];
      while (rs.goToNextRow()) {
        list.push(AiChatDaoImpl.read("AiChatMessage", rs) as AiChatMessage);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async observeSelectedMessages(conversationId: string): Promise<AiChatMessage[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_OBSERVE_SELECTED_MESSAGES, [conversationId]);
    try {
      const list: AiChatMessage[] = [];
      while (rs.goToNextRow()) {
        list.push(AiChatDaoImpl.read("AiChatMessage", rs) as AiChatMessage);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async countBranches(parentMessageId: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_COUNT_BRANCHES, [parentMessageId]);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async getBranches(parentMessageId: string): Promise<AiChatMessage[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BRANCHES, [parentMessageId]);
    try {
      const list: AiChatMessage[] = [];
      while (rs.goToNextRow()) {
        list.push(AiChatDaoImpl.read("AiChatMessage", rs) as AiChatMessage);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBranchCounts(conversationId: string): Promise<BranchCount[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BRANCH_COUNTS, [conversationId]);
    try {
      const list: BranchCount[] = [];
      while (rs.goToNextRow()) {
        list.push(AiChatDaoImpl.read("BranchCount", rs) as BranchCount);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async deselectAssistantAfter(conversationId: string, afterTimestamp: number): Promise<void> {
    await this.store.executeSql(SQL_DESELECT_ASSISTANT_AFTER, [conversationId, afterTimestamp]);
  }

  async selectBranch(messageId: string): Promise<void> {
    await this.store.executeSql(SQL_SELECT_BRANCH, [messageId]);
  }

  async deselectAll(conversationId: string): Promise<void> {
    await this.store.executeSql(SQL_DESELECT_ALL, [conversationId]);
  }

  async getConversation(id: string): Promise<AiChatConversation | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_CONVERSATION, [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiChatDaoImpl.read("AiChatConversation", rs) as AiChatConversation;
    } finally {
      rs.close();
    }
  }

  async getMessage(id: string): Promise<AiChatMessage | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_MESSAGE, [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiChatDaoImpl.read("AiChatMessage", rs) as AiChatMessage;
    } finally {
      rs.close();
    }
  }

  async insertConversation(conversation: AiChatConversation): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_chat_conversations(id, title, reasoningLevel, modelProfileId, createdAt, updatedAt) VALUES(?,?,?,?,?,?)", AiChatDaoImpl.valuesAiChatConversation(conversation));
  }

  async insertMessage(message: AiChatMessage): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_chat_messages(id, conversationId, role, partsJson, createdAt, branchIndex, isSelected, parentMessageId, thinkingDuration) VALUES(?,?,?,?,?,?,?,?,?)", AiChatDaoImpl.valuesAiChatMessage(message));
  }

  async updateConversationTitle(conversationId: string, title: string, updatedAt: number): Promise<void> {
    await this.store.executeSql(SQL_UPDATE_CONVERSATION_TITLE, [title, updatedAt, conversationId]);
  }

  async updateConversationReasoningLevel(conversationId: string, reasoningLevel: string, updatedAt: number): Promise<void> {
    await this.store.executeSql(SQL_UPDATE_CONVERSATION_REASONING_LEVEL, [reasoningLevel, updatedAt, conversationId]);
  }

  async touchConversation(conversationId: string, updatedAt: number): Promise<void> {
    await this.store.executeSql(SQL_TOUCH_CONVERSATION, [updatedAt, conversationId]);
  }

  async deleteConversation(conversationId: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_CONVERSATION, [conversationId]);
  }

  async deleteMessagesByConversation(conversationId: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_MESSAGES_BY_CONVERSATION, [conversationId]);
  }

  /** 行 → 实体 / 投影；只读结果集里真实存在的列（显式列表查询可能缺列，缺列保留默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): AiChatConversation | AiChatMessage | BranchCount {
    if (entity === "AiChatConversation") {
      const m: AiChatConversation = new AiChatConversation();
      const i0: number = AiChatDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = AiChatDaoImpl.idx(rs, "title");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.title = rs.getString(i1);
      }
      const i2: number = AiChatDaoImpl.idx(rs, "reasoningLevel");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.reasoningLevel = rs.getString(i2);
      }
      const i3: number = AiChatDaoImpl.idx(rs, "modelProfileId");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.modelProfileId = rs.getString(i3);
      }
      const i4: number = AiChatDaoImpl.idx(rs, "createdAt");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.createdAt = rs.getLong(i4);
      }
      const i5: number = AiChatDaoImpl.idx(rs, "updatedAt");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.updatedAt = rs.getLong(i5);
      }
      return m;
    }
    if (entity === "AiChatMessage") {
      const m: AiChatMessage = new AiChatMessage();
      const i0: number = AiChatDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = AiChatDaoImpl.idx(rs, "conversationId");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.conversationId = rs.getString(i1);
      }
      const i2: number = AiChatDaoImpl.idx(rs, "role");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.role = rs.getString(i2);
      }
      const i3: number = AiChatDaoImpl.idx(rs, "partsJson");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.partsJson = rs.getString(i3);
      }
      const i4: number = AiChatDaoImpl.idx(rs, "createdAt");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.createdAt = rs.getLong(i4);
      }
      const i5: number = AiChatDaoImpl.idx(rs, "branchIndex");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.branchIndex = rs.getLong(i5);
      }
      const i6: number = AiChatDaoImpl.idx(rs, "isSelected");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.isSelected = rs.getLong(i6) !== 0;
      }
      const i7: number = AiChatDaoImpl.idx(rs, "parentMessageId");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.parentMessageId = rs.getString(i7);
      }
      const i8: number = AiChatDaoImpl.idx(rs, "thinkingDuration");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.thinkingDuration = rs.getLong(i8);
      }
      return m;
    }
    if (entity === "BranchCount") {
      const m: BranchCount = new BranchCount();
      const i0: number = AiChatDaoImpl.idx(rs, "parentMessageId");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.parentMessageId = rs.getString(i0);
      }
      const i1: number = AiChatDaoImpl.idx(rs, "cnt");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.cnt = rs.getLong(i1);
      }
      return m;
    }
    throw new Error("未知实体: " + entity);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** 先按历史表列名（snake_case）找，找不到再按上游列名（视图 / 别名）找 */
  private static idxAny(rs: relationalStore.ResultSet, primary: string, fallback: string): number {
    const primaryIndex: number = AiChatDaoImpl.idx(rs, primary);
    return primaryIndex >= 0 ? primaryIndex : AiChatDaoImpl.idx(rs, fallback);
  }

  /** AiChatConversation → 全列绑定值（boolean 落 1/0） */
  private static valuesAiChatConversation(m: AiChatConversation): relationalStore.ValueType[] {
    return [m.id, m.title, m.reasoningLevel, m.modelProfileId, m.createdAt, m.updatedAt];
  }

  /** AiChatConversation → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesAiChatConversation(m: AiChatConversation): relationalStore.ValueType[] {
    return [m.title, m.reasoningLevel, m.modelProfileId, m.createdAt, m.updatedAt, m.id];
  }

  /** AiChatConversation → DELETE 的主键绑定值 */
  private static pkValuesAiChatConversation(m: AiChatConversation): relationalStore.ValueType[] {
    return [m.id];
  }

  /** AiChatMessage → 全列绑定值（boolean 落 1/0） */
  private static valuesAiChatMessage(m: AiChatMessage): relationalStore.ValueType[] {
    return [m.id, m.conversationId, m.role, m.partsJson, m.createdAt, m.branchIndex, m.isSelected ? 1 : 0, m.parentMessageId, m.thinkingDuration];
  }

  /** AiChatMessage → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesAiChatMessage(m: AiChatMessage): relationalStore.ValueType[] {
    return [m.conversationId, m.role, m.partsJson, m.createdAt, m.branchIndex, m.isSelected ? 1 : 0, m.parentMessageId, m.thinkingDuration, m.id];
  }

  /** AiChatMessage → DELETE 的主键绑定值 */
  private static pkValuesAiChatMessage(m: AiChatMessage): relationalStore.ValueType[] {
    return [m.id];
  }
}
