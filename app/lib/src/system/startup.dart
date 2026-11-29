// 开机自启。Windows 写 HKCU 的 Run 键，Linux 写 XDG autostart 的桌面项。
//
// 不引第三方插件：这两处本来就是「一个键 / 一个文件」的事，插件反而要把可执行文件路径
// 交给别人的拼接逻辑。参数一律走 `Process.run` 的列表形式，不经 shell，
// 路径里有空格、括号或 `&` 也只会被当成一个参数，不会被解释成命令。
import 'dart:io';

class StartupService {
  /// 注册表值名与桌面项名，用户在任务管理器和自启动面板里看到的就是它。
  static const appName = 'StreamTV';

  /// 手机系统不给应用「登录时启动」的登记处，这项只在 Windows 与 Linux 上出现。
  static bool get isSupported => Platform.isWindows || Platform.isLinux;

  static const _runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';

  static String get _executable => Platform.resolvedExecutable;

  /// 读真实状态，不缓存：用户可能在任务管理器的「启动」页里自己关掉，
  /// 应用记的那份就会和系统里的对不上。
  static Future<bool> isEnabled({String? valueName}) async {
    final name = valueName ?? appName;
    if (Platform.isWindows) {
      final result = await Process.run('reg', ['query', _runKey, '/v', name]);
      return result.exitCode == 0;
    }
    if (Platform.isLinux) return await _desktopFile(name).exists();
    return false;
  }

  /// 打开或关闭；成功返回 null，失败返回一句能直接摆给用户看的原因。
  static Future<String?> setEnabled(bool value, {String? valueName}) async {
    final name = valueName ?? appName;
    try {
      if (Platform.isWindows) {
        final args = value
            ? [
                'add',
                _runKey,
                '/v',
                name,
                '/t',
                'REG_SZ',
                '/d',
                '"$_executable"',
                '/f'
              ]
            : ['delete', _runKey, '/v', name, '/f'];
        final result = await Process.run('reg', args);
        // 键本来就不在时 delete 会报「找不到」，那正是我们要的终态。
        if (result.exitCode != 0 && value) {
          return '写入注册表失败（退出码 ${result.exitCode}）：'
              '${_oneLine(result.stdout)}${_oneLine(result.stderr)} '
              '· 键：$_runKey';
        }
        return null;
      }
      if (Platform.isLinux) {
        final file = _desktopFile(name);
        if (value) {
          await file.parent.create(recursive: true);
          await file.writeAsString(desktopEntry(_executable));
        } else if (await file.exists()) {
          await file.delete();
        }
        return null;
      }
      return '这个系统没有开机自启的登记处，改由桌面环境的自启动工具设置';
    } on Object catch (error) {
      return '开机自启设置失败：$error';
    }
  }

  /// XDG autostart 文件内容。拆成纯函数是为了能在不带插件的测试里逐字校验。
  static String desktopEntry(String executable) => '[Desktop Entry]\n'
      'Type=Application\n'
      'Name=$appName\n'
      'Exec="$executable"\n'
      'Terminal=false\n'
      'X-GNOME-Autostart-enabled=true\n';

  static File _desktopFile(String name) {
    final config =
        (Platform.environment['XDG_CONFIG_HOME'] ?? '').trim().isEmpty
            ? '${Platform.environment['HOME'] ?? '.'}/.config'
            : Platform.environment['XDG_CONFIG_HOME']!.trim();
    return File('$config/autostart/$name.desktop');
  }

  static String _oneLine(Object? value) =>
      value.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
