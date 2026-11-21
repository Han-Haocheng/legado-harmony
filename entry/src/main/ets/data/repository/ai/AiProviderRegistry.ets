/**
 * 上游 `data/repository/ai/AiProviderRegistry.kt`（15 行）逐行转写。
 * 协议标识 -> handler 的映射；未注册协议抛错（上游 error("Unsupported AI protocol")）。
 */
import { AiProtocolHandler } from './AiProtocolHandler';

export class AiProviderRegistry {
  private readonly handlers: AiProtocolHandler[];

  constructor(handlers: AiProtocolHandler[]) {
    this.handlers = handlers;
  }

  handlerFor(protocol: string): AiProtocolHandler {
    for (const handler of this.handlers) {
      if (handler.protocols().indexOf(protocol) >= 0) {
        return handler;
      }
    }
    throw new Error('Unsupported AI protocol: ' + protocol);
  }

  hasHandler(protocol: string): boolean {
    for (const handler of this.handlers) {
      if (handler.protocols().indexOf(protocol) >= 0) {
        return true;
      }
    }
    return false;
  }
}
