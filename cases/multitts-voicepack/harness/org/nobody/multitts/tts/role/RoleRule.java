package org.nobody.multitts.tts.role;

import java.util.regex.Pattern;

/**
 * Harness-only POJO（只有字段声明）。
 * 转写自 tts/role/RoleRule.java:8-22；无参构造置 mode=2（同 :32-34）。
 * pattern 是运行期派生字段，yaml 不写。
 */
public class RoleRule {
  public boolean activate;
  public String group;
  public boolean isAbstract;
  public boolean matchAfter;
  public boolean matchBefore;
  public String message;
  public int mode;
  public String name;
  public Pattern pattern;
  public String regex;
  public String speakerId;
  public String speakerName;

  public RoleRule() {
    this.mode = 2;
  }
}
