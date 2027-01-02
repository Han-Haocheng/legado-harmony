// pending_page.dart —— 迁移中功能清单页（#527 批⑤ P5，命名路由 /pending）。
//
// 静态清单：对照 entry/src/main/ets/ui/main/MainNavKey.ets（79 条路由）挑用户可感知项，
// 按上游功能名书写；每项 EmptyState 风格「迁移中」+ 进度提示（ArkTS 侧已就绪，Flutter 接入另批）。
// 书架页暂不放入口（等 P6/P5 裁决后另批接入）；本页经命名路由 /pending 直接可达。

import 'package:flutter/material.dart';

import '../widgets/empty_state.dart';

class _PendingItem {
  const _PendingItem(this.title, this.routes, this.hint);

  final String title;

  /// 上游 MainNavKey.ets 路由值（只引实测存在的常量，不发明）。
  final String routes;
  final String hint;
}

const List<_PendingItem> _kPendingItems = <_PendingItem>[
  _PendingItem('书源管理与编辑', 'source/book/edit',
      '编辑页已迁 Flutter /source/book/edit（source.get/save + source.delete/source.import，仅契约投影字段）；'
      '规则字段 66 项 + 3 开关与发现页书源管理（列表/分组/批量）仍走 ArkTS 侧；调试已迁 Flutter /source/book/debug；'
      '自动补全/复制书源/粘贴书源 3 项禁用（ArkTS 已实现；Flutter 因仅 7 字段投影 / 整源 JSON 无契约无法接）'),
  _PendingItem('RSS 订阅源管理', 'source/rss/manage · source/rss/edit',
      '订阅源增删改仍走 ArkTS 侧'),
  _PendingItem('RSS 源调试', 'rss/source/debug', '源规则调试仍走 ArkTS 侧'),
  _PendingItem('漫画阅读器', 'book/read/manga', '漫画翻页/滚动仍走 ArkTS 侧'),
  _PendingItem('视频阅读器', 'book/read/video', '视频播放仍走 ArkTS 侧'),
  _PendingItem('内置浏览器', 'web/view', '网页查看仍走 ArkTS 侧'),
];

class PendingPage extends StatelessWidget {
  const PendingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('迁移中功能')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          // P5→P6 替换批：占位语义顺带换用 P6 EmptyState（句柄 keyEmptyState）。
          const EmptyState(
            icon: Icons.construction,
            message: '以下功能仍由 ArkTS 侧承载，Flutter 接入排期中；接入顺序等 P6/P5 裁决后另批。'
                '文本阅读器已迁 Flutter /reader（issue #540 B2 批一），故本清单无 book/read 文本条目。',
          ),
          const SizedBox(height: 8),
          for (final _PendingItem item in _kPendingItems)
            Card(
              child: ListTile(
                leading: Icon(Icons.hourglass_empty,
                    color: Theme.of(context).colorScheme.outline),
                title: Text(item.title),
                subtitle: Text('上游路由：${item.routes}\n${item.hint}',
                    style: Theme.of(context).textTheme.bodySmall),
                isThreeLine: true,
                trailing: Chip(
                  label: const Text('迁移中'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text('本页为 P5 迁移中占位：书架页暂不放入口，页面经命名路由 /pending 直接可达；'
              '接入顺序等 P6/P5 裁决后另批。',
              key: const Key('pendingReadout'),
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
