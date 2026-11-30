import { BookshelfSettings } from '../../help/config/settings/BookshelfSettings';

/** 逐项取自上游 `domain/gateway/BookshelfSettingsGateway.kt`（8 行）；Flow 形态与 BookExportSettingsGateway 同改。 */
export interface BookshelfSettingsGateway {
  readonly currentSettings: BookshelfSettings;

  readonly settings: BookshelfSettings;

  update(transform: (settings: BookshelfSettings) => BookshelfSettings): Promise<void>;

  subscribe(listener: () => void): () => void;
}
