package org.nobody.multitts.tts.engine;

/**
 * Harness-only POJO（只有字段声明，无方法体）。
 * 字段转写自 MultiTTS 1.8.3 反编译产物 P/tts/engine/Engine.java:10-17
 * （code / count(transient) / header / name / note / param / type / url）。
 * 用途：让 SnakeYAML 解析 yaml 里的 !!org.nobody.multitts.tts.engine.Engine 标签，
 * 用「上游自己的解析器 + 上游自己的模型」当 golden 参照；它不是移植产物。
 */
public class Engine {
  public String code;
  public transient int count;
  public String header;
  public String name;
  public String note;
  public String param;
  public String type;
  public String url;
}
