package kspprobe

import androidx.room3.ColumnInfo
import androidx.room3.ConstructedBy
import androidx.room3.Dao
import androidx.room3.Database
import androidx.room3.Entity
import androidx.room3.Insert
import androidx.room3.PrimaryKey
import androidx.room3.Query
import androidx.room3.RoomDatabase
import androidx.room3.RoomDatabaseConstructor

@Entity(tableName = "probe_item")
data class ProbeItem(
    @PrimaryKey val id: Long,
    @ColumnInfo(name = "label") val label: String,
)

@Dao
interface ProbeDao {
    @Query("SELECT * FROM probe_item")
    suspend fun all(): List<ProbeItem>

    @Insert
    suspend fun insert(item: ProbeItem)
}

@Database(entities = [ProbeItem::class], version = 1, exportSchema = false)
@ConstructedBy(ProbeDbConstructor::class)
abstract class ProbeDb : RoomDatabase() {
    abstract fun probeDao(): ProbeDao
}

// KMP Room：commonMain 里只能是 expect，actual 由各平台给（ohos 实现见 ohosMain）
expect object ProbeDbConstructor : RoomDatabaseConstructor<ProbeDb> {
    override fun initialize(): ProbeDb
}
