import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/system/startup.dart';

void main() {
  group('开机自启', () {
    test('XDG 桌面项把带空格的路径整条引起来', () {
      final text = StartupService.desktopEntry(
          r'C:\Program Files\StreamTV\streamtv.exe');
      expect(text, startsWith('[Desktop Entry]\nType=Application\n'));
      expect(
          text, contains('Exec="C:\\Program Files\\StreamTV\\streamtv.exe"\n'));
      expect(text, endsWith('X-GNOME-Autostart-enabled=true\n'));
    });

    test('注册表值名与桌面项名用同一个应用名', () {
      expect(StartupService.appName, 'StreamTV');
    });
  });
}
