// 按台名搜公开索引：选/填一个列表地址 → 搜台名 → 勾选候选 → 写成一个新的源接进来。
//
// 内置的只有几个「列表在哪」的链接（见 AppState.indexPresets），不含任何频道地址与台标；
// 地址也随时可以换成别的。搜到的行只有用户勾过、点过「接入」才会落库。
// 填进来的是网页（导航站、项目主页）时，先「读网页」把它给出的列表地址提出来挑一条。
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';
import 'fluent.dart';

Future<void> showIndexSearch(BuildContext context, AppState state) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _IndexSearchSheet(state: state),
    );

class _IndexSearchSheet extends StatefulWidget {
  const _IndexSearchSheet({required this.state});

  final AppState state;

  @override
  State<_IndexSearchSheet> createState() => _IndexSearchSheetState();
}

class _IndexSearchSheetState extends State<_IndexSearchSheet> {
  late final TextEditingController _index =
      TextEditingController(text: widget.state.indexUrl);
  final TextEditingController _query = TextEditingController();
  List<StreamChannel> _hits = const [];
  List<Uri> _links = const [];
  final Set<StreamChannel> _picked = {};
  String? _note;
  var _searched = false;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    // 取证用：抽屉自己填台名搜一次；`STREAMTV_UI_INDEX_ACTION=import` 再全勾上走一遍接入。
    // 走的是真按钮同一条路（setIndexUrl → searchIndex → importFromIndex），不是造假数据。
    final query =
        (Platform.environment['STREAMTV_UI_INDEX_QUERY'] ?? '').trim();
    if (query.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _query.text = query;
      unawaited(() async {
        await _search();
        if (_hits.isEmpty || !mounted) return;
        if ((Platform.environment['STREAMTV_UI_INDEX_ACTION'] ?? '').trim() !=
            'import') {
          return;
        }
        _selectAll(true);
        await _import();
      }());
    });
  }

  @override
  void dispose() {
    _index.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    // 地址先存下来：搜一次记一次，下次打开抽屉不用重填。
    await widget.state.setIndexUrl(_index.text);
    if (!mounted) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    final hits = await widget.state.searchIndex(_query.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _hits = hits;
      _searched = true;
      _picked.clear();
      _note = hits.isEmpty ? widget.state.error : null;
    });
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _note = null;
    });
    final record = await widget.state.importFromIndex(_picked.toList());
    if (!mounted) return;
    setState(() => _busy = false);
    if (record == null) {
      setState(() => _note = widget.state.error ?? context.t('接入失败'));
      return;
    }
    final count = widget.state.channelCounts[record.id] ?? 0;
    final label = sourceLabel(record.url, title: record.title);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(count == 0
          ? context.t('已接入「{label}」，但没拉到频道：{reason}', {
              'label': label,
              'reason': widget.state.error ?? context.t('列表是空的'),
            })
          : context.t('已接入「{label}」：{count} 个频道，已能在频道页选台播放', {
              'label': label,
              'count': count,
            })),
    ));
  }

  /// 填的是导航站/项目主页这类网页时，先把它给出的列表地址读出来挑一条。
  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _note = null;
      _links = const [];
    });
    final links = await widget.state.scanIndexLinks(_index.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _links = links;
      _note = links.isEmpty ? widget.state.error : null;
    });
  }

  Future<void> _useLink(Uri link) async {
    setState(() {
      _index.text = link.toString();
      _links = const [];
      _note = null;
    });
    if (_query.text.trim().isEmpty) {
      await widget.state.setIndexUrl(link.toString());
      return;
    }
    await _search();
  }

  void _selectAll(bool value) {
    setState(() {
      if (value) {
        _picked.addAll(_hits);
      } else {
        _picked.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 整页要能滚：抽屉不封顶，候选一多就把下面顶到窗口外，
    // 那时列表自己的视口也跑到屏幕底下，滚到底也露不出来，看着却像「点不动」。
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 4, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.t('按台名搜公开索引'), style: theme.textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              context.t(
                  '这里内置的只有几个「索引列表在哪」的链接，不含任何频道地址：搜台时当场下载当场解析，候选也只有你勾过、点过「接入」才会落库。'),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _index,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: context.t('索引列表地址'),
                hintText: 'https://example.test/countries/cn.m3u',
                helperText: context.t('填列表地址直接搜；填网页地址就先按下面的按钮读出它给的列表地址'),
              ),
            ),
            const SizedBox(height: 8),
            // 预置地址：点一下就填进上面那行，仍然可以改成任何别的地址。
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in AppState.indexPresets)
                  ChoiceChip(
                    label: Text(context.t(preset.label)),
                    selected: _index.text.trim() == preset.url,
                    onSelected: (_) => setState(() {
                      _index.text = preset.url;
                      _links = const [];
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(context.t('从上面这个地址的网页里读出订阅地址'),
                      style: theme.textTheme.bodySmall),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(LucideIcons.globe, size: 18),
                  label: Text(context.t('读网页')),
                ),
              ],
            ),
            if (_links.isNotEmpty) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .24),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _links.length,
                    itemBuilder: (context, i) => ListTile(
                      dense: true,
                      leading: const Icon(LucideIcons.link, size: 16),
                      title: Text(_links[i].toString(),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(context.t('点一下填进地址栏')),
                      onTap: () => _useLink(_links[i]),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    onSubmitted: _busy ? null : (_) => _search(),
                    decoration: InputDecoration(
                      labelText: context.t('台名'),
                      hintText: context.t('例如 CCTV-1'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _busy ? null : _search,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.search, size: 18),
                  label: Text(
                      _busy ? context.t('取列表中…') : context.t('搜索')),
                ),
              ],
            ),
            if (_note != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_note!, style: theme.textTheme.bodySmall),
              ),
            if (_searched && _hits.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                        context.t('候选 {total} 行，已勾 {picked} 行', {
                          'total': _hits.length,
                          'picked': _picked.length,
                        }),
                        style: theme.textTheme.labelLarge),
                  ),
                  TextButton(
                      onPressed: () => _selectAll(true),
                      child: Text(context.t('全选'))),
                  TextButton(
                      onPressed: () => _selectAll(false),
                      child: Text(context.t('清空'))),
                ],
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .38),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _hits.length,
                    itemBuilder: (context, i) => _hitRow(_hits[i]),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                      onPressed:
                          _busy ? null : () => Navigator.of(context).pop(),
                      child: Text(context.t('关闭'))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy || _picked.isEmpty ? null : _import,
                    icon: const Icon(LucideIcons.download, size: 18),
                    label: Text(_picked.isEmpty
                        ? context.t('接入所选')
                        : context.t('接入所选（{count}）',
                            {'count': _picked.length})),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 一行候选：勾、台名与地址、清晰度、分组、复制。
  ///
  /// 没用 CheckboxListTile：ListTile 给标题那一层的宽度是按内容收缩算的，
  /// 尾巴上的清晰度标签和复制按钮会被挤到中间，右边空一大截（拍出来才发现）。
  Widget _hitRow(StreamChannel channel) {
    final quality = qualityLabelOf(channel.name);
    final theme = Theme.of(context);
    final checked = _picked.contains(channel);
    void toggle([bool? value]) => setState(() {
          if (value ?? !checked) {
            _picked.add(channel);
          } else {
            _picked.remove(channel);
          }
        });
    return InkWell(
      onTap: toggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: toggle,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(channel.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(channel.url.toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            if (quality != null) _Badge(text: quality),
            if (channel.group != null)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(channel.group!,
                      style: theme.textTheme.labelSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
              ),
            IconButton(
              tooltip: context.t('只复制这一行地址'),
              onPressed: () => _copy(channel.url.toString()),
              icon: const Icon(LucideIcons.copy, size: 18),
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.t('已复制这一行的地址'))));
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(Fluent.radiusPill),
      ),
      child: Text(text,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSecondaryContainer)),
    );
  }
}
