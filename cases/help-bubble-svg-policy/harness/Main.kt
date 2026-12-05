import io.legado.app.help.config.BubbleSvgPolicy

/**
 * 上游 help/config/BubbleSvgPolicy.kt 的行为 harness。
 * 输入是 SVG 文本片段，输出 "name=OK:..." 或 "name=ERR:消息"；期望值不在这里。
 */
private fun run(name: String, body: () -> String): String {
    return try {
        name + "=" + body()
    } catch (error: Exception) {
        name + "=ERR:" + (error.message ?: "no-message")
    }
}

private fun validate(name: String, svg: String): String = run(name) {
    BubbleSvgPolicy.validate(svg)
    "ok"
}

fun main() {
    val rows = mutableListOf<String>()

    rows.add(run("e1-escape") { BubbleSvgPolicy.escapeText("<a href=\"x\">&'</a>") })
    rows.add(validate("v1-ok", "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect/></svg>"))
    rows.add(validate("v2-not-svg", "<html></html>"))
    rows.add(validate("v3-doctype", "<!DOCTYPE svg><svg></svg>"))
    rows.add(validate("v4-entity", "<svg><!ENTITY x \"y\"></svg>"))
    rows.add(validate("v5-stylesheet", "<?xml-stylesheet href=\"a\"?><svg></svg>"))
    rows.add(validate("v6-script", "<svg><script>alert(1)</script></svg>"))
    rows.add(validate("v7-foreign", "<svg><foreignObject></foreignObject></svg>"))
    rows.add(validate("v8-event", "<svg onload=\"x()\"></svg>"))
    rows.add(validate("v9-href-external", "<svg><image href=\"https://e.com/a.png\"/></svg>"))
    rows.add(validate("v10-href-anchor", "<svg><use href=\"#a\"/></svg>"))
    rows.add(validate("v11-href-data", "<svg><image href=\"data:image/png;base64,AA\"/></svg>"))
    rows.add(validate("v12-href-package", "<svg><image href=\"assets/a.png\"/></svg>"))
    rows.add(validate("v13-url-external", "<svg><style>.a{fill:url(https://e.com/x)}</style></svg>"))
    rows.add(validate("v14-url-package", "<svg><style>.a{fill:url(assets/x.png)}</style></svg>"))
    rows.add(validate("v15-url-quoted", "<svg><style>.a{fill:url('assets/y.png')}</style></svg>"))
    rows.add(run("p1-package-refs") {
        BubbleSvgPolicy.packageReferences(
            "<svg><image href=\"assets/a.png\"/><image xlink:href='images/b.png'/>" +
                "<style>.c{fill:url(assets/c.png)}</style><image href=\"#x\"/><image href=\"data:image/png;base64,AA\"/></svg>"
        ).sorted().joinToString(",")
    })
    rows.add(run("p2-package-refs-empty") { BubbleSvgPolicy.packageReferences("<svg></svg>").size.toString() })

    val out = StringBuilder("[{\"scenario\":\"bubbleSvgPolicy\",\"pages\":[")
    for ((index, text) in rows.withIndex()) {
        if (index > 0) out.append(",")
        out.append("{\"text\":\"").append(text.replace("\\", "\\\\").replace("\"", "\\\"")).append("\"}")
    }
    out.append("]}]")
    println(out.toString())
}
