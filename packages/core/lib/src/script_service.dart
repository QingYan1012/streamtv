/// 常驻脚本服务：把用户的 `.py` / `.php` 当本地 HTTP 服务跑起来。
///
/// 与 [ScriptSource] 的一次性执行不同，这里子进程一直活着，跑出来的是一个订阅地址
/// （例如 `http://127.0.0.1:8767/all.m3u`），所以关心的是：端口在哪、活着没有、
/// 提供哪些接口、局域网能不能访问。执行的是用户自己的脚本，属于任意代码执行，
/// 入口必须留在显式添加/确认之后。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'script_source.dart';

/// 服务生命周期状态。
enum ServiceStatus { idle, starting, running, stopped, failed }

class ServiceSnapshot {
  const ServiceSnapshot({
    required this.status,
    this.pid,
    this.port,
    this.baseUri,
    this.lanUri,
    this.endpoints = const [],
    this.startedAt,
    this.exitCode,
    this.logTail = '',
  });

  final ServiceStatus status;
  final int? pid;
  final int? port;
  final Uri? baseUri;

  /// 局域网入口；脚本自己绑定 127.0.0.1 时为 null，表示它不对外。
  final Uri? lanUri;

  /// 探测到的接口路径，已按可用性排序（能出列表的排前面）。
  final List<String> endpoints;
  final DateTime? startedAt;
  final int? exitCode;

  /// 子进程输出末尾若干行，用于排查脚本为什么没起来。
  final String logTail;

  Duration uptime(DateTime now) => startedAt == null ? Duration.zero : now.difference(startedAt!);

  ServiceSnapshot copyWith({
    ServiceStatus? status,
    int? pid,
    int? port,
    Uri? baseUri,
    Uri? lanUri,
    List<String>? endpoints,
    DateTime? startedAt,
    int? exitCode,
    String? logTail,
  }) =>
      ServiceSnapshot(
        status: status ?? this.status,
        pid: pid ?? this.pid,
        port: port ?? this.port,
        baseUri: baseUri ?? this.baseUri,
        lanUri: lanUri ?? this.lanUri,
        endpoints: endpoints ?? this.endpoints,
        startedAt: startedAt ?? this.startedAt,
        exitCode: exitCode ?? this.exitCode,
        logTail: logTail ?? this.logTail,
      );
}

/// 起进程这一步抽出来，测试里可以换成假进程。
typedef ServiceStarter = Future<Process> Function(String executable, List<String> arguments);

/// 读「哪个端口属于这个 pid」，Windows 走 netstat，Linux 走 ss。
typedef ListenerReader = Future<List<int>> Function(int pid);

/// 试请求一个接口，返回响应前若干字节（判断像不像播放列表）。
typedef EndpointProbe = Future<String?> Function(Uri url, {Duration timeout});

/// 本机局域网 IPv4。
typedef LanAddressReader = Future<String?> Function();

/// 空闲端口分配器。
typedef PortPicker = Future<int> Function();

class ScriptService {
  ScriptService({
    ServiceStarter? starter,
    ListenerReader? listenerReader,
    EndpointProbe? probe,
    PortPicker? portPicker,
    LanAddressReader? lanReader,
    ProcessResolver? resolver,
    this.timeout = const Duration(seconds: 20),
  })  : _starter = starter ?? _startProcess,
        _readListeners = listenerReader ?? readListeningPorts,
        _probe = probe ?? defaultEndpointProbe,
        _portPicker = portPicker ?? pickFreePort,
        _lanReader = lanReader ?? readLanAddress,
        _resolver = resolver ?? findInterpreter;

  final ServiceStarter _starter;
  final ListenerReader _readListeners;
  final EndpointProbe _probe;
  final PortPicker _portPicker;
  final LanAddressReader _lanReader;
  final ProcessResolver _resolver;
  final Duration timeout;

  Process? _process;
  ServiceSnapshot _snapshot = const ServiceSnapshot(status: ServiceStatus.idle);
  List<String> _routes = const [];
  bool _exited = false;
  final List<String> _log = [];
  Timer? _pollTimer;
  final StreamController<ServiceSnapshot> _changes = StreamController<ServiceSnapshot>.broadcast();

  ServiceSnapshot get snapshot => _snapshot;

  Stream<ServiceSnapshot> get changes => _changes.stream;

  bool get isRunning => _snapshot.status == ServiceStatus.running || _snapshot.status == ServiceStatus.starting;

  /// 启动服务并等到端口就绪。[port] 为空时：PHP 由本机挑空闲端口，Python 只能从脚本输出/端口表里探。
  Future<ServiceSnapshot> start({
    required String path,
    ScriptKind? kind,
    int? port,
    bool lan = false,
  }) async {
    if (isRunning) await stop();
    final scriptKind = kind ?? ScriptSource.kindOf(path);
    if (scriptKind == ScriptKind.playlistText) {
      throw ScriptException('只有 .py / .php 能当服务跑：$path');
    }
    final interpreter = _resolver(scriptKind);
    if (interpreter == null) {
      throw ScriptException('本机没有可用的 ${scriptKind == ScriptKind.python ? 'Python' : 'PHP'} 解释器');
    }

    final bind = lan ? '0.0.0.0' : '127.0.0.1';
    final arguments = <String>[];
    int? assigned = port;
    if (scriptKind == ScriptKind.php) {
      // PHP 的内置 server 用脚本本身当路由，端口由我们定，局域网开关也就是换绑定地址。
      assigned ??= await _portPicker();
      arguments.addAll(['-S', '$bind:$assigned', path]);
    } else {
      // Python 脚本通常把端口写死在自己代码里，只能探。
      arguments.add(path);
    }

    _log.clear();
    _exited = false;
    _routes = await readScriptRoutes(path);
    _snapshot = const ServiceSnapshot(status: ServiceStatus.starting);
    _emit();
    final process = await _starter(interpreter, arguments);
    _process = process;
    _snapshot = _snapshot.copyWith(pid: process.pid, port: assigned, startedAt: DateTime.now());
    _emit();

    // 容错解码：脚本在中文 Windows 上常按 GBK 往标准输出写日志，严格 UTF-8 会把这条
    // 流整个打断（Missing extension byte），端口探测与面板日志就都收不到了。
    const lenient = Utf8Decoder(allowMalformed: true);
    process.stdout
        .transform(lenient)
        .transform(const LineSplitter())
        .listen(_onLine);
    process.stderr
        .transform(lenient)
        .transform(const LineSplitter())
        .listen(_onLine);
    unawaited(process.exitCode.then(_onExit));

    final ready = await _waitForPort(process, assigned);
    if (ready == null) {
      await stop();
      throw ScriptException('脚本起来了但没探到监听端口，可能是它自己退出了', details: _tail());
    }
    final host = lan ? await _lanReader() : null;
    _snapshot = _snapshot.copyWith(
      status: ServiceStatus.running,
      port: ready,
      baseUri: Uri.parse('http://127.0.0.1:$ready'),
      lanUri: host != null ? Uri.parse('http://$host:$ready') : null,
    );
    _emit();
    _snapshot = _snapshot.copyWith(endpoints: await detectEndpoints(_snapshot.baseUri!, routes: _routes, probe: _probe));
    _emit();
    _startPolling();
    return _snapshot;
  }

  /// 端口就绪 = 脚本自己打印了地址，或该 pid 真的在 LISTENING。
  Future<int?> _waitForPort(Process process, int? assigned) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (_exited) return null;
      final fromText = _portFromLog();
      if (fromText != null) return fromText;
      final listened = await _readListeners(process.pid);
      if (assigned != null && listened.contains(assigned)) return assigned;
      if (listened.isNotEmpty) return listened.first;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return null;
  }

  int? _portFromLog() {
    for (final line in _log.reversed) {
      final port = parsePortFromText(line);
      if (port != null) return port;
    }
    return null;
  }

  void _startPolling() {
    _pollTimer?.cancel();
    // 脚本可能悄悄退出，也可能中途多开一个端口；每两秒对一次账。
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final process = _process;
      if (process == null || _exited) return;
      final listened = await _readListeners(process.pid);
      final port = _portFromLog() ?? (listened.isEmpty ? _snapshot.port : listened.first);
      final endpoints =
          _snapshot.endpoints.isEmpty && port != null
              ? await detectEndpoints(Uri.parse('http://127.0.0.1:$port'), routes: _routes, probe: _probe)
              : _snapshot.endpoints;
      _snapshot = _snapshot.copyWith(port: port, endpoints: endpoints);
      _emit();
    });
  }

  void _onLine(String line) {
    final text = line.trim();
    if (text.isEmpty) return;
    _log.add(text);
    if (_log.length > 200) _log.removeAt(0);
    _snapshot = _snapshot.copyWith(logTail: _tail());
    _emit();
  }

  void _onExit(int code) {
    _exited = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    _snapshot = _snapshot.copyWith(
      status: code == 0 ? ServiceStatus.stopped : ServiceStatus.failed,
      exitCode: code,
      logTail: _tail(),
    );
    _emit();
  }

  Future<void> stop() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill(ProcessSignal.sigterm);
      try {
        await process.exitCode.timeout(const Duration(seconds: 3));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
      }
    }
    _snapshot = _snapshot.copyWith(status: ServiceStatus.stopped);
    _emit();
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(_snapshot);
  }

  String _tail() => _log.length <= 6 ? _log.join('\n') : _log.sublist(_log.length - 6).join('\n');

  Future<void> dispose() async {
    await stop();
    await _changes.close();
  }
}

/// 从脚本输出里认端口：`http://127.0.0.1:8767/all.m3u`、`端口：8767`、`port=8767`、`listening on 8767`。
int? parsePortFromText(String text) {
  final url = RegExp(r'https?://(?:127\.0\.0\.1|localhost|0\.0\.0\.0|\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})')
      .firstMatch(text);
  if (url != null) return int.tryParse(url.group(1)!);
  final hostPort = RegExp(r'(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})')
      .firstMatch(text);
  if (hostPort != null) return int.tryParse(hostPort.group(1)!);
  final named = RegExp(r'(?:port|端口)\D{0,4}(\d{2,5})', caseSensitive: false).firstMatch(text);
  if (named != null) return int.tryParse(named.group(1)!);
  final listening = RegExp(r'listening\D{0,6}(\d{2,5})', caseSensitive: false).firstMatch(text);
  if (listening != null) return int.tryParse(listening.group(1)!);
  return null;
}

/// 解析「本进程监听了哪些端口」。Windows 用 netstat -ano，类 Unix 用 ss -ltnp。
List<int> parseListeningPorts(String output, int pid) {
  final result = <int>[];
  for (final line in output.split('\n')) {
    final lower = line.toLowerCase();
    if (!lower.contains('listen')) continue;
    final cells = line.trim().split(RegExp(r'\s+'));
    if (cells.isEmpty) continue;
    // netstat: 协议 本地地址:端口 外部地址 状态 pid；ss: State Recv-Q Send-Q 本地地址:端口 对端 进程...
    final hostPorts = cells.where((c) => c.contains(':')).toList();
    if (hostPorts.isEmpty) continue;
    final port = int.tryParse(hostPorts.first.split(':').last);
    if (port == null) continue;
    // netstat 的 pid 是最后一列纯数字；ss 把它写在 users:(("python",pid=1234,fd=3)) 里。
    if (cells.last == pid.toString() || RegExp('\\bpid=$pid\\b').hasMatch(line)) result.add(port);
  }
  return result;
}

Future<List<int>> readListeningPorts(int pid) async {
  try {
    if (Platform.isWindows) {
      final result = await Process.run('netstat', ['-ano', '-p', 'TCP']);
      return parseListeningPorts(_decode(result.stdout), pid);
    }
    final result = await Process.run('ss', ['-ltnp']);
    return parseListeningPorts(_decode(result.stdout), pid);
  } on Object {
    return const [];
  }
}

String _decode(Object? raw) {
  if (raw is String) return raw;
  if (raw is! List<int>) return '';
  // Windows 中文环境下脚本常按 GBK 输出，UTF-8 严格解码失败时退回系统代码页。
  try {
    return utf8.decode(raw);
  } on FormatException {
    return systemEncoding.decode(raw);
  }
}

/// 脚本读不出来时只当没有静态路由，不能因此不让服务跑。
Future<List<String>> readScriptRoutes(String path) async {
  try {
    return detectRoutesFromSource(await File(path).readAsString());
  } on Object {
    return const [];
  }
}

/// 静态扫脚本里写死的路径，省掉挨个试的开销。
List<String> detectRoutesFromSource(String source) {
  final patterns = <RegExp>[
    RegExp(r'''self\.path\s*(?:==|\.startswith\()\s*['"]([^'"]+)['"]'''),
    RegExp(r'''@(?:[A-Za-z_]+\.)?(?:route|get|post|api)\s*\(\s*['"]([^'"]+)['"]'''),
    RegExp(r'''case\s+['"](/[^'"]*)['"]'''),
    RegExp(r'''\$\w+\s*(?:==|===)\s*['"](/[^'"]*)['"]'''),
    RegExp(r'''['"](/[A-Za-z0-9_\-./]*\.(?:m3u|m3u8|xml|txt|json))['"]'''),
  ];
  final found = <String>{};
  for (final pattern in patterns) {
    for (final match in pattern.allMatches(source)) {
      final path = match.group(1);
      if (path == null || path.isEmpty) continue;
      found.add(path.startsWith('/') ? path : '/$path');
    }
  }
  return found.toList(growable: false);
}

/// 脚本没写死路径时的常见入口，按 APTV 生态里最常见的写法兜底。
const defaultEndpointPaths = <String>['/all.m3u', '/index.m3u', '/get.php', '/epg.xml', '/'];

/// 探测接口：先试脚本里扫出来的路径，再试常见默认路径，只留真能出内容的。
Future<List<String>> detectEndpoints(
  Uri base, {
  List<String> routes = const [],
  EndpointProbe? probe,
}) async {
  final candidates = <String>[...routes, ...defaultEndpointPaths];
  final p = probe ?? defaultEndpointProbe;
  final working = <String>[];
  final fallback = <String>[];
  for (final candidate in candidates.toSet()) {
    final root = base.toString();
    final url = Uri.parse('${root.endsWith('/') ? root.substring(0, root.length - 1) : root}$candidate');
    final body = await p(url, timeout: const Duration(seconds: 6));
    if (body == null) continue;
    if (looksLikePlaylist(body)) {
      working.add(candidate);
    } else {
      fallback.add(candidate);
    }
  }
  return [...working, ...fallback];
}

bool looksLikePlaylist(String body) {
  final head = body.length > 400 ? body.substring(0, 400) : body;
  return head.contains('#EXTM3U') || head.contains('#EXTINF') || RegExp(r'<tv[\s>]').hasMatch(head);
}

Future<String?> defaultEndpointProbe(Uri url, {Duration timeout = const Duration(seconds: 6)}) async {
  try {
    final client = HttpClient()..connectionTimeout = timeout;
    // UA 沿用播放器的全局设置习惯：不少脚本按 UA 判断客户端。
    client.userAgent = 'okHttp/Mod-1.5.0.0';
    final request = await client.getUrl(url);
    final response = await request.close().timeout(timeout);
    if (response.statusCode != 200) {
      client.close(force: true);
      return null;
    }
    // 容错解码：脚本服务用 GBK 输出时严格 UTF-8 会抛 Missing extension byte，
    // 探测只看 `#EXTM3U` 这类 ASCII 标记，坏字节替换成 U+FFFD 不影响判断。
    final body = await response
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .timeout(timeout);
    client.close(force: true);
    return body;
  } on Object {
    return null;
  }
}

Future<Process> _startProcess(String executable, List<String> arguments) =>
    Process.start(executable, arguments, mode: ProcessStartMode.normal);

/// 本机局域网 IPv4：取第一个非回环单播地址，没有局域网就返回 null。
Future<String?> readLanAddress() async {
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (address.isLoopback) continue;
        return address.address;
      }
    }
  } on Object {
    // 网络枚举失败当作没有局域网。
  }
  return null;
}

/// 绑 0 端口让系统分配，拿到后立刻释放，交给内置 server 复用。
Future<int> pickFreePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}
