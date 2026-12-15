package org.nobody.multitts.tts.role;

import org.nobody.multitts.ui.common.PairItem;

/** Harness-only POJO；转写自 tts/role/VoiceItem.java:6-12（activate/group/id + PairItem 的 name/value）。 */
public class VoiceItem extends PairItem {
  public boolean activate;
  public String group;
  public String id;

  public VoiceItem() {
    super();
  }
}
