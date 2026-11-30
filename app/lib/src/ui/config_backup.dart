// 配置的导出与导入：一份 JSON 搬走订阅、节目单地址、脚本登记、手动改好的地址和界面设置。
//
// 备份只装「用户配出来的东西」，频道表与节目单正文不在里面：那些是订阅拉出来的缓存，
// 换台机器刷新一次就有。请求头单独开关——里面常是 Cookie、token，等于登录凭证。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:path_provider/path_provider.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';

/// 设置页的「备份与迁移」分区。
class BackupSection extends StatefulWidget {
  const BackupSection({super.key, required this.state, required this.notify});

  final AppState state;
  final void Function(String message) notify;

  @override
  State<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<BackupSection> {
  /// 导出带不带请求头。默认带上——不带的话新机订阅全要重新配 UA/Cookie，
  /// 但界面上必须把「这等于凭证」说清楚，开关也留在手边。
  bool _withHeaders = true;

  /// 导入完顺手把订阅和节目单拉一遍：新机导完不该是个空壳。
  bool _refreshAfter = true;

  bool _busy = false;

  AppState get state => widget.state;

  /// 取证用：给一个备份文件路径，进设置页就把「导入这份配置」的确认框弹出来。
  /// 走的是真解析、真弹窗，拍得到凭证提示到底长什么样；正常用户走点按钮那条路。
  @override
  void initState() {
    super.initState();
    final path = (Platform.environment['STREAMTV_BACKUP_DIALOG'] ?? '').trim();
    if (path.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
          Future<void>.delayed(const Duration(milliseconds: 900), () async {
        if (!mounted) return;
        try {
          final backup = ConfigBackup.parse(await File(path).readAsString());
          await _confirmImport(backup);
        } on Object catch (e) {
          if (mounted) widget.notify('取证弹窗失败：$e');
        }
      }));
    });
  }

  int get _credentialCount => credentialHeaderCount([
        state.globalHeaders,
        for (final source in state.sources) source.headers,
      ]);

  Future<void> _export() async {
    setState(() => _busy = true);
    String message;
    try {
      final backup = await state.collectBackup(includeHeaders: _withHeaders);
      if (backup.isEmpty) {
        message = context.t('现在没有可导出的配置：先添加订阅，或在设置里改动点什么。');
      } else {
        final text = backup.encode();
        final name =
            'streamtv-config-${_stamp(backup.createdAt ?? DateTime.now())}.json';
        final saved = await _writeConfig(name, text);
        message = saved == null
            ? context.t('没写出去：取消了这个动作')
            : context.t('已导出 {path}\n{desc}{suffix}', {
                'path': saved,
                'desc': backup.describe(),
                'suffix': _withHeaders ? '' : context.t('（不含请求头）'),
              });
      }
    } on Object catch (e) {
      message = context.t('导出失败：{error}', {'error': e});
    }
    if (!mounted) return;
    setState(() => _busy = false);
    widget.notify(message);
  }

  /// 先问系统要一个另存为位置（写文件由选择器自己做）；Android 上这一步可能被 SAF 拒掉，
  /// 退回应用私有目录，至少不至于完全导不出去。
  Future<String?> _writeConfig(String name, String text) async {
    final picked = await FilePicker.saveFile(
      dialogTitle: context.t('把配置保存为'),
      fileName: name,
      bytes: utf8.encode(text),
      mimeType: 'application/json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked != null) return picked.toFilePath();
    if (!Platform.isAndroid) return null;
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}${Platform.pathSeparator}$name');
    await file.writeAsString(text);
    return file.path;
  }

  Future<void> _import() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: context.t('选择要导入的配置'),
      type: FileType.custom,
      allowedExtensions: const ['json', 'txt'],
    );
    if (files.isEmpty) return;
    final chosen = files.first;
    final text = chosen.path != null
        ? await File(chosen.path!).readAsString()
        : utf8.decode(await chosen.readAsBytes());
    final ConfigBackup backup;
    try {
      backup = ConfigBackup.parse(text);
    } on ConfigBackupException catch (e) {
      widget.notify(e.message);
      return;
    }
    if (!mounted) return;
    final confirmed = await _confirmImport(backup);
    if (confirmed != true) return;
    setState(() => _busy = true);
    String message;
    try {
      final result =
          await state.applyBackup(backup, includeHeaders: _withHeaders);
      if (_refreshAfter) await state.refreshEverything();
      final lines = result.lines();
      message = lines.isEmpty
          ? context.t('这份备份里没有能导入的内容。')
          : context.t('导入完成\n{lines}{tail}', {
              'lines': lines.join('\n'),
              'tail': _refreshAfter
                  ? context.t('\n订阅与节目单已刷新')
                  : context.t('\n到「源」页刷新订阅后才会出现频道'),
            });
      if (backup.notes.isNotEmpty) {
        message += '\n${backup.notes.take(3).join('\n')}';
      }
    } on Object catch (e) {
      message = context.t('导入失败：{error}', {'error': e});
    }
    if (!mounted) return;
    setState(() => _busy = false);
    widget.notify(message);
  }

  Future<bool?> _confirmImport(ConfigBackup backup) {
    var headers = _withHeaders;
    var refresh = _refreshAfter;
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, changeState) => AlertDialog(
          title: Text(dialogContext.t('导入这份配置')),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(backup.describe()),
                if (backup.createdAt != null)
                  Text(
                      dialogContext.t('导出于 {time}',
                          {'time': _readable(backup.createdAt!)}),
                      style: Theme.of(dialogContext).textTheme.bodySmall),
                const SizedBox(height: 8),
                Text(dialogContext.t('只新增和更新，不会删掉本机现有的订阅。'),
                    style: Theme.of(dialogContext).textTheme.bodySmall),
                if (backup.credentialHeaders > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    dialogContext.t(
                        '文件里有 {count} 处名字像登录凭证的请求头（Cookie、Authorization 之类）。带上才能直接播，但这份文件就等于凭证，别放到公开网盘或群里。',
                        {'count': backup.credentialHeaders}),
                    style: TextStyle(
                        color: Theme.of(dialogContext).colorScheme.error),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(dialogContext.t('带上文件里的请求头')),
                  value: headers,
                  onChanged: (value) => changeState(() => headers = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(dialogContext.t('导入后刷新订阅与节目单')),
                  subtitle: Text(dialogContext.t('逐个订阅拉一次列表并抓节目单，源多时要等一会儿')),
                  value: refresh,
                  onChanged: (value) => changeState(() => refresh = value),
                ),
                if (backup.notes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  for (final note in backup.notes.take(4))
                    Text(note,
                        style: Theme.of(dialogContext).textTheme.bodySmall),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.t('取消')),
            ),
            FilledButton(
              onPressed: () {
                _withHeaders = headers;
                _refreshAfter = refresh;
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(dialogContext.t('导入')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final credential = _credentialCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _export,
              icon: const Icon(LucideIcons.download),
              label: Text(context.t('导出配置')),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _import,
              icon: const Icon(LucideIcons.upload),
              label: Text(context.t('导入配置')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.t('带上请求头')),
          subtitle: Text(credential == 0
              ? context.t('当前配置里没有 Cookie / Authorization 这类凭证头。')
              : context.t(
                  '本机有 {count} 处凭证头，导出就等于把登录凭证写进文件；不带则新机要自己重填 UA 与 Cookie。',
                  {'count': credential})),
          value: _withHeaders,
          onChanged: (value) => setState(() => _withHeaders = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.t('导入后刷新订阅与节目单')),
          subtitle: Text(context.t('导完立刻拉一遍列表，新机不用再去「源」页逐个点')),
          value: _refreshAfter,
          onChanged: (value) => setState(() => _refreshAfter = value),
        ),
        Text(
          context.t(
              '备份里是：订阅地址与开关、节目单地址、脚本服务的路径与端口、手动改好的播放地址、收藏、隐藏的台、分组改名与顺序、单台改的分组、外观与播放设置。频道表、节目单正文、录像和本地文件库不进备份。'),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// 文件名用的时间戳：`2026-10-20-1430`，同一台机器上一天导多次也不会互相盖掉。
String _stamp(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}'
      '-${two(local.hour)}${two(local.minute)}';
}

/// 给人看的导入时间：精确到分钟就够，秒只会让这句话更难读。
String _readable(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
