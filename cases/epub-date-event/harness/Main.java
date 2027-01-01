import java.util.ArrayList;
import java.util.Calendar;
import java.util.GregorianCalendar;
import java.util.TimeZone;

import me.ag2s.epublib.domain.Date;
import me.ag2s.epublib.domain.Date.Event;

/**
 * epub-date-event 的 JVM harness：Date 全公开面（Event 枚举 + fromValue +
 * 5 构造器 + getValue/getEvent/setEvent/toString + checkDate 校验）。
 * java.util.Date 输入用本机时区构造的确定性日历日期（2020-03-05 00:00 本地），
 * 格式化走 PackageDocumentBase.dateFormat（yyyy-MM-dd，Locale.US）。
 * 无随机；输出 [{scenario, pages:[{text}]}] JSON。
 */
public class Main {

    private static final StringBuilder OUT = new StringBuilder();
    private static final java.util.List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static void page(String label, String value) {
        ROWS.add(label + "=" + value);
    }

    private static void flush() {
        if (current == null) {
            return;
        }
        if (OUT.length() > 0) {
            OUT.append(',');
        }
        OUT.append("{\"scenario\":\"").append(esc(current)).append("\",\"pages\":[");
        for (int i = 0; i < ROWS.size(); i++) {
            if (i > 0) {
                OUT.append(',');
            }
            OUT.append("{\"text\":\"").append(esc(ROWS.get(i))).append("\"}");
        }
        OUT.append("]}");
        ROWS.clear();
    }

    private static void scenario(String name) {
        flush();
        current = name;
    }

    private static String esc(String s) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"':
                    b.append("\\\"");
                    break;
                case '\\':
                    b.append("\\\\");
                    break;
                case '\n':
                    b.append("\\n");
                    break;
                case '\r':
                    b.append("\\r");
                    break;
                case '\t':
                    b.append("\\t");
                    break;
                default:
                    if (c < 0x20) {
                        b.append(String.format("\\u%04x", (int) c));
                    } else {
                        b.append(c);
                    }
            }
        }
        return b.toString();
    }

    private static String str(Object o) {
        return o == null ? "<null>" : o.toString();
    }

    /** 本地时区 2020-03-05 00:00:00（确定性，无时钟读取）。 */
    private static java.util.Date fixedLocalDate() {
        Calendar c = new GregorianCalendar(2020, Calendar.MARCH, 5, 0, 0, 0);
        c.setTimeZone(TimeZone.getDefault());
        return c.getTime();
    }

    public static void main(String[] args) {
        // s1: Event 枚举常量表 + fromValue
        scenario("s1_event_enum");
        for (Event e : Event.values()) {
            page("event." + e.name(), e.toString());
        }
        page("fromValue.publication", str(Event.fromValue("publication")));
        page("fromValue.modification", str(Event.fromValue("modification")));
        page("fromValue.creation", str(Event.fromValue("creation")));
        page("fromValue.other", str(Event.fromValue("other")));
        page("fromValue.null", str(Event.fromValue(null)));

        // s2: 字符串构造器族（含 String event → fromValue 路径）
        scenario("s2_string_ctors");
        Date d1 = new Date("2021-07-01");
        page("d1.value", str(d1.getValue()));
        page("d1.event", str(d1.getEvent()));
        page("d1.toString", str(d1.toString()));
        Date d2 = new Date("2021-07-02", Event.MODIFICATION);
        page("d2.value", str(d2.getValue()));
        page("d2.event", str(d2.getEvent()));
        page("d2.toString", str(d2.toString()));
        Date d3 = new Date("2021-07-03", "creation");
        page("d3.value", str(d3.getValue()));
        page("d3.event", str(d3.getEvent()));
        page("d3.toString", str(d3.toString()));
        Date d4 = new Date("2021-07-04", "unknown-event");
        page("d4.value", str(d4.getValue()));
        page("d4.event", str(d4.getEvent()));
        page("d4.toString", str(d4.toString()));

        // s3: java.util.Date 构造器（yyyy-MM-dd 格式化面）
        scenario("s3_date_ctors");
        java.util.Date fixed = fixedLocalDate();
        Date d5 = new Date(fixed);
        page("d5.value", str(d5.getValue()));
        page("d5.event", str(d5.getEvent()));
        page("d5.toString", str(d5.toString()));
        Date d6 = new Date(fixed, Event.PUBLICATION);
        page("d6.value", str(d6.getValue()));
        page("d6.event", str(d6.getEvent()));
        page("d6.toString", str(d6.toString()));
        Date d7 = new Date(fixed, "modification");
        page("d7.value", str(d7.getValue()));
        page("d7.event", str(d7.getEvent()));
        page("d7.toString", str(d7.toString()));

        // s4: setEvent + null 事件 toString + checkDate 抛错
        scenario("s4_mutation_and_check");
        Date d8 = new Date("2022-01-01");
        page("d8.event.before", str(d8.getEvent()));
        d8.setEvent(Event.CREATION);
        page("d8.event.after", str(d8.getEvent()));
        page("d8.toString.after", str(d8.toString()));
        try {
            new Date((String) null);
            page("d8.nullString", "no-exception");
        } catch (RuntimeException e) {
            page("d8.nullString", e.getClass().getSimpleName());
        }

        flush();
        System.out.println("[" + OUT + "]");
    }
}
