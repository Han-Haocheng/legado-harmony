fun show(label: String, value: Any?) {
    println(label + " => " + value)
}

fun main() {
    show("A", "a\n\n".split("\n\n"))
    show("B", "a\n\nb\n\n".split("\n\n"))
    show("C", "".split("\n\n"))
    show("D", "\n\n\n".split("\n\n"))
    show("E", "\n\n\n".split("\n\n").filter { it.isNotBlank() })
    show("F", "\n\n\n".isBlank())
    show("G", "\u00A0".isBlank())
    show("H", "\uFEFF".isBlank())
    show("I", "\u001C".isBlank())
    show("J", "\u2007".isBlank())
    show("K", "\u3000".isBlank())
    show("L", "\u200B".isBlank())
    show("M", "a\n\n\n\nb".split("\n\n"))
    show("N", "x\r\n\r\ny".replace("\r\n", "\n"))
    show("O", "\u0085".isBlank())
    show("P", "\u000B".isBlank())
    show("Q", "abc".split("\n\n"))
}
