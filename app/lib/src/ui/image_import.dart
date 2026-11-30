/// 图片导入：先试二维码，解不出来再交给桌面端文字识别。
library;

import 'package:file_picker/file_picker.dart';

import '../i18n.dart';
import '../import/config_import.dart';
import '../import/ocr_windows.dart';

class ImageImport {
  const ImageImport(
      {required this.parsed, required this.via, required this.rawText});

  final ParsedConfig parsed;

  /// 识别途径，用于提示文案：`二维码` 或 `文字识别`。
  final String via;
  final String rawText;
}

class ImageImportException implements Exception {
  ImageImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

Future<PlatformFile?> pickConfigImage() async {
  final files = await FilePicker.pickFiles(
      dialogTitle: AppStrings.current.t('选择含订阅信息的图片'),
      type: FileType.image);
  return files.isEmpty ? null : files.first;
}

Future<PlatformFile?> pickSubscriptionFile() async {
  final files = await FilePicker.pickFiles(
    dialogTitle: AppStrings.current.t('选择列表或脚本文件'),
    type: FileType.custom,
    allowedExtensions: const ['m3u', 'm3u8', 'txt', 'py', 'php'],
  );
  return files.isEmpty ? null : files.first;
}

/// 识别一张图片：二维码优先，解不出来时走系统文字识别（仅桌面端可用）。
/// [imagePath] 只有本地图才有，文字识别要靠它喂给系统 OCR。
Future<ImageImport> recognizeConfigImage(PlatformFile file) async {
  final s = AppStrings.current;
  final bytes = await file.readAsBytes();
  final qr = decodeQrText(bytes);
  if (qr != null) {
    final parsed = parseConfigText(qr);
    if (!parsed.isEmpty) {
      return ImageImport(parsed: parsed, via: s.t('二维码'), rawText: qr);
    }
    throw ImageImportException(
        s.t('二维码读到的内容里没有地址或请求头：\n{text}', {'text': qr}));
  }
  if (!WindowsOcr.isAvailable) {
    throw ImageImportException(
        s.t('图里没有二维码。手机上不能识别图片文字，请在电脑端重试，或直接把地址粘贴进来。'));
  }
  final path = file.path;
  if (path == null) {
    throw ImageImportException(s.t('这张图片没有本地路径，无法交给系统文字识别。'));
  }
  final text = await WindowsOcr().recognize(path);
  final parsed = parseConfigText(text);
  if (parsed.isEmpty) {
    throw ImageImportException(
        s.t('文字识别没找到地址或请求头，识别到的原文：\n{text}', {'text': text}));
  }
  return ImageImport(parsed: parsed, via: s.t('文字识别'), rawText: text);
}
