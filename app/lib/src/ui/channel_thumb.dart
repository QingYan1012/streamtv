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
    this.width = 128,
    this.height = 72,
  });

  final AppState state;
  final StreamChannel channel;
  final Map<String, String> headers;
  final bool livePreview;
  final double width;
  final double height;

  @override
  State<ChannelThumb> createState() => _ChannelThumbState();
}

class _ChannelThumbState extends State<ChannelThumb> {
  File? _shot;
  Timer? _settle;
  var _loading = false;

  @override
  void initState() {
    super.initState();
    // 列表滚动很快，延迟取帧避免为划过的条目起流。
    _settle = Timer(const Duration(milliseconds: 400), _request);
  }

  @override
  void didUpdateWidget(ChannelThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channel.url != widget.channel.url ||
        oldWidget.livePreview != widget.livePreview) {
      _settle?.cancel();
      _settle = Timer(const Duration(milliseconds: 400), _request);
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
    widget.state.previews.cancel(widget.channel.url.toString());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shot = _shot;
    final logo = widget.channel.logo;
    final hasLogo = logo != null && logo.isNotEmpty;
    return ClipRRect(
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
              else if (hasLogo)
                CachedNetworkImage(
                    imageUrl: logo,
                    memCacheWidth: 128,
                    memCacheHeight: 128,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) => const SizedBox.shrink())
              else
                const Icon(LucideIcons.tv, size: 26),
              // 预览帧一盖上来就认不出是哪台了，台标改当角标留在下沿。
              if (shot != null && hasLogo)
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
                              memCacheWidth: 128,
                              memCacheHeight: 128,
                              fit: BoxFit.contain,
                              errorWidget: (_, __, ___) =>
                                  const SizedBox.shrink()),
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
    );
  }
}
