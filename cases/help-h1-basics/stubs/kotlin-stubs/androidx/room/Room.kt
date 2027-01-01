package androidx.room

/** 边界替身：Room 注解（ReplaceRule 只做注解声明，落库/建表由本仓 data 层另行承载）。 */
annotation class Entity(val tableName: String = "", val indices: Array<Index> = [])
annotation class PrimaryKey(val autoGenerate: Boolean = false)
annotation class ColumnInfo(val name: String = "", val defaultValue: String = "")
annotation class Ignore
annotation class Index(val value: Array<String> = [])
