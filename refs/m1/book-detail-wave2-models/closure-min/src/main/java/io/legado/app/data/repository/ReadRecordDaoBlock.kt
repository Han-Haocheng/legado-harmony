package io.legado.app.data.repository

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector

// 边界桩：getBookCopySessions 的 Flow 宿主（块内只引用方法名；求和逻辑在宿主类 sumFlow 断言）
class ReadRecordDaoBlock {
    fun getBookCopySessions(): Flow<List<ReadRecordSessionBlock>> = object : Flow<List<ReadRecordSessionBlock>> {
        override suspend fun collect(collector: FlowCollector<in List<ReadRecordSessionBlock>>) {
        }
    }
}
