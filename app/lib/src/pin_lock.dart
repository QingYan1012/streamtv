/// 应用锁的 PIN 只以「盐 + SHA-256」落库，数据库被拷走也反不出原数字。
///
/// 这里只管算法，不碰界面与存储；页面拿 [verify] 判断，状态层负责把盐与摘要写进设置。
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

class PinLock {
  const PinLock._();

  static final _digits = RegExp(r'^\d{4,6}$');

  /// 4–6 位数字：电视遥控器与手机数字键盘都能输完，又不至于一猜就中。
  static bool isValid(String value) => _digits.hasMatch(value);

  static String newSalt() {
    final random = Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => random.nextInt(256)));
  }

  static String digest(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static bool verify(String pin, String? salt, String? hash) {
    if (salt == null || hash == null || salt.isEmpty || hash.isEmpty) {
      return false;
    }
    return digest(pin, salt) == hash;
  }
}
