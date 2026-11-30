// 播放记录页：按自然日分组，一行一条，能续播、能加进播放列表、能单条删除。
//
// 分组标题与进度文案都走 `format.dart`，和首页「继续观看」保持同一口径。
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../app_state.dart';
import '../i18n.dart';
import 'fluent.dart';
import 'format.dart';
import 'player_page.dart';
import 'skin.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.state});

  final AppState state;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  var _resumableOnly = false;
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _play(PlayHistoryRecord item) async {
    await widget.state.playHistoryItem(item);
    if (!mounted) return;
    await openPlayer(context, widget.state);
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.t('清空播放记录')),
        content: Text(dialogContext.t('清空后「继续观看」和自动续播的起点都会没了，源和频道本身不受影响。')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.t('取消'))),
          FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(dialogContext.t('清空'))),
        ],
      ),
    );
    if (confirmed ?? false) await widget.state.clearWatchHistory();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final needle = _query.trim().toLowerCase();
        final rows = [
          for (final item in (_resumableOnly ? state.resumable : state.history))
            if (needle.isEmpty || item.name.toLowerCase().contains(needle))
              item,
        ];
        final days = groupHistoryByDay(rows);
        final ysp = context.skin.isYangshipin;
        final flattened = <Widget>[
          for (final day in days) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Fluent.gapMd, Fluent.gapMd, Fluent.gapMd, Fluent.gapXs),
              // 与首页「继续观看」同一套分段标题：央视频基调下带一条红竖标。
              child: Row(
                children: [
                  if (ysp) ...[
                    Container(
                      width: 3,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(day.label,
                      style: FluentType.section(Theme.of(context).textTheme)
                          .copyWith(fontSize: 15)),
                ],
              ),
            ),
            for (final item in day.items)
              Padding(
                padding:
                    const EdgeInsets.fromLTRB(Fluent.gapMd, 0, Fluent.gapMd, 6),
                child: _HistoryRow(
                  item: item,
                  onPlay: () => _play(item),
                  onRemove: () => state.removeHistoryItem(item.key),
                ),
              ),
          ],
        ];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Fluent.gapMd, Fluent.gapSm, Fluent.gapMd, 0),
              child: Row(
                children: [
                  Expanded(
                    child: SearchBar(
                      controller: _search,
                      hintText: context.t('按名称筛选记录'),
                      leading: const Padding(
                          padding: EdgeInsets.only(left: Fluent.gapMd),
                          child: Icon(LucideIcons.search)),
                      onChanged: (value) => setState(() => _query = value),
                      trailing: [
                        if (_query.isNotEmpty)
                          IconButton(
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(LucideIcons.x)),
                      ],
                    ),
                  ),
                  const SizedBox(width: Fluent.gapSm),
                  IconButton(
                    tooltip: _resumableOnly
                        ? context.t('显示全部记录')
                        : context.t('只看能续播的'),
                    isSelected: _resumableOnly,
                    onPressed: () =>
                        setState(() => _resumableOnly = !_resumableOnly),
                    icon: const Icon(LucideIcons.bookmark),
                  ),
                  IconButton(
                    tooltip: context.t('清空播放记录'),
                    onPressed: state.history.isEmpty ? null : _clear,
                    icon: const Icon(LucideIcons.trash),
                  ),
                ],
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text(
                          state.history.isEmpty
                              ? context.t('还没有播放记录，播过的频道和文件会按天列在这里。')
                              : context.t('当前筛选下没有记录'),
                          style: Theme.of(context).textTheme.bodySmall),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(0, 0, 0, 88),
                      children: flattened,
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// 一条记录：名称 + 进度 + 最近播放时刻，操作收进右侧菜单。
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.item,
    required this.onPlay,
    required this.onRemove,
  });

  final PlayHistoryRecord item;
  final VoidCallback onPlay;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fraction = progressFraction(item);
    final subtitle = [
      formatProgress(item),
      if (item.groupName != null) item.groupName!,
      context.t('看过 {count} 次', {'count': item.plays}),
    ].join('  ·  ');
    return Card(
      child: ListTile(
        leading: Icon(
            item.kind == 'local'
                ? LucideIcons.file_video_camera
                : LucideIcons.tv,
            size: 20),
        title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            if (fraction != null) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(value: fraction, minHeight: 3),
              ),
            ],
          ],
        ),
        onTap: onPlay,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(formatClock(item.lastPlayedAt),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            PopupMenuButton<String>(
              tooltip: context.t('更多操作'),
              onSelected: (value) => switch (value) {
                'play' => onPlay(),
                _ => onRemove(),
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                    value: 'play',
                    enabled: item.resumeFrom != null,
                    child: ListTile(
                        dense: true,
                        leading: const Icon(LucideIcons.play, size: 18),
                        title: Text(context.t('接着上次播')))),
                PopupMenuItem(
                    value: 'remove',
                    child: ListTile(
                        dense: true,
                        leading: const Icon(LucideIcons.trash, size: 18),
                        title: Text(context.t('删除这条记录')))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
