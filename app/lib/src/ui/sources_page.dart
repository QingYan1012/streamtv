// 源管理页：增删 M3U 地址、开关、逐个刷新，节目单抓取，以及本地文件/图片导入。
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';
import 'fluent.dart';
import 'image_import.dart';
import 'index_search.dart';
import 'services_panel.dart';

class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.start,
                children: [
                  FilledButton.icon(
                    onPressed: () => _showSourceForm(context, state),
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: Text(context.t('添加源')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showIndexSearch(context, state),
                    icon: const Icon(LucideIcons.radar, size: 18),
                    label: Text(context.t('按台名搜源')),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.busy || state.sources.isEmpty
                        ? null
                        : state.refreshAll,
                    icon: const Icon(LucideIcons.rotate_cw, size: 18),
                    label: Text(context.t('全部刷新')),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.busy ? null : state.refreshEpg,
                    icon: const Icon(LucideIcons.calendar_search, size: 18),
                    label: Text(context.t('抓节目单')),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.sources.isEmpty && !state.isCheckingSources
                        ? null
                        : () => state.checkSources(),
                    icon: Icon(
                        state.isCheckingSources
                            ? LucideIcons.circle_stop
                            : LucideIcons.siren,
                        size: 18),
                    label: Text(state.isCheckingSources
                        ? context.t('停止检测 {checked}/{total}', {
                            'checked': state.checkedCount,
                            'total': state.checkTotal,
                          })
                        : context.t('检测失效')),
                  ),
                ],
              ),
            ),
            if (state.isCheckingSources)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: state.checkTotal == 0
                        ? null
                        : state.checkedCount / state.checkTotal,
                  ),
                ),
              ),
            if (AppState.supportsLocalScripts) ServicesPanel(state: state),
            Expanded(
              child: state.sources.isEmpty
                  ? _EmptyState(onAdd: () => _showSourceForm(context, state))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      itemCount: state.sources.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index == state.sources.length) {
                          return _EpgFootnote(state: state);
                        }
                        return _SourceCard(
                            state: state, source: state.sources[index]);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  static String _stamp(DateTime value) =>
      '${value.year}/${value.month}/${value.day} '
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.state, required this.source});

  final AppState state;
  final SourceRecord source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = state.channelCounts[source.id] ?? 0;
    final isScript = _isScriptPath(source.url);
    final health = state.sourceHealth[source.id];
    final failed = health?.failed ?? false;
    return Card(
      color: source.enabled ? null : theme.colorScheme.surfaceContainerLow,
      // 检测出失效的卡片再描一圈红边：副标题那行小字容易被当成说明文字扫过去。
      shape: failed
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Fluent.radiusCard),
              side: BorderSide(
                  color: theme.colorScheme.error.withValues(alpha: .75),
                  width: 1.4),
            )
          : null,
      child: ListTile(
        leading: _SourceAvatar(isScript: isScript, health: health),
        title: Text(sourceLabel(source.url, title: source.title),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${source.url}\n${context.t('{count} 个频道', {'count': count})}'
                '${source.headers.isEmpty ? '' : context.t(' · {count} 个请求头', {'count': source.headers.length})}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
              if (health != null && !health.unchecked)
                _HealthLine(state: state, source: source, health: health),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
                value: source.enabled,
                onChanged: (value) => state.setSourceEnabled(source, value)),
            PopupMenuButton<String>(
              icon: const Icon(LucideIcons.ellipsis_vertical, size: 20),
              itemBuilder: (context) => [
                PopupMenuItem(
                    value: 'check', child: Text(context.t('只检测这一源'))),
                PopupMenuItem(
                    value: 'refresh', child: Text(context.t('拉取频道'))),
                PopupMenuItem(value: 'edit', child: Text(context.t('编辑'))),
                PopupMenuItem(value: 'delete', child: Text(context.t('删除'))),
              ],
              onSelected: (value) async {
                switch (value) {
                  case 'check':
                    // 卡片上点的是用户自己的动作，本机脚本源这时才允许跑一遍。
                    await state.checkSources(
                        only: source, allowLocalScript: true);
                    if (!context.mounted) return;
                    _checkToast(context);
                  case 'refresh':
                    final added = await state.refreshSource(source);
                    if (!context.mounted) return;
                    if (added != null) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(context.t('「{label}」共 {count} 个频道', {
                        'label': sourceLabel(source.url, title: source.title),
                        'count': added,
                      }))));
                    }
                  case 'edit':
                    await _showSourceForm(context, state, existing: source);
                  case 'delete':
                    await _confirmDelete(context, source);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 单源检测的回报：结论已经写在卡片那行上了，这里只补一句「测完了」，
  /// 免得用户对着没变化的界面以为没点着。
  void _checkToast(BuildContext context) {
    final health = state.sourceHealth[source.id];
    final label = sourceLabel(source.url, title: source.title);
    if (health == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(health.ok == true
            ? context.t('「{label}」正常，{count} 个频道', {
                'label': label,
                'count': health.channelTotal ?? 0,
              })
            : context.t('「{label}」检测未通过：{error}', {
                'label': label,
                'error': health.error ?? context.t('原因未知'),
              })),
        duration: const Duration(seconds: 6)));
  }

  Future<void> _confirmDelete(BuildContext context, SourceRecord source) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('删除这个源？')),
        content: Text(
            '${source.title ?? context.t('未命名')}\n${source.url}\n\n${context.t('它的频道与收藏记录会一并清掉。')}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.t('取消'))),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(context.t('删除'))),
        ],
      ),
    );
    if (ok == true) await state.removeSource(source.id);
  }
}

/// 源图标 + 右下角状态点：绿=这次检测拿得到频道，红=拿不到，没点=还没测过。
class _SourceAvatar extends StatelessWidget {
  const _SourceAvatar({required this.isScript, required this.health});

  final bool isScript;
  final SourceHealth? health;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ok = health?.ok;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          foregroundColor: theme.colorScheme.onPrimaryContainer,
          child: Icon(isScript ? LucideIcons.terminal : LucideIcons.list_video,
              size: 20),
        ),
        if (ok != null)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ok ? const Color(0xFF3FB950) : theme.colorScheme.error,
                border: Border.all(
                    color: theme.colorScheme.surface.withValues(alpha: .9),
                    width: 1.6),
              ),
            ),
          ),
      ],
    );
  }
}

/// 卡片上的检测结论一行：原因全部留着，顺手给一个「停用」，
/// 免得用户看着一片红的列表要逐个开关去找。
class _HealthLine extends StatelessWidget {
  const _HealthLine(
      {required this.state, required this.source, required this.health});

  final AppState state;
  final SourceRecord source;
  final SourceHealth health;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ok = health.ok == true;
    final color =
        ok ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.error;
    final checked = health.checkedAt == null
        ? ''
        : ' · ${SourcesPage._stamp(health.checkedAt!)}';
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? LucideIcons.circle_check : LucideIcons.circle_alert,
              size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              ok
                  ? context.t('检测通过 · {count} 个频道{checked}', {
                      'count': health.channelTotal ?? 0,
                      'checked': checked,
                    })
                  : context.t('失效：{error}{checked}', {
                      'error': health.error ?? context.t('未知原因'),
                      'checked': checked,
                    }),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
          if (!ok && source.enabled)
            _InlineLink(
              label: context.t('停用'),
              onPressed: () => state.setSourceEnabled(source, false),
            ),
        ],
      ),
    );
  }
}

/// 一行里的小动作按钮：Material 的 TextButton 内边距太宽，会把这行顶到下一行。
class _InlineLink extends StatelessWidget {
  const _InlineLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 2, 2),
        child: Text(label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.primary)),
      ),
    );
  }
}

class _EpgFootnote extends StatelessWidget {
  const _EpgFootnote({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final fetchedAt = state.epgFetchedAt;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        fetchedAt == null
            ? context.t('还没有抓过节目单：源里带 x-tvg-url 时点上面的「抓节目单」。')
            : context.t('节目单抓取于 {time}，共 {count} 条。', {
                'time': SourcesPage._stamp(fetchedAt),
                'count': state.epg.programmeCount,
              }),
        style: theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        decoration: BoxDecoration(
          color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(Fluent.radiusCard),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.cloud_download,
                size: 40, color: theme.colorScheme.onSecondaryContainer),
            const SizedBox(height: 12),
            Text(context.t('还没有订阅源'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              context.t(
                  '粘贴一个 m3u/m3u8 列表地址，也可以选本地的列表文件、.py/.php 脚本，\n或者直接从带二维码、带说明截图的图片里导入。'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(LucideIcons.plus, size: 18),
                label: Text(context.t('添加源'))),
          ],
        ),
      ),
    );
  }
}

bool _isScriptPath(Uri uri) {
  final path = uri.isScheme('file') ? uri.toFilePath() : uri.path;
  final lower = path.toLowerCase();
  return lower.endsWith('.py') || lower.endsWith('.php');
}

/// 源表单用底部抽屉打开：手机上占满下半屏，桌面上也够放单列表单。
Future<void> _showSourceForm(BuildContext context, AppState state,
        {SourceRecord? existing}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SourceForm(state: state, existing: existing),
    );

class _SourceForm extends StatefulWidget {
  const _SourceForm({required this.state, this.existing});

  final AppState state;
  final SourceRecord? existing;

  @override
  State<_SourceForm> createState() => _SourceFormState();
}

class _SourceFormState extends State<_SourceForm> {
  late final TextEditingController _url =
      TextEditingController(text: widget.existing?.url.toString() ?? '');
  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title ?? '');
  late final TextEditingController _headers = TextEditingController(
      text: widget.existing == null
          ? ''
          : formatHeaderLines(widget.existing!.headers));
  var _busyImporting = false;
  var _busyNaming = false;

  /// 保存后自动拉频道 + 抓节目单期间为 true，抽屉留着转圈，避免重复提交。
  var _busyFetching = false;

  bool get _isEditing => widget.existing != null;

  @override
  void dispose() {
    _url.dispose();
    _title.dispose();
    _headers.dispose();
    super.dispose();
  }

  Future<void> _pickLocalFile() async {
    final file = await pickSubscriptionFile();
    if (file == null || !mounted) return;
    final path = file.path;
    if (path == null) {
      _toast(context.t('这个文件没有本地路径，手机上的内容提供者文件不能直接执行。'));
      return;
    }
    setState(() => _url.text = Uri.file(path).toString());
  }

  Future<void> _importFromImage() async {
    final file = await pickConfigImage();
    if (file == null || !mounted) return;
    setState(() => _busyImporting = true);
    try {
      final result = await recognizeConfigImage(file);
      if (!mounted) return;
      setState(() {
        if (result.parsed.urls.isNotEmpty) _url.text = result.parsed.urls.first;
        if (result.parsed.headers.isNotEmpty) {
          final merged = mergeHeaderLayers(
              [parseHeaderLines(_headers.text), result.parsed.headers]);
          _headers.text = formatHeaderLines(merged);
        }
      });
      _toast(
        context.t('用「{via}」识别到 {urls} 个地址、{headers} 个请求头，识别可能有错，请核对。', {
          'via': result.via,
          'urls': result.parsed.urls.length,
          'headers': result.parsed.headers.length,
        }),
      );
    } on ImageImportException catch (e) {
      _toast(e.message);
    } on Object catch (e) {
      _toast(context.t('导入失败：{error}', {'error': e}));
    } finally {
      if (mounted) setState(() => _busyImporting = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 6)));
  }

  Future<void> _autoName() async {
    final urlText = _url.text.trim();
    if (urlText.isEmpty) {
      _toast(context.t('请先填列表地址'));
      return;
    }
    setState(() => _busyNaming = true);
    String? suggested;
    Object? failure;
    try {
      suggested = await widget.state
          .suggestName(urlText, headers: parseHeaderLines(_headers.text));
    } on Object catch (e) {
      failure = e;
    } finally {
      if (mounted) setState(() => _busyNaming = false);
    }
    if (!mounted) return;
    final name = suggested;
    if (name == null) {
      _toast(context.t('没取到名字：{reason}', {
        'reason': failure ?? widget.state.error ?? context.t('这个地址读不出播放列表'),
      }));
      return;
    }
    setState(() => _title.text = name);
    _toast(context.t('已取到名字：{name}', {'name': name}));
  }

  Future<void> _save() async {
    final headers = parseHeaderLines(_headers.text);
    // 空显示名存成 null，刷新时由 suggestSourceName 用列表标题/分组补上。
    final title = _title.text.trim().isEmpty ? null : _title.text.trim();
    if (_isEditing) {
      await widget.state.updateSource(
          widget.existing!.copyWith(title: title, headers: headers));
      if (!mounted) return;
      Navigator.of(context).pop();
      return;
    }
    final urlText = _url.text.trim();
    if (urlText.isEmpty) {
      _toast(context.t('请先填列表地址'));
      return;
    }
    final scriptPath = _localScriptPath(urlText);
    if (scriptPath != null) {
      // 常驻服务型脚本永远不退出，当一次性脚本执行只会超时，先问一句怎么跑。
      if (await ScriptSource.looksLikeServiceScript(scriptPath)) {
        if (!mounted) return;
        final goService = await _askServiceMode(scriptPath, title);
        if (goService == null || !mounted) return;
        if (goService) {
          await _registerAsService(scriptPath, title);
          return;
        }
      }
      final ok = await _confirmScriptExecution(scriptPath);
      if (!ok || !mounted) return;
    }
    setState(() => _busyFetching = true);
    // 保存即拉取：加完源顺手把频道和节目单取回来，不用再点一次按钮。
    final record =
        await widget.state.addAndFetch(urlText, title: title, headers: headers);
    if (!mounted) return;
    setState(() => _busyFetching = false);
    if (record == null) {
      // 地址本身不合法，抽屉留着让用户改；AppState.error 由根页面提示。
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_addedMessage(record))));
  }

  /// 保存后自动拉取的回报文案：把「拉到几个台、节目单几条、哪儿失败了」说清楚。
  String _addedMessage(SourceRecord record) {
    final state = widget.state;
    final label = sourceLabel(record.url, title: record.title);
    final count = state.channelCounts[record.id] ?? 0;
    if (count == 0) {
      return context.t('已加入「{label}」，但没拉到频道：{reason}', {
        'label': label,
        'reason': state.error ?? context.t('列表是空的'),
      });
    }
    final programmes = state.epg.programmeCount;
    return programmes == 0
        ? context.t('已加入「{label}」：{count} 个频道；这个源没声明节目单地址，可在「节目单」页手动添加', {
            'label': label,
            'count': count,
          })
        : context.t('已加入「{label}」：{count} 个频道，节目单 {programmes} 条', {
            'label': label,
            'count': count,
            'programmes': programmes,
          });
  }

  /// 本地 `.py` / `.php` 才返回路径；远程地址与纯文本列表走正常添加。
  String? _localScriptPath(String urlText) {
    final target = widget.state.resolveSubscription(urlText);
    if (target == null || !target.isScheme('file')) return null;
    final path = target.toFilePath();
    return ScriptSource.kindOf(path) == ScriptKind.playlistText ? null : path;
  }

  /// 返回 null 表示用户取消。
  Future<bool?> _askServiceMode(String path, String? title) async {
    final name = path.split(RegExp(r'[\\/]')).last;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('这个脚本怎么跑？')),
        content: Text(
          context.t(
            '检测到 {name} 自己启动了一个 HTTP 服务（不会跑完退出）。\n\n「常驻服务」：应用把它当后台服务启动，起来后订阅它输出的播放列表，界面会显示运行时长、端口和局域网地址。\n\n「一次性执行」：每拉一次列表就跑一遍，等它输出结束；服务型脚本这样跑会超时失败。',
            {'name': name},
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.t('取消'))),
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.t('仍要一次性执行'))),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(context.t('登记为常驻服务'))),
        ],
      ),
    );
  }

  Future<void> _registerAsService(String path, String? title) async {
    final record = await widget.state.services.register(path, label: title);
    if (!mounted) return;
    if (record == null) {
      _toast(widget.state.services.registerError ?? context.t('登记失败'));
      return;
    }
    Navigator.of(context).pop();
    _toast(context.t('已登记到「本机脚本服务」：{label}。点它的「启动」，起来后订阅它输出的播放列表即可。', {
      'label': record.label,
    }));
  }

  Future<bool> _confirmScriptExecution(String path) async {
    final kind = path.toLowerCase().endsWith('.php') ? 'PHP' : 'Python';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('要执行本机脚本吗？')),
        content: Text(
          context.t(
            '地址\n{path}\n\n拉取时会用本机 {kind} 解释器执行它，再把输出当播放列表解析。脚本能读你机器上的文件，请只在来源可信时继续。',
            {'path': path, 'kind': kind},
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.t('取消'))),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(context.t('执行并拉取'))),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final urlText = _url.text.trim();
    final willRunScript = !_isEditing && _localScriptPath(urlText) != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 4, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_isEditing ? context.t('编辑源') : context.t('添加源'),
                style: theme.textTheme.headlineSmall),
            const SizedBox(height: 16),
            TextField(
              controller: _url,
              enabled: !_isEditing,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.t('列表地址'),
                hintText: 'https://example.test/iptv.m3u',
                helperText: _isEditing
                    ? context.t('编辑时不可改地址：频道按地址归属')
                    : context.t('也可以填本机 .m3u / .py / .php 文件路径'),
              ),
            ),
            if (!_isEditing)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (AppState.supportsLocalScripts)
                      ActionChip(
                        avatar: const Icon(LucideIcons.folder_open, size: 18),
                        label: Text(context.t('选本地文件或脚本')),
                        onPressed: _busyImporting ? null : _pickLocalFile,
                      ),
                    ActionChip(
                      avatar: _busyImporting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.image, size: 18),
                      label: Text(_busyImporting
                          ? context.t('识别中…')
                          : context.t('从图片导入')),
                      onPressed: _busyImporting ? null : _importFromImage,
                    ),
                  ],
                ),
              ),
            if (willRunScript)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(Fluent.radiusCard),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.triangle_alert,
                        color: theme.colorScheme.onErrorContainer, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.t(
                            '保存后会在本机执行这个脚本取列表；如果它自己起 HTTP 服务，保存时会先问你要不要改成常驻服务。'),
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(
                labelText: context.t('显示名（可选）'),
                helperText:
                    _isEditing ? null : context.t('留空也行：拉取频道时会自动用列表标题或首个分组命名'),
                suffixIcon: _isEditing
                    ? null
                    : IconButton(
                        tooltip: context.t('读取列表自动取名字'),
                        onPressed:
                            _busyNaming || urlText.isEmpty ? null : _autoName,
                        icon: _busyNaming
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(LucideIcons.wand_sparkles, size: 20),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _headers,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: context.t('拉取列表时的请求头（可选）'),
                hintText:
                    'User-Agent: VLC/3.0.0\nReferer: https://example.test',
                helperText: context.t('只对这个源生效；全局请求头在「设置」页'),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                      onPressed: _busyFetching
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(context.t('取消'))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                      onPressed: _busyImporting || _busyFetching ? null : _save,
                      icon: _busyFetching
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.check, size: 18),
                      label: Text(_busyFetching
                          ? context.t('拉取中…')
                          : context.t('保存并拉取'))),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
