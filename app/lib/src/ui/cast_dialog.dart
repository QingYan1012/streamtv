/// 播放页的 DLNA 投屏面板：发现设备、投递当前地址、显示每一步的原始响应。
///
/// 面板不替用户决定「投哪一个源」——地址就是播放页此刻在播的那一条；
/// 投屏成功后由调用方暂停本机播放，避免电视和电脑同时出声。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../cast/dlna.dart';
import '../i18n.dart';

Future<void> showCastDialog(
  BuildContext context, {
  required String title,
  required Uri url,
  required Map<String, String> headers,
  DlnaDevice? activeDevice,
  int? autoCastIndex,
  Future<void> Function(DlnaDevice device)? onCasted,
  Future<void> Function()? onStopped,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _CastDialog(
      title: title,
      url: url,
      headers: headers,
      activeDevice: activeDevice,
      autoCastIndex: autoCastIndex,
      onCasted: onCasted,
      onStopped: onStopped,
    ),
  );
}

class _CastDialog extends StatefulWidget {
  const _CastDialog({
    required this.title,
    required this.url,
    required this.headers,
    required this.activeDevice,
    required this.autoCastIndex,
    required this.onCasted,
    required this.onStopped,
  });

  final String title;
  final Uri url;
  final Map<String, String> headers;
  final DlnaDevice? activeDevice;
  final int? autoCastIndex;
  final Future<void> Function(DlnaDevice device)? onCasted;
  final Future<void> Function()? onStopped;

  @override
  State<_CastDialog> createState() => _CastDialogState();
}

class _CastDialogState extends State<_CastDialog> {
  static const _surface = Color(0xFF191A1E);
  static const _line = Color(0xFF34353C);
  static const _red = Color(0xFFFF4A4F);
  static const _amber = Color(0xFFFFC66D);
  static const _dim = Color(0x99FFFFFF);

  List<DlnaDevice>? _devices;
  String? _discoveryError;
  bool _searching = false;
  DlnaDevice? _active;
  DlnaDevice? _sending;
  bool _stopping = false;
  DlnaCastResult? _result;
  String? _actionError;
  String? _expandedRawId;

  @override
  void initState() {
    super.initState();
    _active = widget.activeDevice;
    unawaited(_search());
  }

  Future<void> _search() async {
    if (_searching) return;
    setState(() {
      _searching = true;
      _devices = null;
      _discoveryError = null;
    });
    try {
      final found =
          await discoverDlnaRenderers(timeout: const Duration(seconds: 3));
      if (!mounted) return;
      setState(() {
        _devices = found;
        _searching = false;
      });
      final index = widget.autoCastIndex;
      if (index != null && found.isNotEmpty) {
        await _cast(found[index.clamp(0, found.length - 1)]);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _discoveryError = '$e';
        _searching = false;
      });
    }
  }

  Future<void> _cast(DlnaDevice device) async {
    if (_sending != null || _stopping || !device.canCast) return;
    setState(() {
      _sending = device;
      _result = null;
      _actionError = null;
    });
    final result =
        await castToDlna(device, url: widget.url, title: widget.title);
    if (!mounted) return;
    setState(() {
      _sending = null;
      _result = result;
      if (result.ok) _active = device;
      _actionError = result.ok ? null : (result.error ?? result.fault);
    });
    if (result.ok) {
      await widget.onCasted?.call(device);
    }
  }

  Future<void> _stop() async {
    final device = _active;
    if (device == null || _stopping) return;
    setState(() {
      _stopping = true;
      _result = null;
      _actionError = null;
    });
    final result = await stopDlna(device);
    if (!mounted) return;
    setState(() {
      _stopping = false;
      _result = result;
      if (result.ok) _active = null;
      _actionError = result.ok ? null : (result.error ?? result.fault);
    });
    if (result.ok) {
      await widget.onStopped?.call();
    }
  }

  Future<void> _copyRaw() async {
    final raw = _result?.raw;
    if (raw == null || raw.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
          content: Text(context.t('原始响应已复制')),
          duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).height;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 720, maxHeight: screen - 96),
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
              _header(context),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                  children: [
                    if (widget.headers.isNotEmpty) _headerWarning(),
                    if (_active != null) _activeBox(),
                    _sectionTitle(context.t('局域网渲染设备'),
                        trailing: _refreshButton()),
                    _deviceSection(),
                    if (_result != null) _resultSection(),
                    if (_actionError != null && _result == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(context.t('投屏失败'),
                            style: const TextStyle(color: _red)),
                      ),
                  ],
                ),
              ),
              _footer(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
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
                Text(context.t('投屏到电视'),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('${widget.title} · ${widget.url}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dim, fontSize: 11.5)),
              ],
            ),
          ),
          IconButton(
            tooltip: context.t('关闭'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(LucideIcons.x, color: Color(0xCCFFFFFF), size: 20),
          ),
        ],
      ),
    );
  }

  Widget _headerWarning() {
    final names = widget.headers.keys.take(4).join(' / ');
    final suffix = widget.headers.length > 4
        ? context.t(' 等 {count} 项', {'count': widget.headers.length})
        : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x1FFFC66D),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x4DFFC66D)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.triangle_alert, size: 16, color: _amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.t(
                  '这一路带有自定义请求头（{names}{suffix}）。DLNA 设备只会拿到地址，不会带上这些头；若电视黑屏或报错，请换一路免鉴权的源再投。',
                  {'names': names, 'suffix': suffix}),
              style:
                  const TextStyle(color: _amber, fontSize: 11.5, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _activeBox() {
    final device = _active!;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0x1FFF4A4F),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x66FF4A4F)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.cast, size: 20, color: _red),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.t('正在投屏到 {name}', {'name': device.name}),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                    context.t('{host} · 本机已暂停播放', {'host': device.host}),
                    style: const TextStyle(color: _dim, fontSize: 11)),
              ],
            ),
          ),
          if (_stopping)
            const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2))
          else
            TextButton(
              onPressed: () => unawaited(_stop()),
              style: TextButton.styleFrom(foregroundColor: _red),
              child: Text(context.t('停止投屏')),
            ),
        ],
      ),
    );
  }

  Widget _refreshButton() {
    return IconButton(
      tooltip: context.t('重新搜索'),
      visualDensity: VisualDensity.compact,
      onPressed: _searching ? null : () => unawaited(_search()),
      icon: _searching
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(LucideIcons.refresh_cw,
              size: 17, color: Color(0xCCFFFFFF)),
    );
  }

  Widget _sectionTitle(String text, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Row(
        children: [
          Text(text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600)),
          const Spacer(),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _deviceSection() {
    if (_searching) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Row(
          children: [
            const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(context.t('正在搜索 MediaRenderer（发出 M-SEARCH 后等 3 秒）…'),
                  style: const TextStyle(color: _dim, fontSize: 11.5)),
            ),
          ],
        ),
      );
    }
    if (_discoveryError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
            context.t('搜索失败：{error}', {'error': _discoveryError}),
            style: const TextStyle(color: _amber, fontSize: 11.5)),
      );
    }
    final devices = _devices ?? const [];
    if (devices.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0x0DFFFFFF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0x1AFFFFFF)),
        ),
        child: Text(
          context.t(
              '没有找到可投屏的设备。确认电视 / 盒子与本机在同一网段，并在电视上打开「投屏接收」或「DLNA 渲染器」后再刷新。'),
          style: const TextStyle(color: _dim, fontSize: 11.5, height: 1.5),
        ),
      );
    }
    return Column(
      children: [
        for (final device in devices) _deviceTile(device),
      ],
    );
  }

  Widget _deviceTile(DlnaDevice device) {
    final sending = _sending == device;
    final isActive = _active?.id == device.id;
    final expanded = _expandedRawId == device.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: isActive ? const Color(0x1FFF4A4F) : const Color(0x0DFFFFFF),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: device.canCast && _sending == null && !_stopping
              ? () => unawaited(_cast(device))
              : null,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0x14FFFFFF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(LucideIcons.tv,
                          size: 18, color: Color(0xCCFFFFFF)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(device.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                              ),
                              if (!device.canCast) ...[
                                const SizedBox(width: 8),
                                Text(context.t('不可投屏'),
                                    style: const TextStyle(
                                        color: _amber, fontSize: 10.5)),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (device.modelName.isNotEmpty) device.modelName,
                              device.host,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _dim, fontSize: 11),
                          ),
                          if (device.descriptionError != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(device.descriptionError!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: _amber, fontSize: 10.5)),
                            )
                          else
                            Text(device.controlPath,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Color(0x66FFFFFF), fontSize: 10.5)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: expanded
                          ? context.t('收起原始报文')
                          : context.t('原始发现与描述报文'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(
                          () => _expandedRawId = expanded ? null : device.id),
                      icon: Icon(
                          expanded ? LucideIcons.chevron_up : LucideIcons.info,
                          size: 16,
                          color: const Color(0x99FFFFFF)),
                    ),
                    if (sending)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2)),
                      )
                    else if (isActive)
                      const Icon(LucideIcons.circle_check,
                          size: 19, color: _red)
                    else
                      Icon(
                          device.canCast
                              ? LucideIcons.chevron_right
                              : LucideIcons.circle_slash,
                          size: 17,
                          color: const Color(0x66FFFFFF)),
                  ],
                ),
              ),
              if (expanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: _RawBox(text: _rawDevice(device)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _rawDevice(DlnaDevice device) {
    final headers = device.ssdpHeaders.entries
        .map((entry) => '${entry.key.toUpperCase()}: ${entry.value}')
        .join('\n');
    final description =
        device.descriptionXml.isEmpty ? '（没有读到设备描述）' : device.descriptionXml;
    return '--- SSDP 回应 ---\n$headers\n\n'
        '--- 解析结果 ---\n'
        'CONTROL: ${device.controlPath.isEmpty ? '（无）' : device.controlPath}\n'
        'SERVICE: ${device.serviceType}\n\n'
        '--- 设备描述 ---\n$description';
  }

  Widget _resultSection() {
    final result = _result!;
    final ok = result.ok;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ok ? LucideIcons.circle_check : LucideIcons.circle_x,
                  size: 16, color: ok ? const Color(0xFF5BD6A0) : _red),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ok
                      ? context.t('投递成功 · {summary}',
                          {'summary': result.summary})
                      : context.t('投递失败 · {detail}', {
                          'detail':
                              result.error ?? result.fault ?? result.summary,
                        }),
                  style: TextStyle(
                      color: ok ? Colors.white : _red,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: context.t('复制原始响应'),
                visualDensity: VisualDensity.compact,
                onPressed:
                    result.raw.isEmpty ? null : () => unawaited(_copyRaw()),
                icon: const Icon(LucideIcons.clipboard_copy,
                    size: 15, color: Color(0x99FFFFFF)),
              ),
            ],
          ),
          if (result.raw.isNotEmpty) _RawBox(text: result.raw, maxHeight: 190),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _line)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.t('SSDP 发现 · 投屏后本机暂停播放，停止投屏时恢复'),
              style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 10.5),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text(context.t('关闭')),
          ),
        ],
      ),
    );
  }
}

class _RawBox extends StatelessWidget {
  const _RawBox({required this.text, this.maxHeight = 170});

  final String text;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF101114),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF2A2B31)),
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          text,
          style: const TextStyle(
              color: Color(0xB3FFFFFF),
              fontSize: 10.5,
              height: 1.4,
              fontFamily: 'monospace'),
        ),
      ),
    );
  }
}
