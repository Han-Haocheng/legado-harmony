// book_info_edit_page.dart —— 书籍信息编辑屏（#527 迁移批；消费 shelf.getBook / shelf.updateBook，registry 139）。
//
// 真源（只读）：entry/src/main/ets/ui/book/info/edit/BookInfoEditScreen.ets（484 行）
// 契约：entry/src/main/ets/bridge/methods/ShelfMethods.ets
//   shelf.getBook(bookUrl) → bookRow 9 字段投影（bookUrl,name,author,coverUrl,latestChapterTitle,
//     durChapterIndex,durChapterPos,group,type；ShelfMethods.ets#bookRow）
//   shelf.updateBook(patch，含 bookUrl) → bookRow（同 9 字段投影）。applyBookPatch 支持 name/author/
//     coverUrl/latestChapterTitle/durChapterIndex/durChapterPos/durChapterTitle/group/type/order/origin/
//     originName/tocUrl/customTag/kind/customIntro/remark/charset/isPrivate（ShelfMethods.ets#applyBookPatch）
//   Dart typed client 见 bus_typed.g.dart 的 shelfGetBook / shelfUpdateBook（生成物只读，禁手改）。
// 路由：MainNavKey.ets:100 ROUTE_BOOK_INFO_EDIT='book/info/edit'；MainNavKey.ets:251-253
//   BookInfoEditParam{bookUrl}；MainNavGraph.ets:571-586 BookInfoEditScreen({bookUrl,onBack,onSaved,
//   onOpenKnowledge}) → main.dart 命名路由 /book/info/edit，arguments=bookUrl（String；兼容
//   Map{bookUrl}）。
//
// 功能点映射（ArkTS 真源 → Flutter）：
//   1. 读取并回显：shelf.getBook(bookUrl) → 书名/作者/封面地址/书籍类型；加载中 LoadingView；
//      失败（含 BUS_BOOK_NOT_FOUND）ErrorView（arktsCode 透传 + retry 重拉）。
//   2. 可编辑字段（getBook 投影与 updateBook patch 双向支持）：
//      - 书名 name（trim 非空校验：空 → SnackBar「书名不能为空」）
//      - 作者 author（trim）
//      - 封面地址 coverUrl（可填网络地址；语义差见取舍）
//      - 书籍类型 type：文本/音频/视频/图片（下拉值 0/1/2/3 ↔ 位标记 text=8/audio=32/video=4/
//        image=64；保存按 BookInfoEditScreen.save:225-236 做 cleared|next|local，保留 local 位与其它位）
//   3. 保存：shelf.updateBook(patch{bookUrl,name,author,coverUrl,type}) → 用回包 + 写后 shelf.getBook
//      回读对账（bookUrl/name/author/coverUrl/type 逐项一致才算成功）→ SnackBar「已保存」→ pop(true)
//      （对应真源 onSaved → 宿主返回）；不一致/失败留在本页并提示（BusException 带 arktsCode）。
//   4. 取消/返回：AppBar 返回与「取消」按钮均直接 pop（对应 onBack；不写库）。
//   5. 书籍知识入口（真源功能点 12）：按钮 → 命名路由 /book/knowledge，arguments=bookUrl。
//   6. 读数行 bookInfoEditReadout：phase / bookUrl / loaded / type / changed / saving / last。
//
// 未迁字段/能力（getBook 投影或 updateBook patch 未覆盖；不发明字段、不造控件）：
//   - 自定义分类 customTag、自定义简介 customIntro、简介 intro、备注 remark：updateBook patch
//     可写，但 shelf.getBook 9 字段投影不含 → 无法回显、也无法写后回读 → 不迁（页内说明列出）；
//   - 源分类 kind（真源只读展示）：getBook 投影不含 kind → 不迁；
//   - 固定类型 readConfig.fixedType：投影不含 readConfig、patch 无 readConfig 字段 → 不迁；
//   - 封面本地选图（DocumentViewPicker → filesDir/covers）、「恢复书源封面」（customCoverUrl 写路径）、
//     「重新获取封面」（封面搜索服务）：契约无 customCoverUrl 读写与文件选择 → 不迁；
//     本页「封面地址」走契约唯一可达的 coverUrl 读写（真源该输入保存写 customCoverUrl，语义差见下）；
//   - 改名后缓存目录迁移（BookHelp.updateCacheFolder）：bridge updateBook 不做、无契约 → 不迁；
//   - 保存失败逐条 toast（同名书唯一约束等）：桥侧无该约束/批量错误结构 → 单条 BusException 呈现。
//
// 取舍（如实标注）：
//   - 封面语义差：真源回显 customCoverUrl 优先、保存写 customCoverUrl（不动 coverUrl）；契约 getBook/
//     updateBook 只投影与支持 coverUrl → 本页编辑 book.coverUrl 本身。要「改自定义封面不动书源封面」
//     需契约扩展，本页不伪造；
//   - 真源「保存后回调」是 onSaved → 宿主 back；Flutter 用 pop(true) 表达同一返回，取消 pop(false)；
//   - 写后回读以投影字段为准：customTag/customIntro/remark/kind 即使写进 patch 也不在回包中，
//     故不提供这些输入框，避免「写了看不到」的假回显。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// BookType 位标记（entry/src/main/ets/constant/BookType.ets 逐字对齐）。
const int _kTypeVideo = 4;
const int _kTypeText = 8;
const int _kTypeAudio = 32;
const int _kTypeImage = 64;
const int _kTypeLocal = 256;

/// 真源书籍类型下拉的展示项与取值（BookInfoEditScreen.ets displayEntries/entryValues）。
const List<String> _kTypeLabels = <String>['文本', '音频', '视频', '图片'];
const List<int> _kTypeValues = <int>[0, 1, 2, 3];

/// 未迁移字段/能力（页内说明；不造控件）。
const List<String> _kUnmigratedItems = <String>[
  '源分类（kind，真源只读展示）：shelf.getBook 投影不含 kind → 不回显。',
  '自定义分类 customTag、简介/自定义简介（intro/customIntro）、备注 remark：shelf.updateBook 可写，但 getBook 投影不回读 → 不迁，避免假回显。',
  '固定类型（readConfig.fixedType）：投影不含 readConfig、updateBook patch 无 readConfig 字段 → 不迁。',
  '封面本地选图、恢复书源封面（customCoverUrl）、重新获取封面：无文件选择/customCoverUrl 契约与封面搜索服务 → 不迁；本页封面地址只改 coverUrl 字段。',
  '改名后缓存目录迁移（BookHelp.updateCacheFolder）：bridge updateBook 不执行 → 不迁。',
  '保存失败逐条 toast（同名书唯一约束等）：桥侧无该约束与批量错误结构 → 以单条 BusException 呈现。',
];

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  if (value == null) {
    return '';
  }
  return value.toString();
}

/// type 位标记 → 下拉值（BookInfoEditScreen.typeOf）。
int _typeOf(int type) {
  if ((type & _kTypeImage) != 0) {
    return 3;
  }
  if ((type & _kTypeAudio) != 0) {
    return 1;
  }
  if ((type & _kTypeVideo) != 0) {
    return 2;
  }
  return 0;
}

/// 下拉值 → type 位标记（BookInfoEditScreen.save 的 nextType 分支）。
int _bitsOfType(int selected) {
  if (selected == 3) {
    return _kTypeImage;
  }
  if (selected == 1) {
    return _kTypeAudio;
  }
  if (selected == 2) {
    return _kTypeVideo;
  }
  return _kTypeText;
}

/// Book.removeType/addType 的等价清除 + 置位（保留 local 位与其它位）。
int _nextBookType(int current, int selected) {
  final int local = (current & _kTypeLocal) != 0 ? _kTypeLocal : 0;
  final int cleared =
      current &
      ~(_kTypeLocal | _kTypeImage | _kTypeAudio | _kTypeVideo | _kTypeText);
  return cleared | _bitsOfType(selected) | local;
}

class BookInfoEditPage extends StatefulWidget {
  const BookInfoEditPage({super.key});

  @override
  State<BookInfoEditPage> createState() => _BookInfoEditPageState();
}

class _BookInfoEditPageState extends State<BookInfoEditPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _authorController = TextEditingController();
  final TextEditingController _coverController = TextEditingController();

  String _phase = 'booting';
  String _detail = '';
  BusException? _error;
  String _errorText = '';
  String _bookUrl = '';
  bool _booted = false;
  bool _loading = true;
  bool _loaded = false;
  bool _saving = false;
  Map<String, Object?>? _book;
  int _selectedType = 0;
  String _lastAction = 'init';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _bookUrl = args;
    } else if (args is Map) {
      _bookUrl = _asString(args['bookUrl']);
    }
    _booted = true;
    unawaited(_boot());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _authorController.dispose();
    _coverController.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    await hub.ensureConnected(
      onPhase: (String phase, String detail) {
        if (mounted) {
          setState(() {
            _phase = phase;
            _detail = detail;
          });
        }
      },
    );
    if (hub.phase != 'ready') {
      if (mounted) {
        setState(() {
          _phase = hub.phase;
          _detail = hub.detail;
        });
      }
      return;
    }
    try {
      await hub.ensureSubscribed();
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _detail = 'subscribe failed: $error';
        });
      }
    }
    await _load();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _error = null;
      _errorText = '';
      _loading = true;
    });
    await _boot();
  }

  Future<void> _load() async {
    if (!mounted) {
      return;
    }
    final BusHub hub = BusHub.instance;
    setState(() {
      _loading = true;
      _error = null;
      _errorText = '';
    });
    if (_bookUrl.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loaded = false;
        _errorText = '缺少路由参数 bookUrl（MainNavKey.ets:100 BookInfoEditParam）';
        _lastAction = 'load-failed';
      });
      return;
    }
    try {
      final Map<String, Object?> row = await hub.client.shelfGetBook(
        bookUrl: _bookUrl,
      );
      if (!mounted) {
        return;
      }
      final String name = _asString(row['name']);
      final String author = _asString(row['author']);
      final String cover = _asString(row['coverUrl']);
      final int type = _asInt(row['type']);
      _nameController.text = name;
      _authorController.text = author;
      _coverController.text = cover;
      setState(() {
        _book = row;
        _selectedType = _typeOf(type);
        _loading = false;
        _loaded = true;
        _error = null;
        _errorText = '';
        _phase = hub.phase;
        _detail = hub.drift.isEmpty ? 'registry ok' : hub.detail;
        _lastAction = 'loaded';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _book = null;
        _loading = false;
        _loaded = false;
        _error = error;
        _errorText = '读取书籍失败：${error.message}';
        _phase = hub.phase;
        _detail = 'shelf.getBook failed: $error';
        _lastAction = 'load-failed';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _book = null;
        _loading = false;
        _loaded = false;
        _error = null;
        _errorText = '读取书籍失败：$error';
        _lastAction = 'load-failed';
      });
    }
  }

  /// 相对已载入书籍的改动字段（读数行用；保存发全量 patch，同真源整本写语义）。
  List<String> _changedFields() {
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final List<String> out = <String>[];
    if (_nameController.text.trim() != _asString(book['name'])) {
      out.add('name');
    }
    if (_authorController.text.trim() != _asString(book['author'])) {
      out.add('author');
    }
    if (_coverController.text.trim() != _asString(book['coverUrl'])) {
      out.add('coverUrl');
    }
    if (_selectedType != _typeOf(_asInt(book['type']))) {
      out.add('type');
    }
    return out;
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _cancel() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(false);
    }
  }

  void _openKnowledge() {
    if (_bookUrl.isEmpty) {
      return;
    }
    unawaited(
      Navigator.of(context).pushNamed('/book/knowledge', arguments: _bookUrl),
    );
  }

  Future<void> _save() async {
    if (_saving || _loading || !_loaded) {
      return;
    }
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      _showMessage('书名不能为空');
      return;
    }
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final String author = _authorController.text.trim();
    final String cover = _coverController.text.trim();
    final int currentType = _asInt(book['type']);
    final int nextType = _nextBookType(currentType, _selectedType);
    setState(() {
      _saving = true;
      _lastAction = 'save';
    });
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .shelfUpdateBook(
            patch: <String, Object?>{
              'bookUrl': _bookUrl,
              'name': name,
              'author': author,
              'coverUrl': cover,
              'type': nextType,
            },
          );
      final Map<String, Object?> readback = await BusHub.instance.client
          .shelfGetBook(bookUrl: _bookUrl);
      final List<String> diffs = <String>[];
      if (_asString(ack['bookUrl']) != _bookUrl) {
        diffs.add('bookUrl');
      }
      if (_asString(readback['name']) != name) {
        diffs.add('name');
      }
      if (_asString(readback['author']) != author) {
        diffs.add('author');
      }
      if (_asString(readback['coverUrl']) != cover) {
        diffs.add('coverUrl');
      }
      if (_asInt(readback['type']) != nextType) {
        diffs.add('type');
      }
      if (!mounted) {
        return;
      }
      if (diffs.isNotEmpty) {
        _nameController.text = _asString(readback['name']);
        _authorController.text = _asString(readback['author']);
        _coverController.text = _asString(readback['coverUrl']);
        setState(() {
          _book = readback;
          _selectedType = _typeOf(_asInt(readback['type']));
          _lastAction = 'save-mismatch';
          _detail = '回读与提交不一致：${diffs.join('/')}';
        });
        _showMessage('保存后回读不一致：${diffs.join('/')}');
        return;
      }
      setState(() {
        _book = readback;
        _selectedType = _typeOf(_asInt(readback['type']));
        _lastAction = 'saved';
      });
      _showMessage('已保存');
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'save-failed';
        _detail = 'shelf.updateBook failed: $error';
      });
      _showMessage('保存失败（${error.arktsCode}）：${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'save-failed';
      });
      _showMessage('保存失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Widget _coverPreview(ThemeData theme, String coverText) {
    final bool isHttp =
        coverText.startsWith('http://') || coverText.startsWith('https://');
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 92,
        height: 128,
        color: theme.colorScheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: isHttp
            ? Image.network(
                coverText,
                width: 92,
                height: 128,
                fit: BoxFit.cover,
                errorBuilder:
                    (
                      BuildContext context,
                      Object error,
                      StackTrace? stackTrace,
                    ) => Icon(
                      Icons.broken_image_outlined,
                      color: theme.colorScheme.outline,
                    ),
              )
            : Text(
                coverText.isEmpty ? '无封面' : '非 http 地址',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall,
              ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, ThemeData theme) {
    final String coverText = _coverController.text.trim();
    final String readout =
        'phase=$_phase bookUrl=$_bookUrl loaded=${_loaded ? 1 : 0} '
        'type=${_kTypeLabels[_selectedType]}($_selectedType) '
        'rawType=${_asInt((_book ?? const <String, Object?>{})['type'])} '
        'changed=${_changedFields().join(',')} saving=$_saving last=$_lastAction';
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: <Widget>[
        Material(
          color: theme.colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              readout,
              key: const Key('bookInfoEditReadout'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _coverPreview(theme, coverText),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '封面预览来自「封面地址」输入（仅 http 地址可预览）。真源的本地选图、恢复书源封面（customCoverUrl）、'
                '重新获取封面均未迁移（契约未覆盖，见下方说明）。',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('editNameField'),
          controller: _nameController,
          enabled: !_saving,
          decoration: const InputDecoration(
            labelText: '书名',
            helperText: '必填；保存时去除首尾空白',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('editAuthorField'),
          controller: _authorController,
          enabled: !_saving,
          decoration: const InputDecoration(
            labelText: '作者',
            helperText: '保存时去除首尾空白',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('editCoverUrlField'),
          controller: _coverController,
          enabled: !_saving,
          onChanged: (String value) {
            setState(() {});
          },
          decoration: const InputDecoration(
            labelText: '封面地址 coverUrl',
            helperText: '可填网络地址；清空 = 把 coverUrl 置空（写回 book.coverUrl）',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: '书籍类型 type',
            helperText: '文本=8 / 音频=32 / 视频=4 / 图片=64；保存保留 local 位与其它位',
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              key: const Key('editTypeDropdown'),
              value: _selectedType,
              isExpanded: true,
              items: List<DropdownMenuItem<int>>.generate(
                _kTypeValues.length,
                (int index) => DropdownMenuItem<int>(
                  value: _kTypeValues[index],
                  child: Text(_kTypeLabels[index]),
                ),
              ),
              onChanged: _saving
                  ? null
                  : (int? value) {
                      if (value != null) {
                        setState(() {
                          _selectedType = value;
                        });
                      }
                    },
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          key: const Key('bookInfoUnmigrated'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('未迁移字段与能力（契约未覆盖）', style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                for (final String item in _kUnmigratedItems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('· $item', style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            key: const Key('btnBookKnowledge'),
            leading: const Icon(Icons.psychology_outlined),
            title: const Text('书籍知识（角色 / 事件 / 知识库）'),
            subtitle: const Text('跳转 /book/knowledge（ROUTE_BOOK_KNOWLEDGE）'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _saving ? null : _openKnowledge,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton(
                key: const Key('btnBookInfoSave'),
                onPressed: (_saving || !_loaded)
                    ? null
                    : () => unawaited(_save()),
                child: Text(_saving ? '保存中…' : '保存'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                key: const Key('btnBookInfoCancel'),
                onPressed: _saving ? null : _cancel,
                child: const Text('取消'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    final Widget body;
    if (hubFailed) {
      body = ErrorView(
        message: _detail.isEmpty ? '书籍信息加载失败' : _detail,
        onRetry: () => unawaited(_retryBoot()),
      );
    } else if (_error != null || _errorText.isNotEmpty) {
      body = ErrorView(
        message: _errorText.isEmpty ? '书籍信息加载失败' : _errorText,
        error: _error,
        onRetry: () => unawaited(_retryBoot()),
      );
    } else if (_phase != 'ready' || (_loading && !_loaded)) {
      body = LoadingView(
        label: _phase == 'ready' ? '正在读取…' : 'boot gate: $_phase · $_detail',
      );
    } else {
      body = _buildForm(context, theme);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('编辑书籍信息'),
        actions: <Widget>[
          IconButton(
            key: const Key('btnBookInfoReload'),
            icon: const Icon(Icons.refresh),
            tooltip: '重新读取（shelf.getBook）',
            onPressed: _saving ? null : () => unawaited(_retryBoot()),
          ),
        ],
      ),
      body: body,
    );
  }
}
