import java.nio.file.*;
import java.util.*;
import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.nobody.multitts.tts.engine.*;
import org.nobody.multitts.tts.speaker.Speaker;
import org.nobody.multitts.tts.role.*;

/**
 * MultiTTS 语音包解析的 golden 参照实现（oracle）。
 * 解析器是 SnakeYAML —— MultiTTS 1.8.3 自己用的那个（P2/a.java 的 k(InputStream,Class) 即 Yaml.loadAs）；
 * 模型是 harness/org/nobody/... 下按反编译产物逐字段声明的 POJO。
 * 因此「引擎/角色/语音池」三类文件的期望值 = 上游自己的解析器 + 上游自己的模型，不是本端实现的副本。
 * 唯一例外是错误码/错误文本：属本端规格，双侧独立实现对齐（见 README「证据边界」）。
 * 输出契约：JSON 数组 [{scenario, results:[{case, value}]}]（verify-fidelity --items results --field value）。
 */
public class Oracle {

  /** 允许的 yaml 全局标签：MultiTTS 自己写出的四类。其余一律显式报错（不静默丢）。 */
  static final List<String> KNOWN_TAGS = Arrays.asList(
      "!!org.nobody.multitts.tts.engine.EngineConfig",
      "!!org.nobody.multitts.tts.speaker.Speaker",
      "!!org.nobody.multitts.tts.role.VoiceItem",
      "!!org.nobody.multitts.tts.role.RoleConfig");

  static final String[] FILES = { "engines.yaml", "config.yaml", "voice_pool.yaml", "roles.yaml" };
  static final String[] ENGINE_FIELDS = { "code", "count", "header", "name", "note", "param", "type", "url" };
  static final String[] SPEAKER_FIELDS = { "avatar", "code", "desc", "extendUI", "gender", "group", "id", "locale",
      "name", "note", "param", "pitch", "sampleRate", "speed", "type", "volume" };
  static final String[] POOL_FIELDS = { "activate", "group", "id", "name", "value" };
  static final String[] ROLE_FIELDS = { "activate", "group", "isAbstract", "matchAfter", "matchBefore", "message",
      "mode", "name", "regexLength", "speakerId", "speakerName" };

  static Yaml yaml() {
    LoaderOptions options = new LoaderOptions();
    options.setTagInspector(tag -> true);   // SnakeYAML 2.x 默认禁全局标签；上游用的旧版允许，故显式放开
    return new Yaml(options);
  }

  static final class PackError extends RuntimeException {
    final String code;
    PackError(String code, String message) { super(message); this.code = code; }
  }

  static String read(String path) throws Exception {
    return new String(Files.readAllBytes(Paths.get(path)), "UTF-8");
  }

  static String scanUnknownTag(Map<String, String> texts) {
    for (String name : FILES) {
      String text = texts.get(name);
      if (text == null) continue;
      String[] lines = text.split("\n", -1);
      for (int i = 0; i < lines.length; i++) {
        String line = lines[i];
        String trimmed = line.trim();
        if (trimmed.startsWith("#")) continue;
        int at = trimmed.indexOf("!!");
        if (at < 0) continue;
        int end = at + 2;
        while (end < trimmed.length() && "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$.".indexOf(trimmed.charAt(end)) >= 0) end++;
        String tag = trimmed.substring(at, end);
        if (!KNOWN_TAGS.contains(tag)) return tag + " (line " + (i + 1) + ")";
      }
    }
    return null;
  }

  /** 读四个文件；缺任一件显式报错（不做内置清单回落）。 */
  static Map<String, String> readAll(String root, List<String> outMissing) throws Exception {
    Map<String, String> texts = new LinkedHashMap<>();
    for (String name : FILES) {
      Path p = Paths.get(root, name);
      if (Files.isRegularFile(p)) texts.put(name, read(p.toString()));
      else outMissing.add(name);
    }
    return texts;
  }

  @SuppressWarnings("unchecked")
  static void runPackScenario(List<Object[]> results, String scenario, String root) {
    List<String> missing = new ArrayList<>();
    Map<String, String> texts;
    try {
      texts = readAll(root, missing);
    } catch (Exception e) {
      throw new RuntimeException(e);
    }
    if (!missing.isEmpty()) {
      Collections.sort(missing);
      throw new PackError("E_MISSING_FILE", "missing file(s): " + String.join(", ", missing));
    }
    String badTag = scanUnknownTag(texts);
    if (badTag != null) throw new PackError("E_UNKNOWN_TAG", "unsupported yaml tag: " + badTag);

    EngineConfig engineConfig;
    Object config;
    Object pool;
    RoleConfig roleConfig;
    try {
      Yaml y = yaml();
      engineConfig = y.loadAs(texts.get("engines.yaml"), EngineConfig.class);
      config = y.load(texts.get("config.yaml"));
      pool = y.load(texts.get("voice_pool.yaml"));
      roleConfig = y.loadAs(texts.get("roles.yaml"), RoleConfig.class);
    } catch (RuntimeException e) {
      throw new PackError("E_MALFORMED", "yaml parse failed: " + e.getClass().getSimpleName());
    }
    List<Engine> engines = engineConfig == null ? null : engineConfig.engines;
    if (engines == null || engines.isEmpty()) throw new PackError("E_EMPTY_ENGINES", "engines.yaml has no engines list");
    Set<String> codes = new LinkedHashSet<>();
    for (Engine e : engines) codes.add(e.code);

    Map<String, List<Speaker>> groups = new LinkedHashMap<>();
    if (config instanceof Map) {
      for (Map.Entry<Object, Object> en : ((Map<Object, Object>) config).entrySet()) {
        String key = String.valueOf(en.getKey());
        List<Speaker> list = new ArrayList<>();
        if (en.getValue() instanceof List) {
          for (Object item : (List<Object>) en.getValue()) {
            if (item instanceof Speaker) list.add((Speaker) item); else list.add(new Speaker());
          }
        }
        groups.put(key, list);
      }
    }
    Map<String, List<VoiceItem>> poolGroups = new LinkedHashMap<>();
    if (pool instanceof Map) {
      for (Map.Entry<Object, Object> en : ((Map<Object, Object>) pool).entrySet()) {
        List<VoiceItem> list = new ArrayList<>();
        if (en.getValue() instanceof List) {
          for (Object item : (List<Object>) en.getValue()) {
            if (item instanceof VoiceItem) list.add((VoiceItem) item); else list.add(new VoiceItem());
          }
        }
        poolGroups.put(String.valueOf(en.getKey()), list);
      }
    }
    List<RoleRule> roles = roleConfig == null || roleConfig.roles == null ? new ArrayList<>() : roleConfig.roles;

    // 未知引擎 code：config 组名 → voicePool value 前缀 → role speakerId 前缀（取首个）
    for (String key : groups.keySet()) {
      if (!codes.contains(key)) throw new PackError("E_UNKNOWN_ENGINE",
          "unknown engine code: " + key + " (referenced by config group)");
    }
    for (List<VoiceItem> list : poolGroups.values()) {
      for (VoiceItem item : list) {
        String prefix = prefixOf(item.value);
        if (prefix != null && !codes.contains(prefix)) throw new PackError("E_UNKNOWN_ENGINE",
            "unknown engine code: " + prefix + " (referenced by voice pool value)");
      }
    }
    for (RoleRule r : roles) {
      String prefix = prefixOf(r.speakerId);
      if (prefix != null && !codes.contains(prefix)) throw new PackError("E_UNKNOWN_ENGINE",
          "unknown engine code: " + prefix + " (referenced by role speakerId)");
    }

    put(results, scenario, "engines.count", str(engines.size()));
    for (int i = 0; i < engines.size(); i++) {
      Engine e = engines.get(i);
      put(results, scenario, "engines[" + i + "].code", str(e.code));
      put(results, scenario, "engines[" + i + "].count", str(e.count));
      put(results, scenario, "engines[" + i + "].header", str(e.header));
      put(results, scenario, "engines[" + i + "].name", str(e.name));
      put(results, scenario, "engines[" + i + "].note", str(e.note));
      put(results, scenario, "engines[" + i + "].param", str(e.param));
      put(results, scenario, "engines[" + i + "].type", str(e.type));
      put(results, scenario, "engines[" + i + "].url", str(e.url));
    }
    List<String> groupNames = new ArrayList<>();
    for (Map.Entry<String, List<Speaker>> en : groups.entrySet()) {
      groupNames.add(en.getKey());
      List<Speaker> list = en.getValue();
      put(results, scenario, "config." + en.getKey() + ".count", str(list.size()));
      for (int i = 0; i < list.size(); i++) {
        Speaker s = list.get(i);
        String p = "config." + en.getKey() + "[" + i + "].";
        put(results, scenario, p + "avatar", str(s.avatar));
        put(results, scenario, p + "code", str(s.code));
        put(results, scenario, p + "desc", str(s.desc));
        put(results, scenario, p + "extendUI", str(s.extendUI));
        put(results, scenario, p + "gender", str(s.gender));
        put(results, scenario, p + "group", str(s.group));
        put(results, scenario, p + "id", str(s.id));
        put(results, scenario, p + "locale", str(s.locale));
        put(results, scenario, p + "name", str(s.name));
        put(results, scenario, p + "note", str(s.note));
        put(results, scenario, p + "param", str(s.param));
        put(results, scenario, p + "pitch", flt(s.pitch));
        put(results, scenario, p + "sampleRate", str(s.sampleRate));
        put(results, scenario, p + "speed", flt(s.speed));
        put(results, scenario, p + "type", str(s.type));
        put(results, scenario, p + "volume", flt(s.volume));
      }
    }
    put(results, scenario, "config.groups", String.join(",", groupNames));
    List<String> poolNames = new ArrayList<>();
    for (Map.Entry<String, List<VoiceItem>> en : poolGroups.entrySet()) {
      poolNames.add(en.getKey());
      List<VoiceItem> list = en.getValue();
      put(results, scenario, "pool." + en.getKey() + ".count", str(list.size()));
      for (int i = 0; i < list.size(); i++) {
        VoiceItem v = list.get(i);
        String p = "pool." + en.getKey() + "[" + i + "].";
        put(results, scenario, p + "activate", str(v.activate));
        put(results, scenario, p + "group", str(v.group));
        put(results, scenario, p + "id", str(v.id));
        put(results, scenario, p + "name", str(v.name));
        put(results, scenario, p + "value", str(v.value));
      }
    }
    put(results, scenario, "pool.groups", String.join(",", poolNames));
    put(results, scenario, "roles.count", str(roles.size()));
    for (int i = 0; i < roles.size(); i++) {
      RoleRule r = roles.get(i);
      String p = "roles[" + i + "].";
      put(results, scenario, p + "activate", str(r.activate));
      put(results, scenario, p + "group", str(r.group));
      put(results, scenario, p + "isAbstract", str(r.isAbstract));
      put(results, scenario, p + "matchAfter", str(r.matchAfter));
      put(results, scenario, p + "matchBefore", str(r.matchBefore));
      put(results, scenario, p + "message", str(r.message));
      put(results, scenario, p + "mode", str(r.mode));
      put(results, scenario, p + "name", str(r.name));
      put(results, scenario, p + "regexLength", str(r.regex == null ? -1 : r.regex.length()));
      put(results, scenario, p + "speakerId", str(r.speakerId));
      put(results, scenario, p + "speakerName", str(r.speakerName));
    }
  }

  static String prefixOf(String value) {
    if (value == null) return null;
    int at = value.indexOf("_");
    if (at <= 0) return null;
    return value.substring(0, at);
  }

  static void runArchiveScenario(List<Object[]> results, String scenario, String entriesPath) throws Exception {
    List<String> entries = new ArrayList<>();
    for (String line : read(entriesPath).split("\n", -1)) {
      if (!line.trim().isEmpty()) entries.add(line.trim());
    }
    String[] keys = { "engines.yaml", "config.yaml", "voice_pool.yaml", "roles.yaml" };
    List<String> missing = new ArrayList<>();
    Map<String, String> hit = new LinkedHashMap<>();
    for (String key : keys) {
      String found = null;
      for (String entry : entries) {
        if (entry.endsWith("/")) continue;
        int slash = entry.lastIndexOf(47);
        String base = slash < 0 ? entry : entry.substring(slash + 1);
        if (base.equalsIgnoreCase(key)) { found = entry; break; }
      }
      if (found == null) missing.add(key); else hit.put(key, found);
    }
    put(results, scenario, "archive.engines", str(hit.get("engines.yaml")));
    put(results, scenario, "archive.config", str(hit.get("config.yaml")));
    put(results, scenario, "archive.voicePool", str(hit.get("voice_pool.yaml")));
    put(results, scenario, "archive.roles", str(hit.get("roles.yaml")));
    put(results, scenario, "archive.missing", missing.isEmpty() ? "" : String.join(", ", missing));
  }

  static void runErrorScenario(List<Object[]> results, String scenario, String root) {
    try {
      runPackScenario(new ArrayList<>(), "probe", root);
      put(results, scenario, "code", "<none>");
      put(results, scenario, "message", "<none>");
    } catch (PackError e) {
      put(results, scenario, "code", e.code);
      put(results, scenario, "message", e.getMessage());
    }
  }

  static String str(Object value) {
    if (value == null) return "<null>";
    String s = String.valueOf(value);
    if (s.isEmpty()) return "<empty>";
    return s;
  }

  static String flt(float value) {
    return String.format(Locale.ROOT, "%.4f", value);
  }

  static void put(List<Object[]> results, String scenario, String key, String value) {
    results.add(new Object[] { scenario, key, value });
  }

  static String jsonEscape(String s) {
    StringBuilder sb = new StringBuilder();
    for (int i = 0; i < s.length(); i++) {
      char c = s.charAt(i);
      if (c == 34) sb.append("\\\"");
      else if (c == 92) sb.append("\\\\");
      else if (c == 10) sb.append("\\n");
      else if (c == 13) sb.append("\\r");
      else if (c == 9) sb.append("\\t");
      else if (c < 32) sb.append(String.format("\\u%04x", (int) c));
      else sb.append(c);
    }
    return sb.toString();
  }

  public static void main(String[] args) throws Exception {
    String fixtures = args[0];
    List<Object[]> results = new ArrayList<>();
    for (int i = 1; i + 1 < args.length; i += 2) {
      String scenario = args[i];
      String kind = args[i + 1];
      if (kind.startsWith("pack:")) {
        runPackScenario(results, scenario, kind.substring(5));
      } else if (kind.startsWith("archive:")) {
        runArchiveScenario(results, scenario, kind.substring(8));
      } else if (kind.startsWith("error:")) {
        runErrorScenario(results, scenario, kind.substring(6));
      } else {
        throw new IllegalArgumentException("unknown scenario kind: " + kind);
      }
    }
    // 排序场景顺序 = 出现顺序；组内保持插入顺序
    Map<String, List<Object[]>> byScenario = new LinkedHashMap<>();
    for (Object[] row : results) byScenario.computeIfAbsent((String) row[0], k -> new ArrayList<>()).add(row);
    StringBuilder out = new StringBuilder();
    out.append("[");
    boolean firstScenario = true;
    for (Map.Entry<String, List<Object[]>> en : byScenario.entrySet()) {
      if (!firstScenario) out.append(",");
      firstScenario = false;
      out.append("{\"scenario\":\"").append(jsonEscape(en.getKey())).append("\",\"results\":[");
      boolean first = true;
      for (Object[] row : en.getValue()) {
        if (!first) out.append(",");
        first = false;
        out.append("{\"case\":\"").append(jsonEscape((String) row[1])).append("\",\"value\":\"")
           .append(jsonEscape((String) row[2])).append("\"}");
      }
      out.append("]}");
    }
    out.append("]");
    System.out.print(out);
    System.err.println("scenarios=" + byScenario.size() + " results=" + results.size());
  }
}