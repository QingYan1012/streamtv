// 取证用小工具：读/写 meta 表里的一个键，好把界面切到指定配色或密度再拍图。
// 界面上这些开关本来就有，这里只是绕过点击，直接改库，不新增任何产品行为。
//
//   dart run tool/db_meta.dart <db路径> list
//   dart run tool/db_meta.dart <db路径> set theme_mode light
//   dart run tool/db_meta.dart <db路径> del theme_mode
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

void main(List<String> args) {
  if (args.length < 2) {
    throw ArgumentError('用法：<db路径> list|get|set|del [键] [值]');
  }
  final db = sqlite3.open(args[0]);
  try {
    switch (args[1]) {
      case 'list':
        for (final row
            in db.select('SELECT key, value FROM meta ORDER BY key')) {
          stdout.writeln('${row['key']}=${row['value']}');
        }
      case 'get':
        final rows =
            db.select('SELECT value FROM meta WHERE key = ?;', [args[2]]);
        stdout.writeln(rows.isEmpty ? '<无>' : rows.first['value']);
      case 'set':
        db.execute(
          'INSERT INTO meta(key, value) VALUES(?, ?) '
          'ON CONFLICT(key) DO UPDATE SET value = excluded.value;',
          [args[2], args[3]],
        );
        stdout.writeln('set ${args[2]}=${args[3]}');
      case 'del':
        db.execute('DELETE FROM meta WHERE key = ?;', [args[2]]);
        stdout.writeln('deleted ${args[2]}');
      default:
        throw ArgumentError('认不出动作：${args[1]}');
    }
  } finally {
    db.dispose();
  }
}
