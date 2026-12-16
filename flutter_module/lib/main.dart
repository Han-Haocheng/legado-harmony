// flutter_module/lib/main.dart —— Flutter 前端入口（issue #511 B0）。
//
// boot 门：先 app.bootstrap.status，ready 之前不调任何其它能力；ready 后调 shelf.listBooks
// 书架页并渲染 M3 列表。桥接调用全部经 bus/ 的 typed client（生成自 ArkTS 注册表）。
import 'dart:async';

import 'package:flutter/material.dart';

import 'bus/bus_client.dart';
import 'bus/bus_exception.dart';
import 'bus/bus_typed.g.dart';

void main() {
  runApp(const LegadoFlutterApp());
}

class LegadoFlutterApp extends StatelessWidget {
  const LegadoFlutterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'legado',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF4D6BFE)),
      home: const ShelfPage(),
    );
  }
}

class ShelfPage extends StatefulWidget {
  const ShelfPage({super.key});

  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  final BusClient _bus = BusClient();
  String _phase = 'booting';
  String _detail = '';
  List<Map<String, Object?>> _books = const <Map<String, Object?>>[];
  int _capabilities = -1;

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  Future<void> _boot() async {
    for (int attempt = 0; attempt < 120; attempt++) {
      try {
        final Map<String, Object?> status = await _bus.appBootstrapStatus();
        final bool ready = (status['ready'] as bool?) ?? false;
        if (ready) {
          await _afterReady();
          return;
        }
        if (attempt == 0 || attempt % 20 == 0) {
          setState(() {
            _phase = (status['phase'] as String?) ?? 'booting';
            _detail = (status['detail'] as String?) ?? '';
          });
        }
      } on BusException catch (error) {
        if (attempt == 0) {
          setState(() {
            _phase = 'bus-error';
            _detail = error.toString();
          });
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    setState(() {
      _phase = 'boot-timeout';
      _detail = 'waiting for app.bootstrap.status ready';
    });
  }

  Future<void> _afterReady() async {
    final List<Map<String, Object?>> caps = await _bus.capabilities();
    final List<Map<String, Object?>> books = await _bus.shelfListBooks();
    final List<String> drift = await _bus.registryDrift();
    setState(() {
      _phase = 'ready';
      _detail = drift.isEmpty ? 'registry ok' : ('registry drift: ' + drift.join(', '));
      _capabilities = caps.length;
      _books = books;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('书架 · Flutter bus B0'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 4),
              child: Text(
                'phase=' + _phase + ' caps=' + _capabilities.toString() + ' ' + _detail,
                key: const Key('busReadout'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
      ),
      body: _books.isEmpty
          ? Center(
              child: Text(_phase == 'ready' ? '书架为空（bus 已通）' : 'boot gate: ' + _phase),
            )
          : ListView.builder(
              itemCount: _books.length,
              itemBuilder: (BuildContext context, int index) {
                final Map<String, Object?> book = _books[index];
                final String name = (book['name'] as String?) ?? '';
                final String author = (book['author'] as String?) ?? '';
                final String latest = (book['latestChapterTitle'] as String?) ?? '';
                return ListTile(
                  title: Text(name),
                  subtitle: Text(author + (latest.isEmpty ? '' : ' · ' + latest)),
                  leading: const Icon(Icons.book_outlined),
                );
              },
            ),
    );
  }
}
