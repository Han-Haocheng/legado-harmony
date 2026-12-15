package org.nobody.multitts.tts.speaker;

/**
 * Harness-only POJO（只有字段声明）。
 * 字段集转写自 MultiTTS 1.8.3 反编译产物 P/tts/speaker/Speaker.java:12-29。
 * 无参构造只置 pitch=1.0（同 Speaker.java:27-29），其余保持 Java 零值 ——
 * 这正是 SnakeYAML 绑定时缺字段的取值，是 golden 的口径。
 */
public class Speaker {
  public String avatar;
  public String code;
  public String desc;
  public String extendUI;
  public short gender;
  public String group;
  public String id;
  public String locale;
  public String name;
  public String note;
  public String param;
  public float pitch;
  public int sampleRate;
  public float speed;
  public short type;
  public float volume;

  public Speaker() {
    this.pitch = 1.0f;
  }
}
