/// 常驻本地脚本服务的管理层：登记（落库）+ 运行（子进程）+ 订阅成源。
///
/// 一条登记对应一个 [ScriptService] 实例；运行态只在内存里，落库的是重建服务
/// 需要的参数（脚本路径、类型、端口、局域网开关）。跑的是用户自己的脚本，
/// 属于任意代码执行，所以只有显式点「启动」（或他自己勾了开机自启）才会起进程。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../storage/app_database.dart';

/// 界面用的一行：登记信息 + 当前运行快照。
class ServiceRow {
  ServiceRow({required this.record, required this.snapshot});

  final ScriptServiceRecord record;
  final ServiceSnapshot snapshot;

  bool get isLive =>
      snapshot.status == ServiceStatus.running ||
      snapshot.status == ServiceStatus.starting;

  /// 主订阅地址：优先挑能出播放列表的那个接口。
  Uri? get primaryUri {
    final base = snapshot.baseUri;
    if (base == null) return null;
    final endpoint =
        snapshot.endpoints.isEmpty ? null : snapshot.endpoints.first;
    return endpoint == null ? base : Uri.parse('$base$endpoint');
  }
}

typedef ServiceFactory = ScriptService Function();

class ServiceManager extends ChangeNotifier {
  ServiceManager(
      {required this.db, required this.addSource, ServiceFactory? factory})
      : _factory = factory ?? ScriptService.new {
    // 运行时长要一直走字，不然卡片会停在启动那一刻。
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_instances.isNotEmpty) notifyListeners();
    });
  }

  final AppDatabase db;

  /// 订阅动作复用 AppState 的源管理，避免两套添加逻辑。
  final Future<SourceRecord?> Function(String url, {String? title}) addSource;

  final ServiceFactory _factory;
  final Map<int, ScriptService> _instances = {};
  final Map<int, String> _errors = {};

  Timer? _tick;
  List<ScriptServiceRecord> _records = const [];
  String? registerError;

  List<ServiceRow> get rows => [
        for (final record in _records)
          ServiceRow(
              record: record,
              snapshot: _instances[record.id]?.snapshot ??
                  const ServiceSnapshot(status: ServiceStatus.idle)),
      ];

  ScriptServiceRecord? recordOf(int id) {
    for (final record in _records) {
      if (record.id == id) return record;
    }
    return null;
  }

  String? errorOf(int id) => _errors[id];

  Future<void> load() async {
    _records = await db.scriptServices();
    notifyListeners();
  }

  /// 启动某条服务。成功返回订阅地址；失败返回原因并记进 [errorOf]。
  Future<String?> start(ScriptServiceRecord record) async {
    _errors.remove(record.id);
    final service = _factory();
    _instances[record.id] = service;
    notifyListeners();
    try {
      final snapshot = await service.start(
        path: record.path,
        kind: switch (record.kind) {
          'python' => ScriptKind.python,
          'php' => ScriptKind.php,
          _ => null
        },
        port: record.port,
        lan: record.lan,
      );
      // 端口只有 Python 脚本是自己定的，回写一次下次就不用再探。
      await db.updateScriptService(record.copyWith(port: snapshot.port));
      await db.markServiceRun(record.id, baseUrl: snapshot.baseUri?.toString());
      await load();
      return snapshot.baseUri?.toString();
    } on Object catch (e) {
      _errors[record.id] = '$e';
      final removed = _instances.remove(record.id);
      if (removed != null) await removed.dispose();
      notifyListeners();
      return null;
    }
  }

  Future<void> stop(int id) async {
    final service = _instances.remove(id);
    if (service == null) return;
    await service.stop();
    await service.dispose();
    notifyListeners();
  }

  /// 退出前把应用自己拉起来的常驻子进程收干净：它们占着本机端口，
  /// 留在后台等于下次起应用时被自己挡在门外。
  Future<void> stopAll() async {
    for (final id in _instances.keys.toList(growable: false)) {
      await stop(id);
    }
  }

  Future<String?> toggle(ScriptServiceRecord record) async {
    if (_instances.containsKey(record.id)) {
      await stop(record.id);
      return null;
    }
    return start(record);
  }

  /// 局域网开关：绑定地址在启动参数里，正在跑的服务要重启才生效。
  Future<String?> setLan(ScriptServiceRecord record, bool value) async {
    await _save(record.copyWith(lan: value));
    if (!_instances.containsKey(record.id)) return null;
    await stop(record.id);
    return start(record.copyWith(lan: value));
  }

  Future<void> setAutoStart(ScriptServiceRecord record, bool value) =>
      _save(record.copyWith(autoStart: value));

  Future<void> _save(ScriptServiceRecord record) async {
    await db.updateScriptService(record);
    await load();
  }

  /// 添加登记：只校验扩展名并落库，不起进程。返回 null 时看 [registerError]。
  Future<ScriptServiceRecord?> register(String path,
      {String? label, int? port, bool lan = false}) async {
    final trimmed = path.trim();
    final kind = ScriptSource.kindOf(trimmed);
    if (kind == ScriptKind.playlistText) {
      registerError = '要选本机存在的 .py 或 .php 脚本：$trimmed';
      notifyListeners();
      return null;
    }
    if (!File(trimmed).existsSync()) {
      registerError = '找不到脚本文件：$trimmed';
      notifyListeners();
      return null;
    }
    registerError = null;
    final record = await db.addScriptService(
      File(trimmed).absolute.path,
      label: (label == null || label.trim().isEmpty)
          ? _fileName(trimmed)
          : label.trim(),
      kind: kind == ScriptKind.python ? 'python' : 'php',
      port: port,
      lan: lan,
    );
    await load();
    return record;
  }

  Future<void> remove(ScriptServiceRecord record) async {
    await stop(record.id);
    await db.deleteScriptService(record.id);
    _errors.remove(record.id);
    await load();
  }

  /// 把探到的服务地址登记成普通订阅源，之后拉列表走 127.0.0.1。返回 null 表示成功。
  Future<String?> subscribe(ServiceRow row) async {
    final uri = row.primaryUri;
    if (uri == null) {
      _errors[row.record.id] = '服务还没起来，探不到订阅地址';
      notifyListeners();
      return '先启动服务，再订阅';
    }
    final saved =
        await addSource(uri.toString(), title: row.record.label ?? uri.host);
    return saved == null ? '没能加入源列表，请检查源页的错误提示' : null;
  }

  /// 开机自启：依次拉起勾了自启的登记项，失败只记错误不打扰用户。
  Future<void> startAutoRuns() async {
    for (final record in _records.where((r) => r.autoStart)) {
      await start(record);
    }
  }

  static String _fileName(String path) {
    final index = path.lastIndexOf(Platform.pathSeparator);
    return index < 0 ? path : path.substring(index + 1);
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final service in _instances.values) {
      unawaited(service.dispose());
    }
    _instances.clear();
    super.dispose();
  }
}
