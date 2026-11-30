/// 播放页的换源面板：把这一台在全部启用源里的同名路摊开，点一路立即切过去。
library;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';

/// 换源面板带出来的选择：哪一路，以及要不要顺手记成以后默认。
class SourcePick {
  const SourcePick(this.route, {required this.asDefault});

  final StoredChannel route;
  final bool asDefault;
}

Future<SourcePick?> showPlayerSourceDialog(
  BuildContext context, {
  required AppState state,
  required StoredChannel current,
}) =>
    showDialog<SourcePick>(
      context: context,
      barrierColor: const Color(0x8A000000),
      builder: (_) => _SourceDialog(state: state, current: current),
    );

class _SourceDialog extends StatefulWidget {
  const _SourceDialog({required this.state, required this.current});

  final AppState state;
  final StoredChannel current;

  @override
  State<_SourceDialog> createState() => _SourceDialogState();
}

class _SourceDialogState extends State<_SourceDialog> {
  late final Future<List<StoredChannel>> _routes =
      widget.state.routesForChannel(widget.current);
  var _asDefault = false;

  static const _surface = Color(0xFF191A1E);
  static const _line = Color(0xFF34353C);
  static const _red = Color(0xFFFF4A4F);

  @override
  Widget build(BuildContext context) {
    final name = widget.current.channel.name;
    final screen = MediaQuery.sizeOf(context).height;
    final maxList = (screen - 300).clamp(120.0, 380.0);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 620, maxHeight: screen - 96),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF2E2F36)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x99000000), blurRadius: 32, spreadRadius: -8),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 10, 8),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 20,
                      decoration: BoxDecoration(
                          color: _red, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.t('换源'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700)),
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Color(0xB3FFFFFF), fontSize: 12)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.t('关闭'),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Symbols.close_rounded,
                          color: Color(0xCCFFFFFF), size: 20),
                    ),
                  ],
                ),
              ),
              FutureBuilder<List<StoredChannel>>(
                future: _routes,
                builder: (context, snapshot) {
                  final routes = snapshot.data;
                  final loading =
                      snapshot.connectionState != ConnectionState.done &&
                          routes == null;
                  if (loading) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
                      child: Row(
                        children: [
                          const SizedBox(
                              width: 20,
                              height: 20,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.2)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(context.t('正在查这一台在启用源里的其他同名路…'),
                                style: const TextStyle(
                                    color: Color(0x99FFFFFF), fontSize: 11.5)),
                          ),
                        ],
                      ),
                    );
                  }
                  if (routes == null) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
                      child: Text(
                          context.t('查不到这一台的来源：{error}',
                              {'error': snapshot.error}),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Color(0xB3FFFFFF), fontSize: 12)),
                    );
                  }
                  final listHeight =
                      routes.length > 5 ? maxList : routes.length * 86.0;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            routes.length > 1
                                ? context.t(
                                    '共 {count} 路。点一路立即换过去；收藏、记录与字幕仍按这一台记。',
                                    {'count': routes.length})
                                : context.t('其他启用的源里没有这一台的同名路，目前只有这一路。'),
                            style: const TextStyle(
                                color: Color(0x99FFFFFF),
                                fontSize: 11.5,
                                height: 1.5),
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: listHeight),
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          itemCount: routes.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) => _SourceTile(
                            state: widget.state,
                            current: widget.current,
                            route: routes[index],
                            index: index,
                            onTap: () => Navigator.of(context).pop(SourcePick(
                                routes[index],
                                asDefault: _asDefault)),
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: _line),
                      CheckboxListTile(
                        dense: true,
                        value: _asDefault,
                        onChanged: (value) =>
                            setState(() => _asDefault = value ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: _red,
                        title: Text(context.t('以后默认走选中的这一路'),
                            style: const TextStyle(
                                color: Color(0xE6FFFFFF), fontSize: 13)),
                        subtitle: Text(
                          context.t('只改「同名合并」这一行默认播哪一路，不改订阅里的地址'),
                          style: const TextStyle(
                              color: Color(0x80FFFFFF), fontSize: 11),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xCCFFFFFF)),
                              child: Text(context.t('取消')),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.state,
    required this.current,
    required this.route,
    required this.index,
    required this.onTap,
  });

  final AppState state;
  final StoredChannel current;
  final StoredChannel route;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isCurrent =
        route.playable.url.toString() == current.playable.url.toString();
    final source = state.sourceNames[route.sourceId] ?? route.channel.url.host;
    final key = channelMergeKey(current.channel.name);
    final isDefault = state.routePrefs[key] == route.urlKey;
    final probe = state.channelProbe[route.urlKey];
    final quality = qualityLabelOf(route.channel.name);
    final group = route.channel.group == null
        ? context.t('未分组')
        : state.groupLabel(route.channel.group);
    final detail = [
      group,
      if (quality != null) quality,
      if (route.fixedUrl != null) context.t('已改地址'),
    ].join(' · ');
    return Material(
      color: isCurrent ? const Color(0x33FF4A4F) : const Color(0xFF23242A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(
            color:
                isCurrent ? const Color(0xFFFF4A4F) : const Color(0xFF34353C)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: const Color(0x14FFFFFF),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  (index + 1).toString().padLeft(2, '0'),
                  style: const TextStyle(
                      color: Color(0x66FFFFFF),
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(source,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Color(0xF2FFFFFF),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600)),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 6),
                          _SourceTag(context.t('正在播'),
                              color: const Color(0xFFFF4A4F)),
                        ],
                        if (isDefault) ...[
                          const SizedBox(width: 6),
                          _SourceTag(context.t('默认'),
                              color: const Color(0xFF64B5F6)),
                        ],
                        if (probe != null) ...[
                          const SizedBox(width: 6),
                          Tooltip(
                            message: probe.ok
                                ? context.t('抽检通过：拿到 {bytes} 字节',
                                    {'bytes': probe.bytes})
                                : (probe.error ?? context.t('抽检没通过')),
                            child: _SourceTag(
                                probe.ok
                                    ? context.t('抽检通过')
                                    : context.t('抽检不通'),
                                color: probe.ok
                                    ? const Color(0xFF4CAF6D)
                                    : const Color(0xFFE2554F)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        route.channel.name,
                        detail,
                      ].where((value) => value.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Color(0x99FFFFFF), fontSize: 11.5),
                    ),
                    const SizedBox(height: 2),
                    Text(route.playable.url.toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Color(0x73FFFFFF),
                            fontSize: 10.5,
                            fontFeatures: [FontFeature.tabularFigures()])),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                isCurrent
                    ? Symbols.check_circle_rounded
                    : Symbols.chevron_right_rounded,
                size: 17,
                color: isCurrent
                    ? const Color(0xFFFF4A4F)
                    : const Color(0x66FFFFFF),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceTag extends StatelessWidget {
  const _SourceTag(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 1, 4, 1),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 9.5, fontWeight: FontWeight.w600)),
      ),
    );
  }
}
