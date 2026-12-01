import { AiToolCall, AiToolDefinition, AiToolResult } from '../model/AiModels';

/**
 * AiToolGateway —— 上游 domain/gateway/AiToolGateway.kt（11 行，3 个方法）逐项复刻。
 *
 * 形态差异：上游两个同步方法在本端也走 Promise（与同批其他 gateway 一致：实现类背后是异步装配）。
 */
export interface AiToolGateway {
  /** 上游 fun availableTools(): List<AiToolDefinition> */
  availableTools(): Promise<AiToolDefinition[]>;

  /** 上游 fun requiresConfirmation(toolName: String): Boolean */
  requiresConfirmation(toolName: string): Promise<boolean>;

  /** 上游 suspend fun execute(call: AiToolCall): AiToolResult */
  execute(call: AiToolCall): Promise<AiToolResult>;
}
