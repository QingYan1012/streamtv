// 本地文件扫描与分类的回归测试。
// 分类只认目录名/文件名线索，测试把每条线索与「认不出就归其他」都钉住。
import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  group('分类', () {
    test('目录名线索优先，中文英文都认', () {
      expect(classifyVideo(r'D:\动漫\鬼灭之刃 01.mp4'), VideoCategory.anime);
      expect(classifyVideo(r'D:\Videos\Anime\One Piece 1001.mkv'),
          VideoCategory.anime);
      expect(classifyVideo(r'D:\纪录片\河西走廊\E01.mp4'),
          VideoCategory.documentary);
      expect(classifyVideo(r'D:\movie\Inception.2010.1080p.mkv'),
          VideoCategory.movie);
      expect(classifyVideo(r'D:\体育\英超\集锦.mp4'), VideoCategory.sports);
      expect(classifyVideo(r'D:\音乐\MV\青花瓷.mp4'), VideoCategory.music);
    });

    test('文件名里的集数标记算电视剧', () {
      expect(classifyVideo(r'D:\视频\破地救兵.S01E07.1080p.mkv'),
          VideoCategory.series);
      expect(classifyVideo(r'D:\视频\人世间 第23集.mp4'), VideoCategory.series);
      expect(classifyVideo(r'D:\视频\The.Expanse.07of10.mp4'),
          VideoCategory.series);
    });

    test('mv 只在整段目录名上算音乐，后缀里带这三个字母不算', () {
      // 反向验证：RMVB 的文件名带 mv，不能被认成音乐。
      expect(isVideoFile(r'D:\a\大片.rmvb'), isTrue);
      expect(classifyVideo(r'D:\下载\老片.rmvb'), VideoCategory.other);
      expect(classifyVideo(r'D:\MV\现场.mp4'), VideoCategory.music);
    });

    test('纪录片排在体育前，动漫排在剧集前', () {
      expect(classifyVideo(r'D:\体育纪录片\F1.S02E01.mkv'),
          VideoCategory.documentary);
      expect(classifyVideo(r'D:\动漫\进击的巨人 S04E01.mp4'), VideoCategory.anime);
    });

    test('认不出来归其他，不硬猜电影', () {
      expect(classifyVideo(r'D:\下载\录音转成视频.mp4'), VideoCategory.other);
      expect(classifyVideo('movie.mkv'), VideoCategory.other);
    });

    test('后缀判断：大小写、无后缀、点开头都不算视频', () {
      expect(isVideoFile(r'D:\a\B.MP4'), isTrue);
      expect(isVideoFile(r'D:\a\notes.txt'), isFalse);
      expect(isVideoFile(r'D:\a\.mp4'), isFalse); // 没有名字，只有后缀
      expect(isVideoFile(r'D:\a\video.tar.gz'), isFalse);
      // 目录名带点、文件本身没后缀。
      expect(isVideoFile(r'D:\a.b\c'), isFalse);
    });
  });

  group('时长文本', () {
    test('一小时以上带小时，不足一小时只有分秒', () {
      expect(
          const LocalProbe(durationSeconds: 5025).durationText, '1:23:45');
      expect(const LocalProbe(durationSeconds: 75).durationText, '01:15');
      expect(const LocalProbe().durationText, isNull);
    });
  });

  group('ffprobe 解析', () {
    test('读出容器、时长与视频分辨率', () {
      const json = '''
{"format":{"format_name":"matroska,webm","duration":"31.090000"},
 "streams":[
  {"codec_type":"audio","codec_name":"aac","duration":"31.024000"},
  {"codec_type":"video","codec_name":"h264","width":1920,"height":1080}]}''';
      final probe = parseFfprobeJson(json)!;
      expect(probe.format, 'matroska,webm');
      expect(probe.durationSeconds, closeTo(31.09, 0.001));
      expect(probe.width, 1920);
      expect(probe.height, 1080);
      expect(probe.videoCodec, 'h264');
      expect(probe.audioCodec, 'aac');
    });

    test('封面图流不算分辨率', () {
      const json = '''
{"format":{"format_name":"mp3","duration":"200.5"},
 "streams":[
  {"codec_type":"video","codec_name":"mjpeg","width":300,"height":300,"attached_pic":"1"},
  {"codec_type":"audio","codec_name":"mp3"}]}''';
      // 专辑封面也是 video 流，靠 attached_pic 认出来，不然会读成 300×300。
      final probe = parseFfprobeJson(json)!;
      expect(probe.width, isNull);
      expect(probe.videoCodec, isNull);
      expect(probe.durationSeconds, closeTo(200.5, 0.001));
      expect(probe.audioCodec, 'mp3');
    });

    test('只有音频流时用音频时长兜底', () {
      const json =
          '{"format":{},"streams":[{"codec_type":"audio","codec_name":"aac","duration":"61.2"}]}';
      final probe = parseFfprobeJson(json)!;
      expect(probe.durationSeconds, closeTo(61.2, 0.001));
      expect(probe.width, isNull);
    });

    test('坏输入返回 null，不抛', () {
      expect(parseFfprobeJson(''), isNull);
      expect(parseFfprobeJson('ffprobe: No such file'), isNull);
      expect(parseFfprobeJson('[1,2]'), isNull);
      expect(parseFfprobeJson('{"format":{}}'), isNull);
    });
  });

  group('扫描', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('streamtv_scan');
    });

    tearDown(() async {
      if (root.existsSync()) await root.delete(recursive: true);
    });

    Future<void> _write(String relative, {int bytes = 8, bool empty = false})
        async {
      final file = File('${root.path}\\$relative');
      await file.create(recursive: true);
      await file.writeAsBytes(List<int>.filled(empty ? 0 : bytes, 0),
          flush: true);
    }

    test('收视频、跳过噪音、递归多层', () async {
      await _write(r'电影\大卖.mp4');
      await _write(r'剧集\某剧 S01E01.mkv');
      await _write(r'notes.txt');
      await _write(r'Thumbs.db');
      await _write(r'空文件.mp4', empty: true);
      await _write(r'.cache\hidden.mp4');
      await _write(r'深层\a\b\c.mp4');

      final result = await scanVideoFiles([root.path]);
      final names = result.files.map((f) => f.name).toList();
      expect(names, containsAll(<String>['大卖.mp4', '某剧 S01E01.mkv', 'c.mp4']));
      expect(names, isNot(contains('notes.txt')));
      expect(names, isNot(contains('hidden.mp4')));
      expect(names, isNot(contains('空文件.mp4')));
      expect(names, isNot(contains('Thumbs.db')));
      expect(result.files.every((f) => isVideoFile(f.path)), isTrue);
      expect(result.notices, isEmpty);
      expect(result.truncated, isFalse);
      expect(
          result.files
              .firstWhere((f) => f.name == '某剧 S01E01.mkv')
              .category,
          VideoCategory.series);
    });

    test('maxFiles 截断会说明，maxDepth 越深的目录只留提示', () async {
      await _write(r'a1.mp4');
      await _write(r'a2.mp4');
      await _write(r'a3.mp4');
      final limited = await scanVideoFiles([root.path], maxFiles: 2);
      expect(limited.files.length, 2);
      expect(limited.truncated, isTrue);

      await _write(r'x\y\z\w\deep.mp4');
      final shallow = await scanVideoFiles([root.path], maxDepth: 1);
      expect(shallow.notices.any((n) => n.contains('最大层级')), isTrue);
    });

    test('根目录不存在只留说明，不抛异常', () async {
      final missing =
          await scanVideoFiles(['${root.path}\\并不存在']);
      expect(missing.files, isEmpty);
      expect(missing.notices.single, contains('目录不存在或已断开'));
    });

    test('多个根目录重复给不产生重复条目', () async {
      await _write(r'重复.mp4');
      final result = await scanVideoFiles([root.path, root.path]);
      expect(result.files.length, 1);
    });
  });
}
