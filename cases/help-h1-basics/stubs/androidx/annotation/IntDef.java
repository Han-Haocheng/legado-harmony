package androidx.annotation;

/** 边界替身：androidx.annotation.IntDef（SourceType.kt 只用于 @IntDef 注解声明，无运行语义）。 */
public @interface IntDef {
    int[] value() default {};
    boolean flag() default false;
}
