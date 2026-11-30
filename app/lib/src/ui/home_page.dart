// 首页：参考 Infuse / APTV / 央视频的影院级媒体首页布局——
// 顶部 Hero 焦点横幅 + 收藏/推荐频道横滑墙 + 继续观看 + 媒体库概览 + 最近播放。
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../app_state.dart';
import '../i18n.dart';
import 'brand_logo.dart';
import 'fluent.dart';
import 'format.dart';
import 'history_page.dart';
import 'player_page.dart';
import 'skin.dart';

/// 首页能跳去的目的地，由外壳负责翻译成真正的页面。
enum HomeTarget {
  channels,
  guide,
  sources,
  settings
}

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.state,
    required this.go,
    required this.onOpenPlayer,
  });

  final AppState state;
  final void Function(HomeTarget) go;

  /// 进入播放页；由外壳给出，因为它才知道导航栈。
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(
              Fluent.gapLg, Fluent.gapSm, Fluent.gapLg, 96),
          children: [
            _HeroSpotlight(
              state: state,
              go: go,
              onOpenPlayer: onOpenPlayer,
            ),
            const SizedBox(height: Fluent.gapXl),
            _ChannelShelf(
              state: state,
              go: go,
              onOpenPlayer: onOpenPlayer,
            ),
            const SizedBox(height: Fluent.gapXl),
            _RecentWatching(state: state, go: go),
            const SizedBox(height: Fluent.gapXl),
            _LibraryStats(state: state, go: go),
            const SizedBox(height: Fluent.gapXl),
            _QuickActions(state: state, go: go),
          ],
        );
      },
    );
  }
}

/// 顶部 Hero 焦点横幅：正在播时展示当前台、节目进度与一键进入播放页；
/// 未播放时展示影院级欢迎卡与快速起播/订阅入口。
class _HeroSpotlight extends StatelessWidget {
  const _HeroSpotlight({
    required this.state,
    required this.go,
    required this.onOpenPlayer,
  });

  final AppState state;
  final void Function(HomeTarget) go;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    final isDark = theme.brightness == Brightness.dark;
    final channel = state.playback.channel;
    final stored = state.playing;
    final current = stored == null ? null : state.current(stored);
    final info = state.playback.mediaInfo;

    final heroGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: isDark
          ? [
              Color.lerp(scheme.surfaceContainerHigh, scheme.primary, 0.22)!,
              scheme.surfaceContainer,
              Color.lerp(scheme.surfaceContainerLow, scheme.secondary, 0.10)!,
            ]
          : [
              Color.lerp(scheme.surfaceContainerHigh, scheme.primary, 0.10)!,
              scheme.surfaceContainerLow,
              Color.lerp(scheme.surfaceContainer, scheme.primary, 0.04)!,
            ],
    );

    if (channel == null) {
      final hasChannels = state.channels.isNotEmpty;
      return Container(
        decoration: BoxDecoration(
          gradient: heroGradient,
          borderRadius: BorderRadius.circular(skin.radiusCard + 4),
          border: Border.all(
            color: scheme.primary.withValues(alpha: isDark ? 0.28 : 0.18),
          ),
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withValues(alpha: isDark ? 0.14 : 0.08),
              blurRadius: 28,
              spreadRadius: -8,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        padding: const EdgeInsets.all(Fluent.gapXl),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 540;
            final infoBlock = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const StreamTvLogo(size: 16),
                      const SizedBox(width: 6),
                      Text(
                        hasChannels
                            ? context.t('媒体库已就绪')
                            : context.t('欢迎使用 StreamTV'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  hasChannels
                      ? context.t('准备就绪 · {count} 个直播频道',
                          {'count': state.channels.length})
                      : context.t('打造你的跨平台专属电视中心'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  hasChannels
                      ? context.t('支持 M3U/IPTV 订阅、XMLTV 节目单、7 天回看、多路自动换源与 DLNA 投屏。')
                      : context.t('先添加 M3U 订阅地址、扫描二维码或接入 GitHub 仓库源，即刻开启高清直播体验。'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            );

            final actions = Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (hasChannels)
                  FilledButton.icon(
                    onPressed: () async {
                      await state.play(state.channels.first);
                      if (context.mounted) onOpenPlayer();
                    },
                    icon: const Icon(LucideIcons.play, size: 17),
                    label: Text(context.t('立即播放')),
                  )
                else
                  FilledButton.icon(
                    onPressed: () => go(HomeTarget.sources),
                    icon: const Icon(LucideIcons.plus, size: 17),
                    label: Text(context.t('添加订阅源')),
                  ),
                OutlinedButton.icon(
                  onPressed: () => go(HomeTarget.channels),
                  icon: const Icon(LucideIcons.layout_grid, size: 16),
                  label: Text(context.t('浏览频道墙')),
                ),
              ],
            );

            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  infoBlock,
                  const SizedBox(height: Fluent.gapLg),
                  actions,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: infoBlock),
                const SizedBox(width: Fluent.gapXl),
                actions,
              ],
            );
          },
        ),
      );
    }

    final total =
        current == null ? 0 : current.stop.difference(current.start).inSeconds;
    final done = current == null || total <= 0
        ? null
        : (DateTime.now().difference(current.start).inSeconds / total)
            .clamp(0.0, 1.0);

    return Container(
      decoration: BoxDecoration(
        gradient: heroGradient,
        borderRadius: BorderRadius.circular(skin.radiusCard + 4),
        border: Border.all(
          color: scheme.primary.withValues(alpha: isDark ? 0.35 : 0.22),
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: isDark ? 0.18 : 0.10),
            blurRadius: 30,
            spreadRadius: -8,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(Fluent.gapLg + 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 460;
          final logo = Container(
            width: 64,
            height: 44,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0x33FFFFFF)
                  : const Color(0xCCFFFFFF),
              borderRadius: BorderRadius.circular(skin.radiusControl + 2),
              border: Border.all(color: skin.hairline),
            ),
            child: channel.logo != null && channel.logo!.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: channel.logo!,
                    memCacheWidth: 128,
                    memCacheHeight: 128,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) =>
                        Icon(LucideIcons.tv, color: scheme.primary, size: 22),
                  )
                : Icon(LucideIcons.tv, color: scheme.primary, size: 22),
          );

          final meta = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (state.playback.isLive
                              ? const Color(0xFFE62129)
                              : scheme.primary)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: state.playback.isLive
                                ? const Color(0xFFE62129)
                                : scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          state.playback.isLive ? 'LIVE' : context.t('点播'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: state.playback.isLive
                                ? const Color(0xFFFF4A4F)
                                : scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                current != null
                    ? context.t('正在播：{title}', {'title': current.title})
                    : (info.isEmpty ? context.t('实时流媒体播放中') : info.summary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (done != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: done,
                    minHeight: 4,
                    backgroundColor:
                        scheme.onSurface.withValues(alpha: 0.10),
                  ),
                ),
              ],
            ],
          );

          final controls = Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: state.playback.isPlaying
                    ? context.t('暂停')
                    : context.t('继续'),
                onPressed: () => state.playback.isPlaying
                    ? state.playback.pause()
                    : state.playback.resume(),
                icon: Icon(
                  state.playback.isPlaying
                      ? LucideIcons.pause
                      : LucideIcons.play,
                  size: 18,
                ),
              ),
              IconButton.outlined(
                tooltip: context.t('停止播放'),
                onPressed: state.stopPlayback,
                icon: const Icon(LucideIcons.square_stop, size: 18),
              ),
              FilledButton.icon(
                onPressed: onOpenPlayer,
                icon: const Icon(LucideIcons.expand, size: 16),
                label: Text(context.t('全屏观看')),
              ),
            ],
          );

          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    logo,
                    const SizedBox(width: Fluent.gapMd),
                    Expanded(child: meta),
                  ],
                ),
                const SizedBox(height: Fluent.gapMd),
                Align(alignment: Alignment.centerRight, child: controls),
              ],
            );
          }
          return Row(
            children: [
              logo,
              const SizedBox(width: Fluent.gapLg),
              Expanded(child: meta),
              const SizedBox(width: Fluent.gapLg),
              controls,
            ],
          );
        },
      ),
    );
  }
}

/// 频道推荐墙：优先展示收藏频道，无收藏时取列表前几台。
class _ChannelShelf extends StatelessWidget {
  const _ChannelShelf({
    required this.state,
    required this.go,
    required this.onOpenPlayer,
  });

  final AppState state;
  final void Function(HomeTarget) go;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final favs = state.channels.where((c) => c.isFavorite).toList();
    final hasFavs = favs.isNotEmpty;
    final items = (hasFavs ? favs : state.channels).take(12).toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return _Section(
      title: hasFavs ? context.t('我的收藏') : context.t('快速选台'),
      trailing: TextButton(
        onPressed: () => go(HomeTarget.channels),
        child: Text(context.t('全部频道')),
      ),
      child: SizedBox(
        height: 118,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: Fluent.gapSm + 2),
          itemBuilder: (context, index) => _QuickChannelCard(
            item: items[index],
            state: state,
            onOpenPlayer: onOpenPlayer,
          ),
        ),
      ),
    );
  }
}

class _QuickChannelCard extends StatefulWidget {
  const _QuickChannelCard({
    required this.item,
    required this.state,
    required this.onOpenPlayer,
  });

  final StoredChannel item;
  final AppState state;
  final VoidCallback onOpenPlayer;

  @override
  State<_QuickChannelCard> createState() => _QuickChannelCardState();
}

class _QuickChannelCardState extends State<_QuickChannelCard> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    final item = widget.item;
    final epg = widget.state.current(item);
    final playing = widget.state.playing?.urlKey == item.urlKey;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Fluent.fast,
        width: 196,
        decoration: BoxDecoration(
          color: playing
              ? scheme.primaryContainer.withValues(alpha: 0.45)
              : _hover
                  ? scheme.surfaceContainerHighest
                  : scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(skin.radiusCard),
          border: Border.all(
            color: playing
                ? scheme.primary
                : _hover
                    ? scheme.primary.withValues(alpha: 0.45)
                    : skin.hairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            await widget.state.play(item);
            if (context.mounted) widget.onOpenPlayer();
          },
          child: Padding(
            padding: const EdgeInsets.all(Fluent.gapMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 26,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: item.channel.logo != null &&
                              item.channel.logo!.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: item.channel.logo!,
                              memCacheWidth: 96,
                              memCacheHeight: 96,
                              fit: BoxFit.contain,
                              errorWidget: (_, __, ___) => Icon(
                                LucideIcons.tv,
                                size: 14,
                                color: scheme.onSurfaceVariant,
                              ),
                            )
                          : Icon(
                              LucideIcons.tv,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                    ),
                    const Spacer(),
                    if (item.isFavorite)
                      Icon(
                        LucideIcons.star,
                        size: 13,
                        color: scheme.primary,
                      ),
                  ],
                ),
                const Spacer(),
                Text(
                  item.channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  epg?.title ?? (item.channel.group ?? context.t('直播频道')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 最近观看：统一展示播过的频道与续播进度，按台名去重避免重复卡片。
class _RecentWatching extends StatelessWidget {
  const _RecentWatching({required this.state, required this.go});

  final AppState state;
  final void Function(HomeTarget) go;

  @override
  Widget build(BuildContext context) {
    final items = _dedupedHistory(state.history).take(10).toList(growable: false);
    return _Section(
      title: context.t('最近观看'),
      trailing: items.isEmpty
          ? null
          : TextButton(
              onPressed: () => _showHistorySheet(context, state),
              child: Text(context.t('查看全部'))),
      child: items.isEmpty
          ? _Hint(
              icon: LucideIcons.rotate_ccw_clock,
              text: context.t('播过的频道、回看或点播内容会出现在这里，点一下接着上次位置继续。'),
              action: state.channels.isEmpty
                  ? null
                  : TextButton(
                      onPressed: () => go(HomeTarget.channels),
                      child: Text(context.t('去挑一台'))),
            )
          : SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(width: Fluent.gapSm + 2),
                itemBuilder: (context, index) => RepaintBoundary(
                  child: _ResumeCard(item: items[index], state: state),
                ),
              ),
            ),
    );
  }
}

List<PlayHistoryRecord> _dedupedHistory(List<PlayHistoryRecord> history) {
  final seen = <String>{};
  final result = <PlayHistoryRecord>[];
  for (final item in history) {
    final key = '${item.kind}|${item.name.trim().toLowerCase()}';
    if (seen.add(key)) {
      result.add(item);
    }
  }
  return result;
}

Future<void> _showHistorySheet(BuildContext context, AppState state) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.78,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 16, 8),
            child: Row(
              children: [
                Text(
                  sheetContext.t('全部播放记录'),
                  style: Theme.of(sheetContext)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  tooltip: sheetContext.t('关闭'),
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: HistoryPage(state: state)),
        ],
      ),
    ),
  );
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.item, required this.state});

  final PlayHistoryRecord item;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fraction = progressFraction(item);
    return SizedBox(
      width: 236,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            await state.playHistoryItem(item);
            if (context.mounted) await openPlayer(context, state);
          },
          child: Padding(
            padding: const EdgeInsets.all(Fluent.gapMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.kind == 'local'
                                ? LucideIcons.file_video_camera
                                : LucideIcons.tv,
                            size: 12,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            dayLabel(item.lastPlayedAt, DateTime.now()),
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Icon(LucideIcons.play,
                        size: 14, color: scheme.onSurfaceVariant),
                  ],
                ),
                const Spacer(),
                Text(item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(formatProgress(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
                if (fraction != null) ...[
                  const SizedBox(height: Fluent.gapSm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child:
                        LinearProgressIndicator(value: fraction, minHeight: 3.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 库数量：一眼看清源、频道、记录和节目单各有多少，点卡片跳到对应页。
class _LibraryStats extends StatelessWidget {
  const _LibraryStats({required this.state, required this.go});

  final AppState state;
  final void Function(HomeTarget) go;

  @override
  Widget build(BuildContext context) {
    final tiles = <_StatTile>[
      _StatTile(context.t('订阅源'), state.sources.length, LucideIcons.database,
          const Color(0xFF38BDF8), () => go(HomeTarget.sources)),
      _StatTile(context.t('频道'), state.channels.length, LucideIcons.tv,
          const Color(0xFF818CF8), () => go(HomeTarget.channels)),
      _StatTile(context.t('播放记录'), state.history.length,
          LucideIcons.rotate_ccw_clock, const Color(0xFF34D399),
          () => _showHistorySheet(context, state)),
      _StatTile(context.t('节目单'), state.epg.programmeCount,
          LucideIcons.calendar_days, const Color(0xFFFBBF24),
          () => go(HomeTarget.guide)),
    ];
    return _Section(
      title: context.t('媒体库概览'),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / 196).floor().clamp(2, 6);
          return GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: columns,
            mainAxisSpacing: Fluent.gapSm,
            crossAxisSpacing: Fluent.gapSm,
            childAspectRatio: context.skin.isYangshipin ? 2.25 : 1.75,
            children: [for (final tile in tiles) tile],
          );
        },
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.label, this.value, this.icon, this.tint, this.onTap);

  final String label;
  final int value;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Fluent.gapMd, vertical: Fluent.gapSm),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: tint),
              ),
              const SizedBox(width: Fluent.gapMd),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        )),
                    const SizedBox(height: 2),
                    Text(
                      '$value',
                      style: (theme.textTheme.headlineSmall ??
                              const TextStyle(fontSize: 22))
                          .copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 常用动作：刷新源、抓节目单、开设置。忙的时候按钮自己禁用，不用额外提示。
class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.state, required this.go});

  final AppState state;
  final void Function(HomeTarget) go;

  @override
  Widget build(BuildContext context) {
    final fetched = state.epgFetchedAt;
    return _Section(
      title: context.t('常用动作'),
      trailing: fetched == null
          ? null
          : Text(context.t('节目单更新于 {time}', {'time': formatClock(fetched)}),
              style: Theme.of(context).textTheme.bodySmall),
      child: Wrap(
        spacing: Fluent.gapSm,
        runSpacing: Fluent.gapSm,
        children: [
          FilledButton.tonalIcon(
            onPressed: state.busy ? null : state.refreshAll,
            icon: const Icon(LucideIcons.refresh_cw, size: 16),
            label: Text(context.t('刷新全部源')),
          ),
          FilledButton.tonalIcon(
            onPressed: state.busy ? null : state.refreshEpg,
            icon: const Icon(LucideIcons.calendar_search, size: 16),
            label: Text(context.t('抓取节目单')),
          ),
          OutlinedButton.icon(
            onPressed: () => go(HomeTarget.settings),
            icon: const Icon(LucideIcons.sliders_horizontal, size: 16),
            label: Text(context.t('设置')),
          ),
        ],
      ),
    );
  }
}

/// 区块外壳：一个标题加一行可选的右侧动作，内容自绘。
class _Section extends StatelessWidget {
  const _Section({required this.title, this.trailing, required this.child});

  final String title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Fluent.gapSm + 2),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    if (context.skin.isYangshipin) ...[
                      Container(
                        width: 3,
                        height: 16,
                        decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(2)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: FluentType.section(theme.textTheme).copyWith(
                              fontSize: 16,
                              fontWeight: context.skin.isYangshipin
                                  ? FontWeight.w700
                                  : FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
        child,
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    return Container(
      padding: const EdgeInsets.all(Fluent.gapMd),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(skin.radiusCard),
        border: Border.all(color: skin.hairline),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: Fluent.gapMd),
          Expanded(
              child: Text(text,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant))),
          if (action != null) action!,
        ],
      ),
    );
  }
}
