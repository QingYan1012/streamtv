// 常驻本地脚本服务面板：登记 .py/.php，起停、看端口与运行时长、探测接口、订阅成源。
// 只有桌面端能跑本机解释器，所以整个面板在非桌面平台直接不出现。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../scripts/service_manager.dart';
import 'fluent.dart';

class ServicesPanel extends StatelessWidget {
  const ServicesPanel({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final manager = state.services;
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final rows = manager.rows;
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: SingleChildScrollView(
            child: Card(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final title = Row(
                          children: [
                            const Icon(LucideIcons.server, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(context.t('本机脚本服务'),
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                            ),
                          ],
                        );
                        final button = TextButton.icon(
                          onPressed: () => _add(context, state),
                          icon: const Icon(LucideIcons.plus),
                          label: Text(context.t('登记脚本')),
                        );
                        // 超窄屏上标题和按钮同排会把「本机脚本服务」折出一行「务」，
                        // 按钮改到标题下方右对齐。
                        if (constraints.maxWidth < 260) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              title,
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: button),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            const Icon(LucideIcons.server, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(context.t('本机脚本服务'),
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                            ),
                            button,
                          ],
                        );
                      },
                    ),
                    Text(
                      context.t(
                          '把 .py / .php 当本地 HTTP 服务常驻运行，起来后可以直接把它的订阅地址加进源列表；关掉应用会停掉子进程。脚本内容不会被修改，执行的是本机文件。'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    if (rows.isEmpty)
                      Text(context.t('还没有登记脚本。登记后点「启动」，端口和接口会自动探出来。'),
                          style: Theme.of(context).textTheme.bodySmall)
                    else
                      for (final row in rows)
                        _ServiceCard(state: state, row: row),
                    if (manager.registerError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(manager.registerError!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _add(BuildContext context, AppState state) async {
    final path = await pickScriptFile();
    if (path == null || !context.mounted) return;
    await _showForm(context, state, path);
  }
}

Future<String?> pickScriptFile() async {
  final files = await FilePicker.pickFiles(
    dialogTitle: AppStrings.current.t('选择要常驻运行的脚本'),
    type: FileType.custom,
    allowedExtensions: const ['py', 'php'],
  );
  return files.isEmpty ? null : files.first.path;
}

/// 新登记脚本的表单：路径已选好，只补名称、端口和局域网。
Future<void> _showForm(
    BuildContext context, AppState state, String path) async {
  final label = TextEditingController();
  final port = TextEditingController();
  var lan = false;
  final manager = state.services;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: Text(dialogContext.t('登记脚本服务')),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(path,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(dialogContext).textTheme.bodySmall),
              const SizedBox(height: 12),
              TextField(
                  controller: label,
                  decoration: InputDecoration(
                      labelText: dialogContext.t('名称'),
                      hintText: dialogContext.t('留空用文件名'))),
              const SizedBox(height: 10),
              TextField(
                controller: port,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: dialogContext.t('端口'),
                  helperText: dialogContext
                      .t('PHP 必填默认留空自动分配；Python 脚本多用自己写死的端口，留空即可'),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: lan,
                onChanged: (value) => setState(() => lan = value),
                title: Text(dialogContext.t('允许局域网访问')),
                subtitle: Text(dialogContext.t('绑定 0.0.0.0，同一网络里的其他设备也能订阅')),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(dialogContext.t('取消'))),
          FilledButton(
            onPressed: () async {
              final portValue = int.tryParse(port.text.trim());
              final saved = await manager.register(path,
                  label: label.text, port: portValue, lan: lan);
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              if (saved != null) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(
                    content: Text(dialogContext.t('已登记：{name}', {
                  'name': saved.label ?? saved.path,
                }))));
              }
            },
            child: Text(dialogContext.t('登记')),
          ),
        ],
      ),
    ),
  );
  label.dispose();
  port.dispose();
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.state, required this.row});

  final AppState state;
  final ServiceRow row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final manager = state.services;
    final record = row.record;
    final snapshot = row.snapshot;
    final error = manager.errorOf(record.id);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Fluent.radiusCard),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(record.label ?? record.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall),
              ),
              _StatusChip(status: snapshot.status, exitCode: snapshot.exitCode),
              IconButton(
                tooltip:
                    row.isLive ? context.t('停止服务') : context.t('启动服务'),
                onPressed: () => manager.toggle(record),
                icon: Icon(row.isLive
                    ? LucideIcons.circle_stop
                    : LucideIcons.circle_play),
              ),
              PopupMenuButton<String>(
                onSelected: (value) async {
                  switch (value) {
                    case 'subscribe':
                      final message = await manager.subscribe(row);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(message ??
                              context.t('已订阅 {uri}', {'uri': row.primaryUri}))));
                    case 'delete':
                      await manager.remove(record);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                      value: 'subscribe', child: Text(context.t('订阅为源'))),
                  PopupMenuItem(
                      value: 'delete', child: Text(context.t('删除登记'))),
                ],
              ),
            ],
          ),
          Text(record.path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (snapshot.baseUri != null)
                _Copyable(
                    text: snapshot.baseUri!.toString(), icon: LucideIcons.link),
              if (snapshot.lanUri != null)
                _Copyable(
                    text: snapshot.lanUri!.toString(),
                    icon: LucideIcons.network),
              if (row.isLive)
                Text(
                    context.t('已运行 {duration}', {
                      'duration': _duration(snapshot.uptime(DateTime.now())),
                    }),
                    style: theme.textTheme.bodySmall),
              if (snapshot.port != null)
                Text(context.t('端口 {port}', {'port': snapshot.port}),
                    style: theme.textTheme.bodySmall),
            ],
          ),
          if (snapshot.endpoints.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final endpoint in snapshot.endpoints)
                    _EndpointChip(base: snapshot.baseUri!, endpoint: endpoint)
                ],
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              Widget lan() => SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: record.lan,
                    onChanged: (value) => manager.setLan(record, value),
                    title: Text(context.t('允许局域网'),
                        style: theme.textTheme.bodySmall),
                  );
              Widget auto() => SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: record.autoStart,
                    onChanged: (value) => manager.setAutoStart(record, value),
                    title: Text(context.t('开机自启'),
                        style: theme.textTheme.bodySmall),
                  );
              // 窄卡片里两个并排会把「允许局域网」逼成两行，改成上下两条。
              if (constraints.maxWidth < 420) {
                return Column(children: [lan(), auto()]);
              }
              return Row(
                children: [
                  Expanded(child: lan()),
                  Expanded(child: auto()),
                ],
              );
            },
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(error,
                  style:
                      TextStyle(color: theme.colorScheme.error, fontSize: 12)),
            ),
          if (snapshot.status == ServiceStatus.failed &&
              snapshot.logTail.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                snapshot.logTail.split('\n').take(6).join('\n'),
                style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          _ScriptPreview(path: record.path, kind: record.kind),
        ],
      ),
    );
  }

  static String _duration(Duration value) {
    String two(int n) => n.toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0
        ? '$hours:${two(value.inMinutes.remainder(60))}:${two(value.inSeconds.remainder(60))}'
        : '${two(value.inMinutes)}:${two(value.inSeconds.remainder(60))}';
  }
}

/// 脚本工作区的只读预览：把登记的那个 .py/.php 原样摊开核对内容。
/// 这里只读不写——改脚本要回自己的编辑器，应用这一侧只负责跑它。
class _ScriptPreview extends StatefulWidget {
  const _ScriptPreview({required this.path, required this.kind});

  final String path;

  /// `python` / `php`，为空时按扩展名说。
  final String? kind;

  @override
  State<_ScriptPreview> createState() => _ScriptPreviewState();
}

class _ScriptPreviewState extends State<_ScriptPreview> {
  /// 一次最多铺多少行：行号是逐行一个 Row，几千行的脚本全铺出来白烧布局时间。
  static const _maxLines = 400;

  /// 读到的字节上限；再大的文件只看开头，避免把整个包体吃进内存。
  static const _maxBytes = 512 * 1024;

  bool _open = false;
  bool _loading = false;
  String? _error;
  List<String>? _lines;
  bool _truncated = false;

  @override
  void initState() {
    super.initState();
    // 取证用：静态截图拍不到点击之后的展开，给了这个变量就一进来就展开并读文件。
    if ((Platform.environment['STREAMTV_UI_SCRIPT_CODE'] ?? '').trim() == '1') {
      _open = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    if (_loading || _lines != null || _error != null) return;
    setState(() => _loading = true);
    try {
      final bytes = await File(widget.path).readAsBytes();
      _truncated = bytes.length > _maxBytes;
      final text = utf8.decode(_truncated ? bytes.sublist(0, _maxBytes) : bytes,
          allowMalformed: true);
      // Windows 上写的脚本常是 CRLF，不折成 \n 会在行尾多出一个方块。
      _lines = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    } on FileSystemException catch (error) {
      _error = context.t('读不到脚本：{error}',
          {'error': error.osError?.message ?? error.message});
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: TextButton.icon(
            onPressed: () {
              setState(() => _open = !_open);
              if (_open) unawaited(_load());
            },
            icon: Icon(
                _open ? LucideIcons.chevron_up : LucideIcons.chevron_down,
                size: 16),
            label: Text(
                _open ? context.t('收起脚本内容') : context.t('查看脚本内容')),
          ),
        ),
        if (_open)
          Container(
            height: 260,
            width: double.infinity,
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(Fluent.radiusCard),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: _body(theme),
          ),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              context.t('只读预览。改完脚本要回自己的编辑器保存，再点「停止服务」「启动服务」才会重跑。'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }

  Widget _body(ThemeData theme) {
    if (_loading) {
      return const Center(
          child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.4),
      ));
    }
    final error = _error;
    if (error != null) {
      return SingleChildScrollView(
        child: Text(error, style: theme.textTheme.bodySmall),
      );
    }
    final lines = _lines;
    if (lines == null) return const SizedBox.shrink();
    final shown =
        lines.length > _maxLines ? lines.sublist(0, _maxLines) : lines;
    final gutter = '${_truncated ? _maxLines : lines.length}'.length * 8 + 4;
    final code = theme.textTheme.bodySmall
        ?.copyWith(fontFamily: 'monospace', fontSize: 11.5, height: 1.45);
    final number = code?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.length; i++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: gutter.toDouble(),
                  child: Text('${i + 1}',
                      textAlign: TextAlign.right, style: number),
                ),
                const SizedBox(width: 8),
                // 空行也要占一行高，否则行号会与代码错开。
                Expanded(
                  child: SelectableText(shown[i].isEmpty ? ' ' : shown[i],
                      style: code,
                      scrollPhysics: const NeverScrollableScrollPhysics()),
                ),
              ],
            ),
          if (_truncated || lines.length > _maxLines)
            Padding(
              padding: EdgeInsets.only(left: gutter.toDouble() + 8),
              child: Text(
                _truncated
                    ? context.t('……（文件较大，只读到前 {kb} KB）',
                        {'kb': _maxBytes ~/ 1024})
                    : context.t('……（共 {total} 行，只预览前 {shown} 行）',
                        {'total': lines.length, 'shown': _maxLines}),
                style: number,
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, this.exitCode});

  final ServiceStatus status;
  final int? exitCode;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      ServiceStatus.running => (context.t('运行中'), Colors.green),
      ServiceStatus.starting => (context.t('启动中'), Colors.amber),
      ServiceStatus.failed => (
          exitCode == null
              ? context.t('失败')
              : context.t('退出码 {code}', {'code': exitCode}),
          Colors.red
        ),
      ServiceStatus.stopped => (context.t('已停止'), Colors.grey),
      ServiceStatus.idle => (context.t('未启动'), Colors.blueGrey),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(999)),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

/// 地址一复制就能粘到别的支持自定义订阅的设备上，所以做成点一下就进剪贴板。
class _Copyable extends StatelessWidget {
  const _Copyable({required this.text, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: text));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.t('已复制 {text}', {'text': text})),
            duration: const Duration(seconds: 2)));
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(text, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _EndpointChip extends StatelessWidget {
  const _EndpointChip({required this.base, required this.endpoint});

  final Uri base;
  final String endpoint;

  @override
  Widget build(BuildContext context) {
    final full = '$base$endpoint';
    return ActionChip(
      label: Text(endpoint, style: const TextStyle(fontSize: 12)),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: full));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.t('已复制 {text}', {'text': full})),
            duration: const Duration(seconds: 2)));
      },
    );
  }
}
