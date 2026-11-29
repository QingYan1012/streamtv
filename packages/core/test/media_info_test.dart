import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  group('libmpv 属性归一化', () {
    test('码率：数字、带单位串、占位符都认', () {
      expect(parseBitrate('8388608'), 8388608);
      expect(parseBitrate(8400000), 8400000);
      expect(parseBitrate('8400000 bit/s'), 8400000);
      expect(parseBitrate('-'), isNull);
      expect(parseBitrate(''), isNull);
      expect(parseBitrate(null), isNull);
      expect(parseBitrate('0'), isNull);
      expect(parseBitrate('abc'), isNull);
    });

    test('编码名：只取斜杠前那段并换成可读写法', () {
      expect(parseCodecName('h264/avc1.640028'), 'H.264');
      expect(parseCodecName('hevc/hvc1'), 'HEVC');
      expect(parseCodecName('mp4a/mp4a-latm'), 'AAC');
      expect(parseCodecName('eac3'), 'E-AC-3');
      expect(parseCodecName('dvb_teletext'), 'DVB_TELETEXT');
      expect(parseCodecName('H264 ((NULL))'), 'H.264');
      expect(parseCodecName('AAC ((NULL))'), 'AAC');
      expect(parseCodecName('H264 (High)'), 'H.264');
      expect(parseCodecName('-'), isNull);
      expect(parseCodecName(null), isNull);
    });

    test('码率文本：Mbps / kbps / 缺数据显示破折号', () {
      expect(formatBitrate(8400000), '8.4 Mbps');
      expect(formatBitrate(12500000), '13 Mbps');
      expect(formatBitrate(128000), '128 kbps');
      expect(formatBitrate(0), '—');
    });
  });

  group('界面文案', () {
    test('列表摘要按缺项跳过', () {
      const full = MediaInfo(width: 1920, height: 1080, videoCodec: 'H.264', videoBitrate: 8400000);
      expect(full.summary, '1920×1080 · H.264 · 8.4 Mbps');
      expect(const MediaInfo(height: 1080).summary, '—');
      expect(const MediaInfo(width: 1920, height: 1080).summary, '1920×1080');
      expect(const MediaInfo().summary, '—');
      expect(const MediaInfo().isEmpty, isTrue);
    });

    test('播放页胶囊：分辨率/视频/音频/码率各一枚，缺的不占位', () {
      expect(
        const MediaInfo(
                width: 3840,
                height: 2160,
                videoCodec: 'HEVC',
                audioCodec: 'aac',
                videoBitrate: 15500000)
            .chips,
        ['3840×2160', 'HEVC', 'aac', '16 Mbps'],
      );
      expect(const MediaInfo(audioCodec: 'mp2', streamBitrate: 4200000).chips,
          ['mp2', '4.2 Mbps']);
      expect(const MediaInfo().chips, isEmpty);
    });

    test('只有整体码率时摘要顶上去，两者都有时优先视频码率', () {
      expect(const MediaInfo(videoCodec: 'H.264', streamBitrate: 4200000).summary, 'H.264 · 4.2 Mbps');
      expect(
        const MediaInfo(videoCodec: 'H.264', videoBitrate: 8400000, streamBitrate: 9000000).summary,
        'H.264 · 8.4 Mbps',
      );
      expect(const MediaInfo(streamBitrate: 9000000).isEmpty, isFalse);
    });

    test('播放页详情缺项不显示空标签', () {
      const info = MediaInfo(
        width: 1280,
        height: 720,
        videoCodec: 'HEVC',
        audioCodec: 'AAC',
        audioBitrate: 256000,
        sampleRate: 48000,
        channels: 2,
      );
      expect(info.details, [
        '分辨率 1280×720',
        '视频 HEVC',
        '音频 AAC 256 kbps',
        '采样 48kHz · 2 声道',
      ]);
    });

    test('合并：新探测覆盖同名项，没探到的保留旧值', () {
      const base = MediaInfo(width: 1920, height: 1080, videoCodec: 'H.264');
      const probe = MediaInfo(height: 720, videoBitrate: 6000000, audioCodec: 'AAC');
      final merged = base.merge(probe);
      expect(merged.height, 720);
      expect(merged.width, 1920);
      expect(merged.videoCodec, 'H.264');
      expect(merged.videoBitrate, 6000000);
      expect(merged.audioCodec, 'AAC');
      expect(base.merge(const MediaInfo()).videoCodec, 'H.264');
      expect(base.merge(null).videoCodec, 'H.264');
    });
  });
}
