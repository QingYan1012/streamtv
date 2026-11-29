// 界面取证用：往 STREAMTV_DATA_DIR 指的那个库里塞一条订阅源和三个频道，
// 频道地址指向 tool/ui_demo_server.py 起的假直播服务。
// 这样截到的频道页就是「有源、有台标位、有预览探出来的分辨率/编码/码率」的真实形态，
// 不用碰用户自己那份订阅数据。
//
// 运行：STREAMTV_DATA_DIR=<临时目录> DEMO_PORT=18765 dart run tool/ui_demo_seed.dart
import 'dart:io';

import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv_core/streamtv_core.dart';

Future<void> main() async {
  final dir = (Platform.environment['STREAMTV_DATA_DIR'] ?? '').trim();
  if (dir.isEmpty) {
    stderr.writeln('先设 STREAMTV_DATA_DIR，指向一个用来取证的空目录');
    exit(1);
  }
  final port = (Platform.environment['DEMO_PORT'] ?? '18765').trim();
  final db = await AppDatabase.open('$dir${Platform.pathSeparator}streamtv.db');
  final source =
      await db.addSource(Uri.parse('http://127.0.0.1:$port/all.m3u'), title: '取证源');
  final channels = <StreamChannel>[
    for (final item in const [('取证一台', '取证'), ('取证二台', '取证'), ('取证三台', '直播')].indexed)
      StreamChannel(
        name: item.$2.$1,
        group: item.$2.$2,
        url: Uri.parse('http://127.0.0.1:$port/live.ts?ch=${item.$1 + 1}'),
      ),
  ];
  await db.replaceChannels(source.id, channels);
  stdout.writeln('已写入 ${channels.length} 个频道 → $dir');
  db.close();
}
