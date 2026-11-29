/// 本地文件订阅：纯文本列表直接读，`.py` / `.php` 交给本机解释器执行后取 stdout。
///
/// 只在桌面端成立（Android 没有可用的 Python/PHP 运行时），所以调用方要先判平台。
/// 执行的是用户自己填的脚本，属于任意代码执行，入口必须留在显式添加/确认之后。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum ScriptKind { playlistText, python, php }

class ScriptException implements Exception {
  ScriptException(this.message, {this.exitCode, this.details});

  final String message;
  final int? exitCode;
  final String? details;

  @override
  String toString() {
    final tail = details == null || details!.trim().isEmpty ? '' : '\n${details!.trim()}';
    return exitCode == null ? 'ScriptException: $message$tail' : 'ScriptException: $message（退出码 $exitCode）$tail';
  }
}

class ScriptResult {
  const ScriptResult(this.exitCode, this.stdout, this.stderr);

  final int exitCode;
  final String stdout;
  final String stderr;
}

/// 抽出来是为了能在测试里替换成假进程，不需要真的装 Python/PHP。
typedef ProcessRunner = Future<ScriptResult> Function(String executable, List<String> arguments);

class ScriptSource {
  ScriptSource({ProcessRunner? runner, ProcessResolver? resolver, this.timeout = const Duration(seconds: 30)})
      : _runner = runner ?? runProcess,
        _resolver = resolver ?? findInterpreter;

  final ProcessRunner _runner;
  final ProcessResolver _resolver;
  final Duration timeout;

  /// 读取 [fileUri]（必须是 `file:` 方案）并返回播放列表原文。
  Future<String> read(Uri fileUri) async {
    if (!fileUri.isScheme('file')) {
      throw ScriptException('本地订阅地址要用 file: 方案：$fileUri');
    }
    final path = fileUri.toFilePath();
    final file = File(path);
    if (!file.existsSync()) {
      throw ScriptException('找不到文件：$path');
    }
    final kind = kindOf(path);
    if (kind == ScriptKind.playlistText) {
      return _decode(await file.readAsBytes());
    }
    final interpreter = _resolver(kind);
    final name = kind == ScriptKind.python ? 'Python' : 'PHP';
    if (interpreter == null) {
      throw ScriptException('本机没有可用的 $name 解释器，无法执行 $path');
    }
    final ScriptResult result;
    try {
      result = await _runner(interpreter, [path]).timeout(timeout);
    } on TimeoutException {
      throw ScriptException(await _timeoutMessage(kind, path));
    }
    if (result.exitCode != 0) {
      throw ScriptException('$name 脚本执行失败：$path', exitCode: result.exitCode, details: result.stderr);
    }
    if (result.stdout.trim().isEmpty) {
      throw ScriptException('$name 脚本没有输出：$path', details: result.stderr);
    }
    return result.stdout;
  }

  /// 超时不等于「跑得慢」：常驻服务型的脚本永远不会退出，照直说并给出路。
  Future<String> _timeoutMessage(ScriptKind kind, String path) async {
    final name = kind == ScriptKind.python ? 'Python' : 'PHP';
    final prefix = '$name 脚本跑了 ${timeout.inSeconds} 秒还没退出';
    if (await looksLikeServiceScript(path)) {
      return '$prefix：${_leaf(path)} 自己起了一个 HTTP 服务，不会跑完。'
          '请把它登记到「本机脚本服务」里启动，再订阅它监听地址上的播放列表，别当一次性脚本执行。';
    }
    return '$prefix，已中止：$path';
  }

  static String _leaf(String path) {
    final index = path.lastIndexOf(RegExp(r'[\\/]'));
    return index < 0 ? path : path.substring(index + 1);
  }

  /// 读脚本文本判断它是不是一常驻 HTTP 服务（只读文件，不执行）。
  static Future<bool> looksLikeServiceScript(String path) async {
    final kind = kindOf(path);
    if (kind == ScriptKind.playlistText) return false;
    try {
      return looksLikeHttpServer(await peekText(path));
    } on Object {
      return false;
    }
  }

  /// 取脚本前若干 KB 的文本；判断服务特征用不到整个文件，也防止误读大文件。
  static Future<String> peekText(String path, {int limit = 64 * 1024}) async {
    final bytes = await File(path).openRead(0, limit).fold<List<int>>([], (all, chunk) => all..addAll(chunk));
    return _decode(bytes);
  }

  static ScriptKind kindOf(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.py')) return ScriptKind.python;
    if (lower.endsWith('.php')) return ScriptKind.php;
    return ScriptKind.playlistText;
  }

  /// Windows 中文环境下脚本常按 GBK 输出，UTF-8 严格解码失败时退回系统代码页。
  static String _decode(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return systemEncoding.decode(bytes);
    }
  }
}

typedef ProcessResolver = String? Function(ScriptKind kind);

/// 常驻 HTTP 服务的代码特征：命中任意一条，就说明这个脚本会一直监听而不是跑完退出。
///
/// 只认「起服务」这一类硬特征（Python 的 `serve_forever`、PHP 的 `stream_socket_server`
/// 等），不认 `port` 这种到处都有的词，免得把普通生成列表的脚本误判成服务。
const httpServerHints = <String>[
  'serve_forever',
  'http.server',
  'socketserver',
  'basehttprequesthandler',
  'simplehttpserver',
  'stream_socket_server',
  'socket_create_listen',
  'socket_listen',
  'swoole_http_server',
  'react/http',
  // 比较前文本会转小写，所以这里一律写小写形式（`php -S` 要写成 `php -s`）。
  'php -s',
  'app.run(',
  'uvicorn.run',
  'run_app(',
  'listenandserve',
];

bool looksLikeHttpServer(String scriptText) {
  final lower = scriptText.toLowerCase();
  return httpServerHints.any(lower.contains);
}

Future<ScriptResult> runProcess(String executable, List<String> arguments) async {
  final result = await Process.run(executable, arguments, stdoutEncoding: null, stderrEncoding: null);
  return ScriptResult(
    result.exitCode,
    ScriptSource._decode(result.stdout as List<int>),
    utf8.decode(result.stderr as List<int>, allowMalformed: true),
  );
}

/// 找解释器：先查 PATH，再查 winget 装的 PHP（它的目录不在 PATH 上）。
String? findInterpreter(ScriptKind kind) {
  final candidates = <String>[];
  if (kind == ScriptKind.python) {
    candidates.addAll(['python', 'python3']);
  } else {
    candidates.add('php');
  }
  for (final name in candidates) {
    final found = _which(name);
    if (found != null) return found;
  }
  if (kind == ScriptKind.php) return _findWingetPhp();
  return null;
}

String? _which(String name) {
  final variable = Platform.environment['PATH'];
  if (variable == null || variable.isEmpty) return null;
  final extensions = Platform.isWindows ? ['.exe', '.cmd', '.bat'] : [''];
  for (final dir in variable.split(Platform.isWindows ? ';' : ':')) {
    if (dir.isEmpty) continue;
    for (final extension in extensions) {
      final candidate = File('$dir${Platform.pathSeparator}$name$extension');
      if (candidate.existsSync()) return candidate.path;
    }
  }
  return null;
}

/// winget 的 PHP 装在带版本号的每用户目录里，且不进 Git Bash 的 PATH，只能 glob 出来。
String? _findWingetPhp() {
  final localAppData = Platform.environment['LOCALAPPDATA'];
  if (localAppData == null || localAppData.isEmpty) return null;
  final root = Directory('$localAppData${Platform.pathSeparator}Microsoft${Platform.pathSeparator}WinGet${Platform.pathSeparator}Packages');
  if (!root.existsSync()) return null;
  for (final entry in root.listSync()) {
    if (entry is! Directory) continue;
    final name = entry.path.split(Platform.pathSeparator).last;
    if (!name.startsWith('PHP.PHP')) continue;
    final exe = File('${entry.path}${Platform.pathSeparator}php.exe');
    if (exe.existsSync()) return exe.path;
  }
  return null;
}
