// book_source_edit_page.dart —— 书源编辑屏（#527 迁移批；消费 source.get / source.save / source.delete /
// source.import + source.list 已被探索页消费，registry 138）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/source/edit/BookSourceEditView.ets（629 行：顶栏/6 Tab/选项卡片/字段卡片/保存 FAB）
//   entry/src/main/ets/ui/book/source/edit/BookSourceEditModel.ets（201 行：load/save/importText/dirty 语义）
//   entry/src/main/ets/ui/book/source/edit/BookSourceEditFields.ets（232 行：6 Tab / 69 字段表 + 6 个选项开关）
//   entry/src/main/ets/ui/main/routes/BookSourceEditRouteScreen.ets（直接宿主编辑页，透传 sourceUrl 与 onBack）
//   entry/src/main/ets/ui/main/MainNavKey.ets:19 ROUTE_BOOK_SOURCE_EDIT='source/book/edit'；:216-219
//     BookSourceEditParam{sourceUrl}（空串 = 新建）；MainNavGraph.ets:243-248 挂载（sourceUrl + onBack）。
//   书源管理列表真源现状（只读）：ui/main/PORTING.md:365-380 与 docs/known-deviations.md:49 —— 书源管理页
//     （列表/分组/批量/导入四路径）已随 #281 移除，职责并入发现页 FindScreen（非本待迁项路由；Flutter 已在
//     explore_page.dart 消费 source.list 做换源列表）。本待迁项只有 source/book/edit，按下述路由口径实现编辑屏。
//
// 契约（源 entry/src/main/ets/bridge/methods/SourceMethods.ets；Dart typed client 见 bus/bus_typed.g.dart:405-419）：
//   source.get(sourceUrl) → {sourceUrl,name,group,type,enabled,customOrder,enabledExplore} | null（sourceRow 7 字段投影）
//   source.save(patch, originalUrl?) → {sourceUrl,saved,inserted}：patch 与旧行 JSON（实体键）按 key 覆盖后
//     BookSource.fromJson；patch.sourceUrl 是 originalUrl 缺省时的查找键（SourceMethods.ets:88-89）。因此本页 patch
//     同时带 sourceUrl（查找键，doc 口径）与实体键 bookSourceUrl/bookSourceName/bookSourceGroup/bookSourceType/
//     enabled/enabledExplore；桥把 patch 合并在旧行上，未投影字段保持库内原值不被清空。原 URL 改名走 originalUrl
//     传旧 URL（桥内：upsert 新 URL → 删旧行，同 BookSourceEditModel.ets:143-171）。
//   source.delete(sourceUrl) → {removed}（removed=1 删除一行 / 0 行不存在）。
//   source.import(text) → {added,updated,skipped,failed,errors}（单对象由桥包成数组；errors 为 string[]）。
//   写后回读：source.save/source.import 后按 source.get 回读当前源；source.get 的 7 字段投影是页面可读的全部字段。
// 路由：'/'+source/book/edit = /source/book/edit；arguments = sourceUrl（String；兼容 BookSourceEditParam 形状
//   Map{sourceUrl}；缺省空串 = 新建）。
//
// 功能点映射（ArkTS 真源 → Flutter）：
//   1. 顶栏：返回 / 标题「编辑书源」/ 调试（占位：toast '调试需在线抓取能力，当前版本未接入'，同 ArkTS）/ 更多菜单。
//   2. 6 Tab（基本信息/搜索/发现/详情/目录/正文）：TabBar + TabBarView，点选与左右滑动双向同步（等价 Tab 行 + Swiper）。
//   3. 选项卡片（基本信息顶部）：类型 文本/音频/图片/文件/视频 → bookSourceType 0-4；启用 → enabled；
//      发现 → enabledExplore（3 项可编辑，均在 source.get 投影内）。自动保存 Cookie（enabledCookieJar）/
//      事件监听（eventListener）/ 自定义按钮（customButton）→ 未迁移：投影没有这 3 个开关，不显示假开关。
//   4. 基本信息字段（13）：书源 URL / 书源名称 / 分组 可编辑（必填校验 + 分组空串提交 null）；其余 10 项
//      （注释/登录地址/登录 UI/登录检测 JS/封面解密 JS/详情页 URL 正则/请求头/变量说明/并发率/jsLib）未迁移（无投影）。
//   5. 搜索(11)/发现(12)/详情(12)/目录(10)/正文(11) = 56 个规则字段：未迁移（无投影），按 Tab 列出字段名与未迁移说明，
//      不造假、不提交无消费方字段；保存不覆盖库中这些已有字段（桥按旧行合并 patch）。
//   6. 加载：source.get(sourceUrl)；源不存在（null）→ 按新建空表单（同 ArkTS load）；失败走 ErrorView + 重试。
//   7. 保存：本地校验 URL/名称非空（同 ArkTS 文案「书源 URL 和名称不能为空」）→ source.save(patch, originalUrl) →
//      写后回读 source.get(saved.sourceUrl) → 提示「已保存」→ pop(true)；失败 SnackBar + 读数行透传 arktsCode，留在本页。
//   8. 脏检查与返回：快照比较 6 个可编辑字段；脏时返回弹「退出且不保存？」（否=留页 / 是=丢弃返回），不脏直接返回；
//      保存/删除/导入中（_busy）禁直接返回并提示忙态；系统返回经 PopScope 走同一路径（PopupMenu 的「返回」按 ArkTS requestClose 语义）。
//   9. 删除（编辑态，任务书要求的删除确认）：二次确认 → source.delete(originalUrl) → removed 判定 → pop(true)；失败留页。
//      ArkTS 编辑页本身无删除入口（删除在 FindScreen ⋮ 删除）；source.delete 契约的 UI 消费点落在本页编辑态。
//  10. 导入：更多菜单「导入书源」→ 多行 JSON 文本框 → source.import(text) → 回显 added/updated/skipped/failed/errors；
//      成功后（不脏且有当前源时）回读 source.get 刷新表单；失败 SnackBar + 读数行透传 arktsCode。
//  11. 未迁移（页内禁用/说明呈现，不造假）：自动补全（RuleComplete 依赖规则字段；source.save 无 autoComplete 入参）、
//      复制书源（整源 JSON 无法从 7 字段投影重建）、粘贴书源（剪贴板整源回填草稿未迁；改由「导入书源」写库）、
//      设置源变量/清除 Cookie/登录/搜索/分享/日志/帮助（同 ArkTS 禁用占位原因）。
//  12. 读数行 bookSourceEditReadout；加载/失败用 P6 LoadingView / ErrorView；BusException.arktsCode 原样透传。
//
// 取舍：
//   - 管理列表不属本路由（ArkTS #281 已删书源管理页；职责在发现页 FindScreen，Flutter 探索页已消费 source.list）。
//     本页只把与单源相关的删除（source.delete）与导入（source.import）落成页内动作，并在读数行/页内说明未接的
//     四路径（网址抓取/剪贴板自动读取/扫码/本地文件选择）与列表/分组/批量管理。
//   - 字段范围以 SourceMethods.ets 实际投影为准：7 字段中 customOrder 是排序统计字段、ArkTS 编辑页不暴露 → 只入读数行；
//     可编辑 6 项 = bookSourceUrl / bookSourceName / bookSourceGroup（source.get 投影键 sourceUrl/name/group）与
//     enabled / enabledExplore / type（投影键 enabled/enabledExplore/type）。
//   - source.get 返回 null 时同 ArkTS：按新建空表单（不报错、不据此造字段），页内提示「未找到书源：<url>（按新建处理）」。
//   - 新建态保存若 URL 已存在：桥按旧行合并且 inserted=false，读数行如实记录，不谎报新增；也不清空库内规则字段。
//   - 分组空串提交 null（同 ArkTS draftSet 空串=清空该键）；URL/名称校验 trim 非空但提交原值（同 ArkTS，不 trim 落库）。
//   - ArkTS「调试」是 toast 占位而非跳转调试页，本页同文案同行为（调试页 /source/book/debug 已迁，但不在本页发明跳转）。
//   - 导入只接文本（source.import canonical），不接原始选择（剪贴板自动读取/文件选择/扫码/网址抓取）——登记未迁移。
//
// 设备点检句柄：bookSourceEditReadout / bookSourceEditBack / bookSourceEditDebug / bookSourceEditMore /
//   bookSourceEditNotFound / bookSourceEditTab-<0..5> / bookSourceEditType / bookSourceEditEnabled /
//   bookSourceEditExplore / bookSourceEditCookieJar / bookSourceEditEventListener / bookSourceEditCustomButton /
//   bookSourceEditUrl / bookSourceEditName / bookSourceEditGroup / bookSourceEditUnmigratedTab-<1..5> /
//   bookSourceEditSave / bookSourceEditDelete / bookSourceEditDiscardDialog / bookSourceEditDiscardNo /
//   bookSourceEditDiscardYes / bookSourceEditDeleteDialog / bookSourceEditDeleteCancel / bookSourceEditDeleteConfirm /
//   bookSourceEditImportDialog / bookSourceEditImportText / bookSourceEditImportCancel / bookSourceEditImportConfirm /
//   bookSourceEditImportErrors；菜单项 bookSourceEditMenu<Import|AutoComplete|Copy|Paste|Variables|Cookie|Login|Search|Share|Log|Help>。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

const List<String> _kTabTitles = <String>['基本信息', '搜索', '发现', '详情', '目录', '正文'];
const List<String> _kTypeLabels = <String>['文本', '音频', '图片', '文件', '视频'];
const List<String> _kBasicUnmigratedFields = <String>[
  '注释',
  '登录地址',
  '登录 UI',
  '登录检测 JS',
  '封面解密 JS',
  '详情页 URL 正则',
  '请求头',
  '变量说明',
  '并发率',
  'jsLib',
];
const List<List<String>> _kUnmigratedTabFields = <List<String>>[
  <String>[
    '搜索 URL',
    '校验关键字',
    '书籍列表',
    '书名',
    '作者',
    '分类',
    '字数',
    '最新章节',
    '简介',
    '封面 URL',
    '详情页 URL',
  ],
  <String>[
    '发现 URL',
    '书籍列表',
    '书名',
    '作者',
    '分类',
    '字数',
    '最新章节',
    '简介',
    '封面 URL',
    '详情页 URL',
    '翻页参数名',
    '首页模块（JSON）',
  ],
  <String>[
    '详情页初始化',
    '书名',
    '作者',
    '分类',
    '字数',
    '最新章节',
    '简介',
    '封面 URL',
    '目录页 URL',
    '可重命名',
    '下载地址规则',
    '相关书籍',
  ],
  <String>[
    '更新前置 JS',
    '目录列表',
    '章节名称',
    '章节 URL',
    '格式化 JS',
    '是否卷',
    '章节信息',
    '是否 VIP',
    '是否购买',
    '下一页目录 URL',
  ],
  <String>[
    '正文',
    '副文内容',
    '章节名称（正文内取）',
    '下一页正文',
    '网页 JS',
    '源码正则',
    '替换正则',
    '图片样式',
    '图片解密 JS',
    '购买操作',
    'callBackJs',
  ],
];

int _asInt(Object? value, [int fallback = 0]) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? fallback;
  }
  return fallback;
}

bool _asBool(Object? value, bool fallback) {
  if (value is bool) {
    return value;
  }
  if (value is String) {
    return value == 'true';
  }
  return fallback;
}

class BookSourceEditPage extends StatefulWidget {
  const BookSourceEditPage({super.key, this.sourceUrl = ''});

  /// 空串 = 新建（MainNavKey.ets#BookSourceEditParam.sourceUrl 空串口径）。
  final String sourceUrl;

  /// 设备点检句柄。
  static const Key keyReadout = Key('bookSourceEditReadout');
  static const Key keyBack = Key('bookSourceEditBack');
  static const Key keyDebug = Key('bookSourceEditDebug');
  static const Key keyMore = Key('bookSourceEditMore');
  static const Key keyNotFound = Key('bookSourceEditNotFound');
  static const Key keyType = Key('bookSourceEditType');
  static const Key keyEnabled = Key('bookSourceEditEnabled');
  static const Key keyExplore = Key('bookSourceEditExplore');
  static const Key keyCookieJar = Key('bookSourceEditCookieJar');
  static const Key keyEventListener = Key('bookSourceEditEventListener');
  static const Key keyCustomButton = Key('bookSourceEditCustomButton');
  static const Key keyUrl = Key('bookSourceEditUrl');
  static const Key keyName = Key('bookSourceEditName');
  static const Key keyGroup = Key('bookSourceEditGroup');
  static const Key keySave = Key('bookSourceEditSave');
  static const Key keyDelete = Key('bookSourceEditDelete');
  static const Key keyDiscardDialog = Key('bookSourceEditDiscardDialog');
  static const Key keyDiscardNo = Key('bookSourceEditDiscardNo');
  static const Key keyDiscardYes = Key('bookSourceEditDiscardYes');
  static const Key keyDeleteDialog = Key('bookSourceEditDeleteDialog');
  static const Key keyDeleteCancel = Key('bookSourceEditDeleteCancel');
  static const Key keyDeleteConfirm = Key('bookSourceEditDeleteConfirm');
  static const Key keyImportDialog = Key('bookSourceEditImportDialog');
  static const Key keyImportText = Key('bookSourceEditImportText');
  static const Key keyImportCancel = Key('bookSourceEditImportCancel');
  static const Key keyImportConfirm = Key('bookSourceEditImportConfirm');
  static const Key keyImportErrors = Key('bookSourceEditImportErrors');
  static const Key keyMenuImport = Key('bookSourceEditMenuImport');
  static const Key keyMenuAutoComplete = Key('bookSourceEditMenuAutoComplete');
  static const Key keyMenuCopy = Key('bookSourceEditMenuCopy');
  static const Key keyMenuPaste = Key('bookSourceEditMenuPaste');
  static const Key keyMenuVariables = Key('bookSourceEditMenuVariables');
  static const Key keyMenuCookie = Key('bookSourceEditMenuCookie');
  static const Key keyMenuLogin = Key('bookSourceEditMenuLogin');
  static const Key keyMenuSearch = Key('bookSourceEditMenuSearch');
  static const Key keyMenuShare = Key('bookSourceEditMenuShare');
  static const Key keyMenuLog = Key('bookSourceEditMenuLog');
  static const Key keyMenuHelp = Key('bookSourceEditMenuHelp');

  @override
  State<BookSourceEditPage> createState() => _BookSourceEditPageState();
}

class _BookSourceEditPageState extends State<BookSourceEditPage> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _groupController = TextEditingController();
  final TextEditingController _importController = TextEditingController();

  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  bool _loaded = false;
  BusException? _loadError;
  String _loadErrorText = '';
  String _notFoundUrl = '';

  int _type = 0;
  bool _enabled = true;
  bool _enabledExplore = true;
  String _originalUrl = '';
  String _baseline = '';
  bool _dirty = false;
  bool _saving = false;
  bool _deleting = false;
  bool _importing = false;
  String? _urlError;
  String? _nameError;
  String _lastAction = '尚未操作';

  bool get _busy => _saving || _deleting || _importing;

  @override
  void initState() {
    super.initState();
    _urlController.addListener(_onFieldChanged);
    _nameController.addListener(_onFieldChanged);
    _groupController.addListener(_onFieldChanged);
    _baseline = _snapshot();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _urlController.dispose();
    _nameController.dispose();
    _groupController.dispose();
    _importController.dispose();
    super.dispose();
  }

  String _snapshot() {
    return <String>[
      _urlController.text,
      _nameController.text,
      _groupController.text,
      '$_type',
      '$_enabled',
      '$_enabledExplore',
    ].join('\u0001');
  }

  void _onFieldChanged() {
    if (!mounted) {
      return;
    }
    setState(() {
      _dirty = _loaded && _snapshot() != _baseline;
      if (_urlError != null && _urlController.text.trim().isNotEmpty) {
        _urlError = null;
      }
      if (_nameError != null && _nameController.text.trim().isNotEmpty) {
        _nameError = null;
      }
    });
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(
        onPhase: (String phase, String detail) {
          if (!mounted) {
            return;
          }
          setState(() {
            if (_phase != 'ready') {
              _phase = phase;
              _detail = detail;
            }
          });
        },
      );
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _detail = error.toString();
        _bootError = error;
      });
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = hub.phase;
      _detail = hub.detail;
      _bootError = null;
    });
    if (hub.phase != 'ready') {
      return;
    }
    await _loadSource();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _loaded = false;
      _loadError = null;
      _loadErrorText = '';
    });
    await _boot();
  }

  Future<void> _retryLoad() async {
    setState(() {
      _loadError = null;
      _loadErrorText = '';
      _loaded = false;
    });
    await _loadSource();
  }

  void _applyValues({
    required String url,
    required String name,
    required String group,
    required int type,
    required bool enabled,
    required bool enabledExplore,
  }) {
    _urlController.text = url;
    _nameController.text = name;
    _groupController.text = group;
    _type = type;
    _enabled = enabled;
    _enabledExplore = enabledExplore;
    _urlError = null;
    _nameError = null;
  }

  Future<void> _loadSource() async {
    final String target = widget.sourceUrl;
    if (target.isEmpty) {
      _applyValues(
        url: '',
        name: '',
        group: '',
        type: 0,
        enabled: true,
        enabledExplore: true,
      );
      setState(() {
        _originalUrl = '';
        _notFoundUrl = '';
        _loaded = true;
        _loadError = null;
        _loadErrorText = '';
        _baseline = _snapshot();
        _dirty = false;
        _lastAction = '新建模式（sourceUrl 空；默认 type=0/enabled=true/enabledExplore=true，同 ArkTS load(new BookSource())）';
      });
      return;
    }
    try {
      final Object? raw = await BusHub.instance.client.sourceGet(sourceUrl: target);
      if (!mounted) {
        return;
      }
      if (raw == null) {
        _applyValues(
          url: '',
          name: '',
          group: '',
          type: 0,
          enabled: true,
          enabledExplore: true,
        );
        setState(() {
          _originalUrl = '';
          _notFoundUrl = target;
          _loaded = true;
          _loadError = null;
          _loadErrorText = '';
          _baseline = _snapshot();
          _dirty = false;
          _lastAction = 'source.get(sourceUrl=$target) → null（按新建空表单处理，同 ArkTS load）';
        });
        return;
      }
      final Map<String, Object?> row = BusClient.asMap(raw);
      final String url = row['sourceUrl']?.toString() ?? '';
      final String name = row['name']?.toString() ?? '';
      final String group = row['group'] == null ? '' : row['group'].toString();
      final int type = _asInt(row['type'], 0);
      final bool enabled = _asBool(row['enabled'], true);
      final bool enabledExplore = _asBool(row['enabledExplore'], true);
      final int customOrder = _asInt(row['customOrder'], 0);
      _applyValues(
        url: url,
        name: name,
        group: group,
        type: type,
        enabled: enabled,
        enabledExplore: enabledExplore,
      );
      setState(() {
        _originalUrl = url;
        _notFoundUrl = '';
        _loaded = true;
        _loadError = null;
        _loadErrorText = '';
        _baseline = _snapshot();
        _dirty = false;
        _lastAction = 'source.get ok: sourceUrl=$url name=$name group=${group.isEmpty ? '(空)' : group}'
            ' type=$type enabled=$enabled enabledExplore=$enabledExplore customOrder=$customOrder';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loaded = false;
        _loadError = error;
        _loadErrorText = '读取书源失败：${error.message}';
        _lastAction = 'source.get 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loaded = false;
        _loadError = null;
        _loadErrorText = '读取书源失败：$error';
        _lastAction = 'source.get 失败 $error';
      });
    }
  }

  Future<void> _save() async {
    if (_busy) {
      return;
    }
    final String url = _urlController.text;
    final String name = _nameController.text;
    final String groupText = _groupController.text;
    final bool urlEmpty = url.trim().isEmpty;
    final bool nameEmpty = name.trim().isEmpty;
    if (urlEmpty || nameEmpty) {
      setState(() {
        _urlError = urlEmpty ? '书源 URL 不能为空' : null;
        _nameError = nameEmpty ? '书源名称不能为空' : null;
        _lastAction = '校验失败：书源 URL 和名称不能为空（未调用 source.save）';
      });
      _showMessage('书源 URL 和名称不能为空');
      return;
    }
    final Map<String, Object?> patch = <String, Object?>{
      'sourceUrl': url,
      'bookSourceUrl': url,
      'bookSourceName': name,
      'bookSourceGroup': groupText.isEmpty ? null : groupText,
      'bookSourceType': _type,
      'enabled': _enabled,
      'enabledExplore': _enabledExplore,
    };
    setState(() {
      _saving = true;
      _urlError = null;
      _nameError = null;
      _lastAction = 'source.save 提交中…（originalUrl=${_originalUrl.isEmpty ? '(无)' : _originalUrl}）';
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client.sourceSave(
        patch: patch,
        originalUrl: _originalUrl.isEmpty ? null : _originalUrl,
      );
      if (!mounted) {
        return;
      }
      final String savedUrl = result['sourceUrl']?.toString() ?? url;
      final bool saved = _asBool(result['saved'], false);
      final bool inserted = _asBool(result['inserted'], false);
      String readBackNote = '回读未执行';
      try {
        final Object? check = await BusHub.instance.client.sourceGet(sourceUrl: savedUrl);
        if (!mounted) {
          return;
        }
        if (check == null) {
          readBackNote = '回读 source.get → null';
        } else {
          final Map<String, Object?> row = BusClient.asMap(check);
          readBackNote = '回读 source.get ok: name=${row['name']} group=${row['group']}'
              ' type=${row['type']} enabled=${row['enabled']} enabledExplore=${row['enabledExplore']}';
        }
      } on BusException catch (error) {
        readBackNote = '回读 source.get 失败 arktsCode=${error.arktsCode}（以 save 返回为准）';
      } catch (error) {
        readBackNote = '回读 source.get 失败 $error（以 save 返回为准）';
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _originalUrl = savedUrl;
        _baseline = _snapshot();
        _dirty = false;
        _lastAction = 'source.save ok: sourceUrl=$savedUrl saved=$saved inserted=$inserted · $readBackNote';
      });
      _showMessage('已保存');
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'source.save 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('保存失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'source.save 失败 $error';
      });
      _showMessage('保存失败：$error');
    }
  }

  Future<bool> _confirmDiscard() async {
    final bool? leave = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: BookSourceEditPage.keyDiscardDialog,
          title: const Text('退出且不保存？'),
          content: const Text('当前书源有未保存的修改。'),
          actions: <Widget>[
            TextButton(
              key: BookSourceEditPage.keyDiscardNo,
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('否'),
            ),
            TextButton(
              key: BookSourceEditPage.keyDiscardYes,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('是'),
            ),
          ],
        );
      },
    );
    return leave == true;
  }

  Future<void> _requestClose() async {
    if (_busy) {
      _showMessage(_saving ? '正在保存…' : (_deleting ? '正在删除…' : '正在导入…'));
      return;
    }
    if (!_dirty) {
      Navigator.of(context).pop(false);
      return;
    }
    final bool leave = await _confirmDiscard();
    if (!mounted) {
      return;
    }
    if (leave) {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _confirmDelete() async {
    if (_busy || _originalUrl.isEmpty) {
      return;
    }
    final String label = _nameController.text.trim().isEmpty
        ? _originalUrl
        : _nameController.text.trim();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: BookSourceEditPage.keyDeleteDialog,
          title: const Text('删除书源'),
          content: Text('确定删除「$label」吗？删除后不可恢复。'),
          actions: <Widget>[
            TextButton(
              key: BookSourceEditPage.keyDeleteCancel,
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: BookSourceEditPage.keyDeleteConfirm,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error,
              ),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      await _deleteSource();
    }
  }

  Future<void> _deleteSource() async {
    if (_busy || _originalUrl.isEmpty) {
      return;
    }
    final String target = _originalUrl;
    setState(() {
      _deleting = true;
      _lastAction = 'source.delete 提交中…（sourceUrl=$target）';
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client.sourceDelete(sourceUrl: target);
      if (!mounted) {
        return;
      }
      final int removed = _asInt(result['removed'], 0);
      setState(() {
        _deleting = false;
        _lastAction = 'source.delete(sourceUrl=$target) ok → removed=$removed';
      });
      _showMessage(removed > 0 ? '已删除' : '书源不存在（removed=0）');
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction = 'source.delete 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction = 'source.delete 失败 $error';
      });
      _showMessage('删除失败：$error');
    }
  }

  Future<void> _openImportDialog() async {
    if (_busy) {
      return;
    }
    _importController.clear();
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: BookSourceEditPage.keyImportDialog,
          title: const Text('导入书源'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  '粘贴书源 JSON（数组或单对象），调用 source.import 写入书源库。'
                  '不接网址抓取 / 剪贴板自动读取 / 扫码 / 本地文件选择（未迁移）。',
                ),
                const SizedBox(height: 8),
                TextField(
                  key: BookSourceEditPage.keyImportText,
                  controller: _importController,
                  minLines: 6,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    hintText: '[{"bookSourceUrl":"...","bookSourceName":"..."}]',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              key: BookSourceEditPage.keyImportCancel,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              key: BookSourceEditPage.keyImportConfirm,
              onPressed: () => Navigator.of(dialogContext).pop(_importController.text),
              child: const Text('导入'),
            ),
          ],
        );
      },
    );
    if (text != null && mounted) {
      await _runImport(text);
    }
  }

  Future<void> _runImport(String text) async {
    if (_busy) {
      return;
    }
    if (text.trim().isEmpty) {
      setState(() {
        _lastAction = 'source.import 未调用：文本为空';
      });
      _showMessage('请输入书源 JSON');
      return;
    }
    setState(() {
      _importing = true;
      _lastAction = 'source.import 提交中…';
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client.sourceImport(text: text);
      if (!mounted) {
        return;
      }
      final int added = _asInt(result['added'], 0);
      final int updated = _asInt(result['updated'], 0);
      final int skipped = _asInt(result['skipped'], 0);
      final int failed = _asInt(result['failed'], 0);
      final List<String> errors = ((result['errors'] as List?) ?? const <Object?>[])
          .map((Object? item) => item.toString())
          .toList();
      String summary = 'source.import ok → added=$added updated=$updated skipped=$skipped failed=$failed errors=${errors.length}';
      final bool canReadBack = !_dirty && _originalUrl.isNotEmpty;
      if (canReadBack) {
        summary = '$summary · ${await _readBackAfterImport()}';
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _lastAction = summary;
      });
      _showMessage('导入完成：新增 $added · 更新 $updated · 跳过 $skipped · 失败 $failed');
      if (errors.isNotEmpty && mounted) {
        await showDialog<void>(
          context: context,
          builder: (BuildContext dialogContext) {
            return AlertDialog(
              key: BookSourceEditPage.keyImportErrors,
              title: Text('导入错误明细（${errors.length}）'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final String errorText in errors) Text(errorText),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('知道了'),
                ),
              ],
            );
          },
        );
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _lastAction = 'source.import 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('导入失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _lastAction = 'source.import 失败 $error';
      });
      _showMessage('导入失败：$error');
    }
  }

  Future<String> _readBackAfterImport() async {
    try {
      final Object? raw = await BusHub.instance.client.sourceGet(sourceUrl: _originalUrl);
      if (!mounted) {
        return '回读 source.get 跳过（页面已卸载）';
      }
      if (raw == null) {
        return '回读 source.get → null';
      }
      final Map<String, Object?> row = BusClient.asMap(raw);
      final String group = row['group'] == null ? '' : row['group'].toString();
      _applyValues(
        url: row['sourceUrl']?.toString() ?? _originalUrl,
        name: row['name']?.toString() ?? '',
        group: group,
        type: _asInt(row['type'], 0),
        enabled: _asBool(row['enabled'], true),
        enabledExplore: _asBool(row['enabledExplore'], true),
      );
      setState(() {
        _baseline = _snapshot();
        _dirty = false;
      });
      return '回读 source.get ok（已刷新表单）';
    } on BusException catch (error) {
      return '回读 source.get 失败 arktsCode=${error.arktsCode}（以 import 返回为准）';
    } catch (error) {
      return '回读 source.get 失败 $error（以 import 返回为准）';
    }
  }

  void _onDebug() {
    setState(() {
      _lastAction = '调试：占位（同 ArkTS BookSourceEditView：需在线抓取能力，当前版本未接入）';
    });
    _showMessage('调试需在线抓取能力，当前版本未接入');
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _readout() {
    final String mode = _originalUrl.isEmpty ? '新建' : '编辑';
    return 'source.edit · $mode sourceUrl=${widget.sourceUrl.isEmpty ? '(空)' : widget.sourceUrl}'
        ' · phase=$_phase · loaded=$_loaded · dirty=$_dirty · saving=$_saving · $_lastAction';
  }

  List<int> _typeOptions() {
    final List<int> options = <int>[0, 1, 2, 3, 4];
    if (!options.contains(_type)) {
      options.add(_type);
    }
    return options;
  }

  String _typeLabel(int type) {
    if (type >= 0 && type < _kTypeLabels.length) {
      return _kTypeLabels[type];
    }
    return '未知（$type）';
  }

  Widget _unmigratedSwitchTile({required Key key, required String title, required String reason}) {
    return ListTile(
      key: key,
      enabled: false,
      title: Text(title),
      subtitle: Text(reason),
      trailing: const Text('未迁移'),
    );
  }

  Widget _buildBasicTab(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<int> typeOptions = _typeOptions();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: <Widget>[
        if (_notFoundUrl.isNotEmpty) ...<Widget>[
          Card(
            key: BookSourceEditPage.keyNotFound,
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '未找到书源：$_notFoundUrl（source.get 返回 null，按新建空表单处理，同 ArkTS load）',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text('选项', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              ListTile(
                title: const Text('类型'),
                trailing: DropdownButton<int>(
                  key: BookSourceEditPage.keyType,
                  value: _type,
                  items: <DropdownMenuItem<int>>[
                    for (final int option in typeOptions)
                      DropdownMenuItem<int>(value: option, child: Text(_typeLabel(option))),
                  ],
                  onChanged: _busy
                      ? null
                      : (int? value) {
                          if (value != null) {
                            setState(() {
                              _type = value;
                              _dirty = _snapshot() != _baseline;
                            });
                          }
                        },
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                key: BookSourceEditPage.keyEnabled,
                title: const Text('启用'),
                subtitle: const Text('enabled'),
                value: _enabled,
                onChanged: _busy
                    ? null
                    : (bool value) {
                        setState(() {
                          _enabled = value;
                          _dirty = _snapshot() != _baseline;
                        });
                      },
              ),
              const Divider(height: 1),
              SwitchListTile(
                key: BookSourceEditPage.keyExplore,
                title: const Text('发现'),
                subtitle: const Text('enabledExplore'),
                value: _enabledExplore,
                onChanged: _busy
                    ? null
                    : (bool value) {
                        setState(() {
                          _enabledExplore = value;
                          _dirty = _snapshot() != _baseline;
                        });
                      },
              ),
              const Divider(height: 1),
              _unmigratedSwitchTile(
                key: BookSourceEditPage.keyCookieJar,
                title: '自动保存 Cookie',
                reason: '未迁移：source.get 仅投影 7 字段，未返回 enabledCookieJar 当前值',
              ),
              const Divider(height: 1),
              _unmigratedSwitchTile(
                key: BookSourceEditPage.keyEventListener,
                title: '事件监听',
                reason: '未迁移：source.get 仅投影 7 字段，未返回 eventListener 当前值',
              ),
              const Divider(height: 1),
              _unmigratedSwitchTile(
                key: BookSourceEditPage.keyCustomButton,
                title: '自定义按钮',
                reason: '未迁移：source.get 仅投影 7 字段，未返回 customButton 当前值',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('基本信息字段（契约投影可编辑）', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          key: BookSourceEditPage.keyUrl,
          controller: _urlController,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: '书源 URL（必填）',
            helperText: '实体字段 bookSourceUrl；同时作为 source.save 查找键 sourceUrl',
            errorText: _urlError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: BookSourceEditPage.keyName,
          controller: _nameController,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: '书源名称（必填）',
            helperText: '实体字段 bookSourceName',
            errorText: _nameError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: BookSourceEditPage.keyGroup,
          controller: _groupController,
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: '分组',
            helperText: '实体字段 bookSourceGroup；留空提交 null（同 ArkTS draftSet 空串=清空该键）',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 20),
        Text('未迁移字段（契约未投影，不可编辑）', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              for (final String label in _kBasicUnmigratedFields)
                ListTile(
                  dense: true,
                  enabled: false,
                  title: Text(label),
                  trailing: const Text('未迁移'),
                ),
            ],
          ),
        ),
        if (_originalUrl.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              key: BookSourceEditPage.keyDelete,
              leading: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              title: Text('删除书源', style: TextStyle(color: theme.colorScheme.error)),
              subtitle: const Text('调用 source.delete，二次确认；删除后不可恢复'),
              onTap: _busy ? null : () => unawaited(_confirmDelete()),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUnmigratedTab(BuildContext context, int index) {
    final ThemeData theme = Theme.of(context);
    final String tabName = _kTabTitles[index];
    final List<String> labels = _kUnmigratedTabFields[index - 1];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: <Widget>[
        Card(
          key: Key('bookSourceEditUnmigratedTab-$index'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '「$tabName」Tab 共 ${labels.length} 个字段未迁移：契约 source.get 仅投影 7 字段'
              '（sourceUrl, name, group, type, enabled, customOrder, enabledExplore），本 Tab 规则字段无读取投影，'
              '不造假、不提交无消费方字段；保存不改动库中这些已有字段（source.save 按旧行合并 patch）。',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              for (final String label in labels)
                ListTile(
                  dense: true,
                  enabled: false,
                  title: Text(label),
                  trailing: const Text('未迁移'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEditor(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DefaultTabController(
      length: _kTabTitles.length,
      child: Column(
        children: <Widget>[
          Material(
            color: theme.colorScheme.surface,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: <Widget>[
                for (int i = 0; i < _kTabTitles.length; i++)
                  Tab(key: Key('bookSourceEditTab-$i'), text: _kTabTitles[i]),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                _buildBasicTab(context),
                for (int i = 1; i < _kTabTitles.length; i++)
                  _buildUnmigratedTab(context, i),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    if (hubFailed) {
      return ErrorView(
        message: 'bus 引导失败：${_detail.isEmpty ? _phase : _detail}',
        error: _bootError,
        onRetry: () => unawaited(_retryBoot()),
      );
    }
    if (_phase != 'ready') {
      return LoadingView(
        label: 'boot gate: $_phase${_detail.isEmpty ? '' : ' · $_detail'}',
      );
    }
    return Column(
      children: <Widget>[
        Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _readout(),
                key: BookSourceEditPage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(child: _buildReadyContent(context)),
      ],
    );
  }

  Widget _buildReadyContent(BuildContext context) {
    if (_loadError != null || _loadErrorText.isNotEmpty) {
      return ErrorView(
        message: _loadErrorText,
        error: _loadError,
        onRetry: () => unawaited(_retryLoad()),
      );
    }
    if (!_loaded) {
      return const LoadingView(label: '正在读取书源…');
    }
    return _buildEditor(context);
  }

  @override
  Widget build(BuildContext context) {
    final bool showFab = _phase == 'ready'
        && _loaded
        && _loadError == null
        && _loadErrorText.isEmpty;
    return PopScope<Object?>(
      // _busy（保存/删除/导入）期间禁止直接 pop，返回改走 _requestClose 的忙态提示。
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        unawaited(_requestClose());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: BookSourceEditPage.keyBack,
            tooltip: '返回',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => unawaited(_requestClose()),
          ),
          title: const Text('编辑书源'),
          actions: <Widget>[
            TextButton(
              key: BookSourceEditPage.keyDebug,
              onPressed: _onDebug,
              child: const Text('调试'),
            ),
            PopupMenuButton<String>(
              key: BookSourceEditPage.keyMore,
              tooltip: '更多操作',
              icon: const Icon(Icons.more_vert),
              onSelected: (String value) {
                if (value == 'import') {
                  unawaited(_openImportDialog());
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuImport,
                  value: 'import',
                  child: Text('导入书源（source.import）'),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuAutoComplete,
                  enabled: false,
                  child: Text('自动补全（未迁移：规则字段无契约投影）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuCopy,
                  enabled: false,
                  child: Text('复制书源（未迁移：无整源 JSON 读取契约）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuPaste,
                  enabled: false,
                  child: Text('粘贴书源（未迁移：改用「导入书源」写库）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuVariables,
                  enabled: false,
                  child: Text('设置源变量（暂不支持：缺 SourceConfig）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuCookie,
                  enabled: false,
                  child: Text('清除 Cookie（暂不支持：缺 Cookie 存储）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuLogin,
                  enabled: false,
                  child: Text('登录（暂不支持：需登录页）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuSearch,
                  enabled: false,
                  child: Text('搜索（暂不支持：需在线检索）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuShare,
                  enabled: false,
                  child: Text('分享（暂不支持：需系统分享）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuLog,
                  enabled: false,
                  child: Text('日志（暂不支持：需 AppLog）'),
                ),
                const PopupMenuItem<String>(
                  key: BookSourceEditPage.keyMenuHelp,
                  enabled: false,
                  child: Text('帮助（暂不支持：需 Markdown 资源）'),
                ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: Builder(
            builder: (BuildContext bodyContext) => _buildBody(bodyContext),
          ),
        ),
        floatingActionButton: showFab
            ? FloatingActionButton.extended(
                key: BookSourceEditPage.keySave,
                onPressed: _busy ? null : () => unawaited(_save()),
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving ? '保存中…' : '保存'),
              )
            : null,
      ),
    );
  }
}
