import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import 'fluent.dart';

/// 频道缩略图：有台标先用台标，开启实时预览时再补一帧直播画面。
class ChannelThumb extends StatefulWidget {
  const ChannelThumb({
    super.key,
    required this.state,
    required this.channel,
    required this.headers,
    required this.livePreview,
    this.logoCandidates = const [],
    this.width = 128,
    this.height = 72,
  });

  final AppState state;
  final StreamChannel channel;
  final Map<String, String> headers;
  final bool livePreview;
  final List<String> logoCandidates;
  final double width;
  final double height;

  @override
  State<ChannelThumb> createState() => _ChannelThumbState();
}

class _ChannelThumbState extends State<ChannelThumb> {
  /// 记录已确认加载失败的台标地址，避免快速滑动时对死链重复发起网络请求。
  static final Set<String> _failedLogos = <String>{};

  File? _shot;
  Timer? _settle;
  Timer? _logoDefer;
  var _loading = false;
  var _logoReady = false;

  @override
  void initState() {
    super.initState();
    if (widget.livePreview) {
      _settle = Timer(const Duration(milliseconds: 400), _request);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_logoReady) _scheduleLogoLoad();
  }

  @override
  void didUpdateWidget(ChannelThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channel.logo != widget.channel.logo ||
        oldWidget.logoCandidates.length != widget.logoCandidates.length) {
      _logoDefer?.cancel();
      _logoReady = false;
      _scheduleLogoLoad();
    }
    if (oldWidget.channel.url != widget.channel.url ||
        oldWidget.livePreview != widget.livePreview) {
      _settle?.cancel();
      if (widget.livePreview) {
        _settle = Timer(const Duration(milliseconds: 400), _request);
      }
    }
  }

  String? _activeLogo() {
    for (final url in widget.logoCandidates) {
      if (url.isNotEmpty && !_failedLogos.contains(url)) return url;
    }
    final single = widget.channel.logo;
    if (single != null && single.isNotEmpty && !_failedLogos.contains(single)) {
      return single;
    }
    return null;
  }

  void _scheduleLogoLoad() {
    final logo = _activeLogo();
    if (logo == null) return;
    if (!Scrollable.recommendDeferredLoadingForContext(context)) {
      _logoReady = true;
      return;
    }
    // 快速惯性滑动时延迟 120ms 再加载台标，跳过一闪而过的条目。
    _logoDefer?.cancel();
    _logoDefer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || _logoReady) return;
      setState(() => _logoReady = true);
    });
  }

  void _markLogoFailed(String url) {
    if (_failedLogos.length > 4000) _failedLogos.clear();
    _failedLogos.add(url);
    if (_activeLogo() != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _request() async {
    if (!widget.livePreview || _shot != null) return;
    setState(() => _loading = true);
    try {
      await widget.state.previews
          .snapshot(widget.channel, headers: widget.headers);
      final file = await widget.state.previews.readCached(widget.channel);
      if (!mounted) return;
      setState(() {
        _shot = file;
        _loading = false;
      });
    } on Object {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    _logoDefer?.cancel();
    if (widget.livePreview) {
      widget.state.previews.cancel(widget.channel.url.toString());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shot = _shot;
    final logo = _activeLogo();
    final hasLogo = logo != null;
    const logoHeaders = {'User-Agent': 'Mozilla/5.0'};
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Fluent.radiusCard),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (shot != null)
                  Image.file(shot, fit: BoxFit.cover, gaplessPlayback: true)
                else if (hasLogo && _logoReady)
                  CachedNetworkImage(
                    imageUrl: logo,
                    httpHeaders: logoHeaders,
                    memCacheHeight: 96,
                    filterQuality: FilterQuality.low,
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                    fit: BoxFit.contain,
                    errorWidget: (_, url, ___) {
                      _markLogoFailed(url);
                      return const Icon(LucideIcons.tv, size: 22);
                    },
                  )
                else
                  const Icon(LucideIcons.tv, size: 24),
                // 预览帧一盖上来就认不出是哪台了，台标改当角标留在下沿。
                if (shot != null && hasLogo && _logoReady)
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: SizedBox(
                        width: 26,
                        height: 18,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surface
                                .withValues(alpha: .82),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: CachedNetworkImage(
                              imageUrl: logo,
                              httpHeaders: logoHeaders,
                              memCacheHeight: 48,
                              filterQuality: FilterQuality.low,
                              fadeInDuration: Duration.zero,
                              fadeOutDuration: Duration.zero,
                              fit: BoxFit.contain,
                              errorWidget: (_, url, ___) {
                                _markLogoFailed(url);
                                return const SizedBox.shrink();
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_loading)
                  const Center(
                      child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
