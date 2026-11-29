/// Windows 端文字识别：直接用系统自带的 Windows.Media.Ocr，不装任何额外依赖。
///
/// 走 PowerShell 宿主脚本是因为 WinRT 异步接口只能在带 WinRT 投影的宿主里等结果。
/// 结果用 UTF-8 文件回传，不依赖控制台代码页；脚本本身保持纯 ASCII，避免编码歧义。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class OcrException implements Exception {
  OcrException(this.message);

  final String message;

  @override
  String toString() => 'OcrException: $message';
}

class WindowsOcr {
  static bool get isAvailable => !kIsWeb && Platform.isWindows;

  /// 识别 [imagePath] 里的文字，返回按行拼接的文本。
  /// [scratchDir] 用来放临时脚本和结果文件，测试里传自己的目录可绕开插件通道。
  Future<String> recognize(String imagePath, {String? scratchDir}) async {
    final dir = scratchDir ?? (await getTemporaryDirectory()).path;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final script = File('$dir${Platform.pathSeparator}streamtv_ocr_$stamp.ps1');
    final output = File('$dir${Platform.pathSeparator}streamtv_ocr_$stamp.txt');
    // PowerShell 5.1 按 ANSI 读无 BOM 的脚本，中文错误提示会变乱码。
    await script.writeAsBytes(<int>[0xEF, 0xBB, 0xBF, ...utf8.encode(_script)]);
    try {
      final result = await Process.run('powershell.exe', <String>[
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        script.path,
        // 测试里传的是相对路径，混着 `/` 时 WinRT 取不到文件，先归一成系统分隔符。
        Uri.file(File(imagePath).absolute.path).toFilePath(),
        output.path,
      ]).timeout(const Duration(minutes: 2));
      if (!output.existsSync()) {
        final detail = (result.stderr as String).trim();
        throw OcrException(detail.isEmpty
            ? 'PowerShell 没有产出结果（退出码 ${result.exitCode}）'
            : detail);
      }
      final raw =
          utf8.decode(await output.readAsBytes()).replaceFirst('\uFEFF', '');
      if (!raw.startsWith('OCR_TEXT>>>')) {
        throw OcrException(
            '${raw.replaceFirst('ERR: ', '').trim()}（图片 ${File(imagePath).absolute.path}）');
      }
      return raw.substring('OCR_TEXT>>>'.length).trim();
    } on TimeoutException {
      throw OcrException('识别超时（2 分钟），换一张小一点的图试试');
    } finally {
      for (final file in <File>[script, output]) {
        try {
          file.deleteSync();
        } on FileSystemException {
          // 临时文件删不掉不影响结果。
        }
      }
    }
  }

  static const _script = r'''
param([string]$ImagePath, [string]$OutPath)
$ErrorActionPreference = 'Stop'
try {
  [void][Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]
  [void][Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]
  [void][Windows.Globalization.Language,Windows.Globalization,ContentType=WindowsRuntime]
  [void][Windows.Graphics.Imaging.BitmapDecoder,Windows.Graphics.Imaging,ContentType=WindowsRuntime]
  [void][Windows.Graphics.Imaging.SoftwareBitmap,Windows.Graphics.Imaging,ContentType=WindowsRuntime]
  [void][Windows.Media.Ocr.OcrResult,Windows.Media.Ocr,ContentType=WindowsRuntime]
  [void][Windows.Storage.Streams.IRandomAccessStream,Windows.Storage.Streams,ContentType=WindowsRuntime]
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
      $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
      $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  function Await($op, [type]$resultType) {
    $task = $asTaskGeneric.MakeGenericMethod($resultType).Invoke($null, @($op))
    [void]$task.Wait(-1)
    return $task.Result
  }
  $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage((New-Object Windows.Globalization.Language "zh-Hans-CN"))
  if ($null -eq $engine) { $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages() }
  if ($null -eq $engine) { $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage((New-Object Windows.Globalization.Language "en-US")) }
  if ($null -eq $engine) { "ERR: 系统里没有可用的文字识别语言包" | Set-Content $OutPath -Encoding UTF8; exit 0 }
  $file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($ImagePath)) ([Windows.Storage.StorageFile])
  $stream = Await ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
  $decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
  $bitmap = Await ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  $result = Await ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
  ("OCR_TEXT>>>" + $result.Text) | Set-Content $OutPath -Encoding UTF8
} catch {
  $ex = $_.Exception
  $parts = @($ex.Message)
  if ($ex -is [System.AggregateException]) {
    foreach ($inner in $ex.Flatten().InnerExceptions) { $parts += $inner.GetType().Name + ': ' + $inner.Message }
  } elseif ($null -ne $ex.InnerException) {
    $parts += $ex.InnerException.GetType().Name + ': ' + $ex.InnerException.Message
  }
  ("ERR: " + ($parts -join ' || ')) | Set-Content $OutPath -Encoding UTF8
}
''';
}
