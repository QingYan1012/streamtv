import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

part 'i18n_data.dart';

/// 支持的应用界面语言：`''` 表示跟随系统，其余为 ISO 639-1 语言代码。
const supportedAppLocales = ['zh', 'en', 'ja', 'ko'];

class AppStrings {
  const AppStrings._(this.lang);

  final String lang;

  /// 最近一次激活的语言实例，供无 BuildContext 处（如格式化器、状态层）读取。
  static AppStrings current = const AppStrings._('zh');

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

  static AppStrings of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<AppStringsScope>();
    return scope?.strings ?? current;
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

  /// 按中文原文查找多语言译文，可选 `{key}` 占位符替换。
  String t(String zh, [Map<String, Object?> args = const {}]) {
    var out = zh;
    if (lang != 'zh') {
      final entry = _translations[zh];
      if (entry != null) {
        out = switch (lang) {
          'en' => entry.en,
          'ja' => entry.ja,
          'ko' => entry.ko,
          _ => zh,
        };
      }
    }
    if (args.isNotEmpty) {
      args.forEach((key, value) {
        out = out.replaceAll('{$key}', '${value ?? ''}');
      });
    }
    return out;
  }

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

class AppStringsScope extends InheritedWidget {
  const AppStringsScope({
    super.key,
    required this.strings,
    required super.child,
  });

  final AppStrings strings;

  @override
  bool updateShouldNotify(AppStringsScope oldWidget) =>
      oldWidget.strings.lang != strings.lang;
}

extension AppStringsContext on BuildContext {
  AppStrings get s => AppStrings.of(this);
  String t(String zh, [Map<String, Object?> args = const {}]) =>
      AppStrings.of(this).t(zh, args);
}
