package androidx.annotation

// 边界替身：@Keep 注解只让上游 help/crypto 文件可编译，不参与行为。
@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.CLASS, AnnotationTarget.FUNCTION, AnnotationTarget.FIELD, AnnotationTarget.PROPERTY, AnnotationTarget.VALUE_PARAMETER)
annotation class Keep
