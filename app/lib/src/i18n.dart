import 'dart:ui' show PlatformDispatcher;


/// 支持的应用界面语言：`''` 表示跟随系统，其余为 ISO 639-1 语言代码。
const supportedAppLocales = ['zh', 'en', 'ja', 'ko'];

class AppStrings {
  const AppStrings._(this.lang);

  final String lang;

  static AppStrings fromCode(String code) {
    final normalized = code.trim().toLowerCase();
    if (supportedAppLocales.contains(normalized)) {
      return AppStrings._(normalized);
    }
    final sys = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return AppStrings._(
      supportedAppLocales.contains(sys) ? sys : 'zh',
    );
  }

  String tr({
    required String zh,
    required String en,
    required String ja,
    required String ko,
  }) =>
      switch (lang) {
        'en' => en,
        'ja' => ja,
        'ko' => ko,
        _ => zh,
      };

  String get navHome => tr(zh: '首页', en: 'Home', ja: 'ホーム', ko: '홈');
  String get navChannels => tr(zh: '频道', en: 'Channels', ja: 'チャンネル', ko: '채널');
  String get navOfficial => tr(zh: '央视频', en: 'CCTV', ja: 'CCTV', ko: 'CCTV');
  String get navGuide => tr(zh: '节目单', en: 'Guide', ja: '番組表', ko: '편성표');
  String get navSources => tr(zh: '源', en: 'Sources', ja: 'ソース', ko: '소스');
  String get navSettings => tr(zh: '设置', en: 'Settings', ja: '設定', ko: '설정');
  String get sectionBrowse => tr(zh: '浏览', en: 'Browse', ja: '閲覧', ko: '탐색');
  String get sectionConnect => tr(zh: '接入', en: 'Connect', ja: '接続', ko: '연결');
  String get brandSubtitle => tr(
      zh: '高清直播 · 订阅 · 节目单',
      en: 'Live TV · Sources · EPG',
      ja: 'ライブTV · ソース · 番組表',
      ko: '라이브 TV · 소스 · 편성표');

  String get languageLabel =>
      tr(zh: '界面语言', en: 'Language', ja: '言語', ko: '언어');
  String get langSystem =>
      tr(zh: '跟随系统', en: 'System', ja: 'システム', ko: '시스템 설정');
}
