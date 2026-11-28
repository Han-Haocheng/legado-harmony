package androidx.room

// 本 case 自带的 androidx.room 注解桩（仅编译期）。
// 为什么不复用 _shared-stubs/room/Annotations.kt：它缺 @Entity(primaryKeys=...) 参数，
// 而 ReadRecord / ReadRecordDetail 的上游注解用到它；按写域约束不改别人的文件，
// 因此本 case 用 manual-extractions 提供同包注解（见 README「桩边界」）。

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.CLASS)
annotation class RoomDatabase

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.CLASS)
annotation class Dao

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.CLASS)
annotation class Entity(
    val tableName: String = "",
    val primaryKeys: Array<String> = [],
    val indices: Array<Index> = [],
)

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.CLASS)
annotation class Index(val value: Array<String> = [], val unique: Boolean = false)

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.PROPERTY, AnnotationTarget.FIELD, AnnotationTarget.VALUE_PARAMETER)
annotation class PrimaryKey(val autoGenerate: Boolean = false)

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.PROPERTY, AnnotationTarget.FIELD, AnnotationTarget.VALUE_PARAMETER)
annotation class ColumnInfo(val defaultValue: String = "")

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION, AnnotationTarget.PROPERTY_GETTER)
annotation class Query(val value: String)

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION)
annotation class Insert(val onConflict: Int = OnConflictStrategy.ABORT)

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION)
annotation class Update

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION)
annotation class Upsert

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION)
annotation class Delete

@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION)
annotation class Transaction

object OnConflictStrategy {
    const val ABORT: Int = 0
    const val REPLACE: Int = 1
    const val IGNORE: Int = 4
}
