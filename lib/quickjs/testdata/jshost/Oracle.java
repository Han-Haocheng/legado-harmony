import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.text.SimpleDateFormat;
import java.util.*;

/**
 * P 类纯计算的独立 oracle：用 JDK 里与上游同一套类算期望值，生成 golden.json
 * 给 host qjs 跑 prelude 对比。
 *  - md5/base64(基础编码)/hex/URLEncoder/SimpleDateFormat/UTF-8 都是 JDK 真实现
 *  - android.util.Base64 的 flag 语义按 Android 文档复刻
 *  - JsURL 字段口径逐行抄自 utils/JsURL.kt（含 origin 拼 url 的上游 bug）
 */
public class Oracle {
    static final List<Map<String, Object>> CASES = new ArrayList<>();

    static void add(String id, String fn, Object[] args, String expected) {
        Map<String, Object> c = new LinkedHashMap<>();
        c.put("id", id);
        c.put("fn", fn);
        c.put("args", Arrays.asList(args));
        c.put("expected", expected);
        CASES.add(c);
    }

    static void addNull(String id, String fn, Object[] args) {
        Map<String, Object> c = new LinkedHashMap<>();
        c.put("id", id);
        c.put("fn", fn);
        c.put("args", Arrays.asList(args));
        c.put("expectedNull", Boolean.TRUE);
        CASES.add(c);
    }

    static void addThrow(String id, String fn, Object[] args, String msgPart) {
        Map<String, Object> c = new LinkedHashMap<>();
        c.put("id", id);
        c.put("fn", fn);
        c.put("args", Arrays.asList(args));
        c.put("throwsPart", msgPart);
        CASES.add(c);
    }

    static void addInts(String id, String fn, List<Object> args, byte[] bytes) {
        Map<String, Object> c = new LinkedHashMap<>();
        c.put("id", id);
        c.put("fn", fn);
        c.put("args", args);
        c.put("expectedInts", signed(bytes));
        CASES.add(c);
    }

    static String md5(String s) throws Exception {
        byte[] d = MessageDigest.getInstance("MD5").digest(s.getBytes(StandardCharsets.UTF_8));
        StringBuilder sb = new StringBuilder();
        for (byte b : d) sb.append(String.format("%02x", b & 0xFF));
        return sb.toString();
    }

    static String androidBase64Encode(byte[] data, int flags) {
        boolean noPadding = (flags & 1) != 0;
        boolean noWrap = (flags & 2) != 0;
        boolean crlf = (flags & 4) != 0;
        boolean urlSafe = (flags & 8) != 0;
        Base64.Encoder enc = urlSafe ? Base64.getUrlEncoder() : Base64.getEncoder();
        if (noPadding) enc = enc.withoutPadding();
        String raw = enc.encodeToString(data);
        if (noWrap) return raw;
        String eol = crlf ? "\r\n" : "\n";
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < raw.length(); i += 76) {
            sb.append(raw, i, Math.min(raw.length(), i + 76)).append(eol);
        }
        return sb.toString();
    }

    static byte[] androidBase64Decode(String s) {
        String t = s.replaceAll("\\s", "").replace('-', '+').replace('_', '/');
        while (t.endsWith("=")) t = t.substring(0, t.length() - 1);
        int mod = t.length() % 4;
        if (mod == 2) t += "==";
        else if (mod == 3) t += "=";
        else if (mod == 1) t = t.substring(0, t.length() - 1);
        return Base64.getDecoder().decode(t);
    }

    static String timeFormat(long t) {
        SimpleDateFormat f = new SimpleDateFormat("yyyy/MM/dd HH:mm", Locale.getDefault());
        return f.format(new Date(t));
    }

    static String timeFormatUTC(long t, String fmt, int sh) {
        SimpleTimeZone tz = new SimpleTimeZone(sh, "UTC");
        SimpleDateFormat f = new SimpleDateFormat(fmt, Locale.getDefault());
        f.setTimeZone(tz);
        return f.format(new Date(t));
    }

    static Map<String, Object> jsUrl(String urlStr, String baseUrl) throws Exception {
        java.net.URL mUrl;
        if (baseUrl != null && !baseUrl.isEmpty()) {
            mUrl = new java.net.URL(new java.net.URL(baseUrl), urlStr);
        } else {
            mUrl = new java.net.URL(urlStr);
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("host", mUrl.getHost());
        String origin;
        if (mUrl.getPort() > 0) {
            origin = mUrl.getProtocol() + "://" + mUrl.getHost() + ":" + mUrl + ":" + mUrl.getPort();
        } else {
            origin = mUrl.getProtocol() + "://" + mUrl.getHost() + ":" + mUrl;
        }
        out.put("origin", origin);
        out.put("pathname", mUrl.getPath());
        String q = mUrl.getQuery();
        if (q == null) {
            out.put("searchParams", null);
        } else {
            Map<String, Object> map = new LinkedHashMap<>();
            for (String part : q.split("&")) {
                String[] x = part.split("=", 2);
                map.put(x[0], java.net.URLDecoder.decode(x[1], "utf-8"));
            }
            out.put("searchParams", map);
        }
        return out;
    }

    static List<Integer> signed(byte[] b) {
        List<Integer> out = new ArrayList<>();
        for (byte v : b) out.add((int) v);
        return out;
    }

    public static void main(String[] argv) throws Exception {
        String cn = "书名:第一章 测试";
        String longStr = String.join("", Collections.nCopies(40, "0123456789"));
        String[] md5Inputs = {"", "abc", cn, longStr};
        for (String s : md5Inputs) {
            String h = md5(s);
            String label = s.length() > 12 ? ("len" + s.length()) : s;
            add("md5Encode/" + label, "md5Encode", new Object[]{s}, h);
            add("md5Encode16/" + label, "md5Encode16", new Object[]{s}, h.substring(8, 24));
        }

        Object[][] b64Inputs = {
            {"empty", ""}, {"a", "a"}, {"ab", "ab"}, {"abc", "abc"},
            {"cjk", cn}, {"long", longStr}, {"binaryish", "\u0000\u0001\u00ff"}
        };
        for (Object[] pair : b64Inputs) {
            String label = (String) pair[0];
            String value = (String) pair[1];
            byte[] bytes = value.getBytes(StandardCharsets.UTF_8);
            add("base64Encode/" + label, "base64Encode", new Object[]{value},
                androidBase64Encode(bytes, 2));
            add("base64EncodeFlags0/" + label, "base64Encode", new Object[]{value, 0},
                androidBase64Encode(bytes, 0));
            add("base64EncodeFlags1/" + label, "base64Encode", new Object[]{value, 1},
                androidBase64Encode(bytes, 1));
            add("base64EncodeFlags10/" + label, "base64Encode", new Object[]{value, 10},
                androidBase64Encode(bytes, 10));
        }

        String[] decodeInputs = {
            "aGVsbG8=", "aGVsbG8", "5Lmm5ZCN5Zyw5Lu25ZCN",
            "aG Vs\r\nbG8=", "Pz8_Pz8-", "AAEC"
        };
        for (String s : decodeInputs) {
            add("base64Decode/" + s, "base64Decode", new Object[]{s},
                new String(androidBase64Decode(s), StandardCharsets.UTF_8));
        }
        add("base64Decode/null", "base64Decode", new Object[]{null}, "");
        addNull("base64DecodeToByteArray/null", "base64DecodeToByteArray", new Object[]{null});
        addNull("base64DecodeToByteArray/blank", "base64DecodeToByteArray", new Object[]{"  \n "});
        addInts("base64DecodeToByteArray/AAEC", "base64DecodeToByteArray",
            Arrays.asList((Object) "AAEC"), androidBase64Decode("AAEC"));

        add("hexEncodeToString/empty", "hexEncodeToString", new Object[]{""}, "");
        add("hexEncodeToString/cjk", "hexEncodeToString", new Object[]{cn},
            toHex(cn.getBytes(StandardCharsets.UTF_8)));
        add("hexDecodeToString/roundtrip", "hexDecodeToString",
            new Object[]{toHex(cn.getBytes(StandardCharsets.UTF_8))}, cn);
        addInts("hexDecodeToByteArray/ff00", "hexDecodeToByteArray",
            Arrays.asList((Object) "ff00"), new byte[]{(byte) 0xFF, 0});
        addThrow("hexDecodeToString/odd", "hexDecodeToString", new Object[]{"abc"},
            "Hex input must contain an even number of characters");

        String[] urlInputs = {"", "a b", "a+b/c?d=e&f", cn, "AZaz09.-*_~!()'", "100%"};
        for (String s : urlInputs) {
            add("encodeURI/" + s.length() + "/" + Integer.toHexString(s.hashCode()),
                "encodeURI", new Object[]{s}, java.net.URLEncoder.encode(s, "UTF-8"));
        }
        // 已知差异：GBK 等非 UTF-8 字符集没有实现，prelude 返回 ""（上游用 GBK 编码）
        Map<String, Object> gbkCase = new LinkedHashMap<>();
        gbkCase.put("id", "encodeURI/charset-gbk");
        gbkCase.put("fn", "encodeURI");
        gbkCase.put("args", List.of(cn, "GBK"));
        gbkCase.put("expected", java.net.URLEncoder.encode(cn, "GBK"));
        gbkCase.put("knownDivergence", "GBK/非 UTF-8 字符集未实现：上游按 GBK 百分号编码，本实现返回 \"\"");
        CASES.add(gbkCase);

        long[] times = {0L, 1750000000000L, 1763710000000L};
        for (long t : times) {
            add("timeFormat/" + t, "timeFormat", new Object[]{t}, timeFormat(t));
        }
        add("timeFormatUTC/0", "timeFormatUTC", new Object[]{0L, "yyyy-MM-dd HH:mm:ss", 0},
            timeFormatUTC(0L, "yyyy-MM-dd HH:mm:ss", 0));
        add("timeFormatUTC/+8", "timeFormatUTC",
            new Object[]{0L, "yyyy/MM/dd HH:mm", 8 * 3600 * 1000},
            timeFormatUTC(0L, "yyyy/MM/dd HH:mm", 8 * 3600 * 1000));
        add("timeFormatUTC/-5", "timeFormatUTC",
            new Object[]{1750000000000L, "HH:mm:ss", -5 * 3600 * 1000},
            timeFormatUTC(1750000000000L, "HH:mm:ss", -5 * 3600 * 1000));

        String urlPlain = "https://www.example.com/a/b?x=1&y=%E4%B8%AD";
        Map<String, Object> urlCase = new LinkedHashMap<>();
        urlCase.put("id", "toURL/plain");
        urlCase.put("fn", "toURL");
        urlCase.put("args", List.of(urlPlain));
        urlCase.put("expectedObject", jsUrl(urlPlain, null));
        CASES.add(urlCase);
        String urlPorts = "http://a.b:8080/p/q?k=v";
        Map<String, Object> urlPort = new LinkedHashMap<>();
        urlPort.put("id", "toURL/port");
        urlPort.put("fn", "toURL");
        urlPort.put("args", List.of(urlPorts));
        urlPort.put("expectedObject", jsUrl(urlPorts, null));
        CASES.add(urlPort);
        Map<String, Object> urlRel = new LinkedHashMap<>();
        urlRel.put("id", "toURL/relative");
        urlRel.put("fn", "toURL");
        urlRel.put("args", List.of("x/y.html", "https://host.com/dir/z.html"));
        urlRel.put("expectedObject", jsUrl("x/y.html", "https://host.com/dir/z.html"));
        CASES.add(urlRel);
        addThrow("toURL/noproto", "toURL", new Object[]{"not a url"}, "MalformedURLException");

        addInts("strToBytes/ints-cjk", "strToBytes", Arrays.asList((Object) cn),
            cn.getBytes(StandardCharsets.UTF_8));


        // ---- digest / HMAC（MessageDigest / Mac 的真实现）----
        String[] algos = {"MD5", "SHA-1", "SHA-256", "sha1", "sha-256"};
        String[] dInputs = {"", "abc", cn};
        for (String algo : algos) {
            for (String d : dInputs) {
                String label = algo + "/" + (d.length() > 8 ? "cjk" : d);
                byte[] dig = MessageDigest.getInstance(algo)
                        .digest(d.getBytes(StandardCharsets.UTF_8));
                add("digestHex/" + label, "digestHex", new Object[]{d, algo}, toHex(dig));
                add("digestBase64Str/" + label, "digestBase64Str", new Object[]{d, algo},
                        androidBase64Encode(dig, 2));
            }
        }
        String[] macAlgos = {"HmacMD5", "HmacSHA1", "HmacSHA256"};
        String[] keys = {"", "k1", cn};
        for (String algo : macAlgos) {
            for (String key : keys) {
                String data = "payload-" + key.length();
                String label = algo + "/" + key.length();
                if (key.isEmpty()) {
                    // SecretKeySpec 对空 key 抛 IllegalArgumentException("Empty key")，上游同样会抛
                    addThrow("HMacHex/" + label, "HMacHex", new Object[]{data, algo, key}, "Empty key");
                    continue;
                }
                javax.crypto.Mac mac = javax.crypto.Mac.getInstance(algo);
                mac.init(new javax.crypto.spec.SecretKeySpec(
                        key.getBytes(StandardCharsets.UTF_8), algo));
                byte[] out = mac.doFinal(data.getBytes(StandardCharsets.UTF_8));
                add("HMacHex/" + label, "HMacHex", new Object[]{data, algo, key}, toHex(out));
                add("HMacBase64/" + label, "HMacBase64", new Object[]{data, algo, key},
                        androidBase64Encode(out, 2));
            }
        }

        Map<String, Object> badUtf8 = new LinkedHashMap<>();
        badUtf8.put("id", "bytesToStr/badutf8");
        badUtf8.put("fn", "bytesToStr");
        List<Integer> bad = List.of(-1, -2, 65, -128, 66);
        badUtf8.put("args", List.of(bad));
        badUtf8.put("expected", new String(new byte[]{(byte) 0xFF, (byte) 0xFE, 65,
            (byte) 0x80, 66}, StandardCharsets.UTF_8));
        CASES.add(badUtf8);

        StringBuilder sb = new StringBuilder("[");
        for (int i = 0; i < CASES.size(); i++) {
            if (i > 0) sb.append(",");
            sb.append(toJson(CASES.get(i)));
        }
        sb.append("]");
        System.out.println(sb.toString());
    }

    static String toHex(byte[] b) {
        StringBuilder sb = new StringBuilder();
        for (byte v : b) sb.append(String.format("%02x", v & 0xFF));
        return sb.toString();
    }

    static String toJson(Object o) {
        if (o == null) return "null";
        if (o instanceof Boolean) return ((Boolean) o) ? "true" : "false";
        if (o instanceof Number) return o.toString();
        if (o instanceof Map) {
            StringBuilder sb = new StringBuilder("{");
            boolean first = true;
            for (Map.Entry<?, ?> e : ((Map<?, ?>) o).entrySet()) {
                if (!first) sb.append(",");
                first = false;
                sb.append(quote(String.valueOf(e.getKey()))).append(":").append(toJson(e.getValue()));
            }
            return sb.append("}").toString();
        }
        if (o instanceof List) {
            StringBuilder sb = new StringBuilder("[");
            boolean first = true;
            for (Object v : (List<?>) o) {
                if (!first) sb.append(",");
                first = false;
                sb.append(toJson(v));
            }
            return sb.append("]").toString();
        }
        return quote(String.valueOf(o));
    }

    static String quote(String s) {
        StringBuilder sb = new StringBuilder("\"");
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"': sb.append("\\\""); break;
                case '\\': sb.append("\\\\"); break;
                case '\n': sb.append("\\n"); break;
                case '\r': sb.append("\\r"); break;
                case '\t': sb.append("\\t"); break;
                default:
                    if (c < 0x20) sb.append(String.format("\\u%04x", (int) c));
                    else sb.append(c);
            }
        }
        return sb.append("\"").toString();
    }
}
