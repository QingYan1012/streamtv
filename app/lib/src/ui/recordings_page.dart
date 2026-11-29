import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../app_state.dart';
import '../playback/recording_service.dart';
import 'player_page.dart';

/// 录像页：列出录像目录里的文件，可以回放、打开目录、删除。
class RecordingsPage extends StatefulWidget {
  const RecordingsPage({super.key, required this.state});

  final AppState state;

  @override
  State<RecordingsPage> createState() => _RecordingsPageState();
}

class _RecordingsPageState extends State<RecordingsPage> {
  List<RecordingFile> _files = const [];
  String _directory = '';
  String? _notice;
  Set<int> _runningPlans = const {};

  @override
  void initState() {
    super.initState();
    widget.state.schedules.addListener(_onPlansChanged);
    _reload();
  }

  @override
  void dispose() {
    widget.state.schedules.removeListener(_onPlansChanged);
    super.dispose();
  }

  void _onPlansChanged() {
    if (!mounted) return;
    final running = {
      for (final plan in widget.state.schedules.plans)
        if (plan.status == RecordPlanStatus.running) plan.id
    };
    // 有录制收尾了才重扫目录：文件刚写完，列表要立刻看得到；心跳每 5 秒一次，不必跟着扫。
    if (_runningPlans.difference(running).isNotEmpty) unawaited(_reload());
    _runningPlans = running;
    setState(() {});
  }

  Future<void> _reload() async {
    final files = await widget.state.recordings();
    if (!mounted) return;
    setState(() {
      _files = files;
      _directory = widget.state.recordingsDirectory;
    });
  }

  Future<void> _open() async {
    final message = await openRecordingDirectory(
        await widget.state.ensureRecordingsDirectory());
    if (!mounted) return;
    setState(() => _notice = message);
  }

  Future<void> _confirmDelete(RecordingFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除录像'),
        content: Text('${file.name}\n${file.sizeText}\n\n删除后无法恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true) return;
    final removed = await deleteRecording(file.path);
    if (!mounted) return;
    if (!removed) {
      setState(() => _notice = '删除失败，文件可能正被占用：${file.path}');
      return;
    }
    await _reload();
  }

  Future<void> _play(RecordingFile file) async {
    await widget.state.playFile(file.path, name: file.name);
    if (!mounted) return;
    await openPlayer(context, widget.state);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plans = widget.state.schedules.plans;
    final pending = plans.where((plan) => plan.pending).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (plans.isNotEmpty) ...[
          // 排期面板高度有限，多出来的要能滚才看得见；条数写在标题里，
          // 免得被裁掉的那几条看起来像不存在。
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              '定时录制 · 共 ${plans.length} 条'
              '${pending == 0 ? '' : '，$pending 条待录或在录'}',
              style: theme.textTheme.labelLarge,
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 232),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
              children: [
                for (final plan in plans)
                  _PlanTile(
                      plan: plan,
                      onCancel: () => widget.state.cancelRecordPlan(plan.id)),
              ],
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _directory.isEmpty ? '录像目录读取中…' : _directory,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              IconButton(
                  onPressed: _reload,
                  tooltip: '重新扫描目录',
                  icon: const Icon(LucideIcons.rotate_cw)),
              IconButton(
                  onPressed: _open,
                  tooltip: '打开录像目录',
                  icon: const Icon(LucideIcons.folder_open)),
            ],
          ),
        ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Text(_notice!,
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        Expanded(
          child: _files.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.list_video,
                              size: 34,
                              color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(height: 12),
                          Text('这个目录里还没有录像', style: theme.textTheme.titleSmall),
                          const SizedBox(height: 6),
                          Text(
                            '播放页的红色圆点可录制当前频道；\n'
                            '在「节目单」里给节目排期，到点会自动录。',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                  itemCount: _files.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final file = _files[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(file.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          '${file.sizeText} · ${_dateTime(file.modified)}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '回放',
                            onPressed: () => _play(file),
                            icon: const Icon(LucideIcons.circle_play),
                          ),
                          IconButton(
                            tooltip: '删除',
                            onPressed: () => _confirmDelete(file),
                            icon: const Icon(LucideIcons.trash),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  static String _dateTime(DateTime value) =>
      '${value.year}-${_two(value.month)}-${_two(value.day)} ${_two(value.hour)}:${_two(value.minute)}';

  static String _two(int value) => value.toString().padLeft(2, '0');
}

/// 一条排期：状态、时段或倒计时，外加取消/清掉按钮。
class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.plan, required this.onCancel});

  final RecordPlan plan;
  final Future<void> Function() onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = plan.status == RecordPlanStatus.waiting ||
        plan.status == RecordPlanStatus.running;
    final tint = switch (plan.status) {
      RecordPlanStatus.waiting ||
      RecordPlanStatus.done =>
        theme.colorScheme.primary,
      RecordPlanStatus.running ||
      RecordPlanStatus.failed ||
      RecordPlanStatus.skipped =>
        theme.colorScheme.error,
    };
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(_icon(plan.status), color: tint),
      title: Text('${plan.channelName} · ${plan.programmeTitle}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle:
          Text(_detail(plan), maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: pending ? '取消排期' : '从列表里清掉这条',
        onPressed: onCancel,
        icon: Icon(pending ? LucideIcons.x : LucideIcons.trash),
      ),
    );
  }

  static IconData _icon(RecordPlanStatus status) => switch (status) {
        RecordPlanStatus.waiting => LucideIcons.clock,
        RecordPlanStatus.running => LucideIcons.clapperboard,
        RecordPlanStatus.done => LucideIcons.circle_check,
        RecordPlanStatus.failed => LucideIcons.triangle_alert,
        RecordPlanStatus.skipped => LucideIcons.triangle_alert,
      };

  static String _detail(RecordPlan plan) {
    final time = '${_hhmm(plan.start)}–${_hhmm(plan.stop)}';
    return switch (plan.status) {
      RecordPlanStatus.waiting => '$time · 待录，还有 ${_left(plan.triggerAt)}',
      RecordPlanStatus.running => '$time · 多录到 ${_hhmm(plan.deadline)}',
      RecordPlanStatus.done => '$time · ${_baseName(plan.output)}',
      _ => '${plan.status.label} · ${plan.error ?? '没有留下原因'}',
    };
  }

  static String _left(DateTime at) {
    final seconds = at.difference(DateTime.now()).inSeconds;
    if (seconds <= 0) return '马上起录';
    if (seconds < 60) return '$seconds 秒';
    final minutes = seconds ~/ 60;
    if (minutes < 60) return '$minutes 分';
    return '${minutes ~/ 60} 小时 ${minutes % 60} 分';
  }

  static String _hhmm(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  static String _baseName(String? path) {
    if (path == null) return '没有文件记录';
    final index = path.lastIndexOf(Platform.pathSeparator);
    return index < 0 ? path : path.substring(index + 1);
  }
}
