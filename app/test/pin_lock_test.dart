import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/pin_lock.dart';

void main() {
  group('PIN 摘要', () {
    test('4–6 位数字才算合法，字母与过短过长都拒绝', () {
      expect(PinLock.isValid('1234'), isTrue);
      expect(PinLock.isValid('123456'), isTrue);
      expect(PinLock.isValid('123'), isFalse);
      expect(PinLock.isValid('1234567'), isFalse);
      expect(PinLock.isValid('12a4'), isFalse);
      expect(PinLock.isValid(' 1234'), isFalse);
      expect(PinLock.isValid(''), isFalse);
    });

    test('同一 PIN 配同一盐得到同一摘要，换盐就变', () {
      final salt = PinLock.newSalt();
      final digest = PinLock.digest('1234', salt);
      expect(PinLock.digest('1234', salt), digest);
      expect(PinLock.digest('1235', salt), isNot(digest));
      expect(PinLock.digest('1234', PinLock.newSalt()), isNot(digest));
    });

    test('摘要里不含明文 PIN', () {
      final salt = PinLock.newSalt();
      final digest = PinLock.digest('2580', salt);
      expect(digest.contains('2580'), isFalse);
      expect(digest, hasLength(64));
    });

    test('验证只认原 PIN；空盐或空摘要一律不通过', () {
      final salt = PinLock.newSalt();
      final hash = PinLock.digest('4321', salt);
      expect(PinLock.verify('4321', salt, hash), isTrue);
      expect(PinLock.verify('1234', salt, hash), isFalse);
      expect(PinLock.verify('4321', '', hash), isFalse);
      expect(PinLock.verify('4321', salt, ''), isFalse);
      expect(PinLock.verify('4321', null, hash), isFalse);
    });
  });
}
