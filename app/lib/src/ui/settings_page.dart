// 设置页：全局请求头、外观、开机自启，以及本机脚本订阅的运行条件。
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../system/startup.dart';
import 'app_lock.dart';
import 'config_backup.dart';
import 'fluent.dart';
import 'skin.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _userAgent =
      TextEditingController(text: _uaOf(widget.state.globalHeaders));
  late final TextEditingController _other = TextEditingController(
      text: formatHeaderLines(_withoutUa(widget.state.globalHeaders)));

  /// 源列表目录：只显示设置里存的值，留空表示用默认目录。
  late final TextEditingController _sourceDir =
      TextEditingController(text: widget.state.sourcesDirectory);

  String _sourceHint = AppStrings.current.t('留空则存到应用数据目录下的 playlists');

  /// 取证用：值就是滚过去的像素，给了才建控制器。静态截图只能拍到视口内的分区，
  /// 长页面中间的分区要靠这个偏移滚出来。
  static final double? _scrollTo =
      switch ((Platform.environment['STREAMTV_UI_SCROLL'] ?? '').trim()) {
    '' => null,
    final raw => double.tryParse(raw) ?? 1e5,
  };

  final ScrollController? _scroll = _scrollTo == null
      ? null
      : ScrollController(initialScrollOffset: _scrollTo!);

  @override
  void initState() {
    super.initState();
    _refreshSourceHint();
  }

  /// 目录空着时把默认位置算出来写进说明，用户不用去翻应用数据目录。
  Future<void> _refreshSourceHint() async {
    if (_sourceDir.text.trim().isNotEmpty) {
      setState(() => _sourceHint = context.t('「索引接入」写出的列表存到这里'));
      return;
    }
    final dir = await widget.state.playlistsDirectory();
    if (mounted) {
      setState(
          () => _sourceHint = context.t('留空则存到 {path}', {'path': dir.path}));
    }
  }

  @override
  void dispose() {
    _userAgent.dispose();
    _other.dispose();
    _sourceDir.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final headers = parseHeaderLines(_other.text);
    final ua = _userAgent.text.trim();
    if (ua.isNotEmpty) headers['User-Agent'] = ua;
    await widget.state.setGlobalHeaders(headers);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(headers.isEmpty
          ? context.t('已清空全局请求头')
          : context.t('已保存 {count} 个全局请求头', {'count': headers.length})),
    ));
  }

  /// 异步动作结束后统一用这条提示；State 方法里取 context 不会被 await 打断。
  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _enableAppLock() async {
    // 儿童锁可能已经设过 PIN：这时先验旧的，不能让随手一个人重设成自己的。
    if (widget.state.hasPin) {
      final ok = await showPinPrompt(context, widget.state,
          title: context.t('开启应用锁'), hint: context.t('输入当前 PIN'));
      if (!ok || !mounted) return;
      await widget.state.enableAppLock();
      if (!mounted) return;
      _notify(context.t('应用锁已开启：启动、从后台回来或窗口最小化后都要输入 PIN'));
      return;
    }
    final pin = await showPinSetupDialog(context);
    if (pin == null || !mounted) return;
    await widget.state.setAppLockPin(pin);
    if (!mounted) return;
    _notify(context.t('应用锁已开启：启动、从后台回来或窗口最小化后都要输入 PIN'));
  }

  Future<void> _changeAppLockPin() async {
    final ok = await showPinPrompt(context, widget.state,
        title: context.t('修改 PIN'), hint: context.t('先输入当前 PIN；应用锁与儿童锁共用这一个'));
    if (!ok || !mounted) return;
    final pin =
        await showPinSetupDialog(context, title: context.t('设置新的 PIN'));
    if (pin == null || !mounted) return;
    // 只换 PIN，不顺手打开应用锁：这个开关由它自己的那一行决定。
    await widget.state.setPin(pin);
    if (!mounted) return;
    _notify(widget.state.hasAppLock
        ? context.t('PIN 已更新')
        : context.t('PIN 已更新（应用锁仍未开）'));
  }

  Future<void> _disableAppLock() async {
    final ok = await showPinPrompt(context, widget.state,
        title: context.t('关闭应用锁'), hint: context.t('输入当前 PIN 才能关闭'));
    if (!ok || !mounted) return;
    await widget.state.disableAppLock();
    if (!mounted) return;
    _notify(widget.state.childLockActive
        ? context.t('应用锁已关闭；儿童锁仍用这个 PIN')
        : context.t('应用锁已关闭'));
  }

  String _childLockSubtitle() {
    final state = widget.state;
    if (!state.childLockActive) {
      return context.t('把选定的分组从列表、搜索、换台与播放记录里收起，解锁要输 PIN');
    }
    final names = state.childLockGroups.take(4).map(state.groupLabel).join('、');
    final rest = state.childLockGroups.length > 4
        ? context.t(' 等 {count} 组', {'count': state.childLockGroups.length})
        : '';
    return state.childLockUnlocked
        ? context.t('已临时解锁：{names}{rest}；切到后台或重启后重新锁上',
            {'names': names, 'rest': rest})
        : context.t('已锁起：{names}{rest}', {'names': names, 'rest': rest});
  }

  Future<bool> _ensurePin() async {
    if (widget.state.hasPin) return true;
    final pin =
        await showPinSetupDialog(context, title: context.t('设置儿童锁 PIN'));
    if (pin == null || !mounted) return false;
    await widget.state.setPin(pin);
    return true;
  }

  Future<void> _enableChildLock() async {
    if (!await _ensurePin() || !mounted) return;
    final groups = await _pickLockedGroups();
    if (groups == null || !mounted) return;
    if (groups.isEmpty) {
      _notify(context.t('至少选一个要锁定的分组'));
      return;
    }
    await widget.state.setChildLock(on: true, groups: groups);
    if (!mounted) return;
    _notify(context.t('儿童锁已打开：{count} 个分组已从列表与搜索里收起',
        {'count': groups.length}));
  }

  Future<void> _editChildLockGroups() async {
    final ok = await showPinPrompt(context, widget.state,
        title: context.t('修改儿童锁分组'), hint: context.t('输入 PIN 才能改锁定范围'));
    if (!ok || !mounted) return;
    final groups = await _pickLockedGroups();
    if (groups == null || !mounted) return;
    if (groups.isEmpty) {
      _notify(context.t('至少选一个分组；不想锁了就关掉儿童锁'));
      return;
    }
    await widget.state.setChildLock(on: true, groups: groups);
    if (!mounted) return;
    _notify(context.t('儿童锁已改锁 {count} 个分组', {'count': groups.length}));
  }

  Future<void> _disableChildLock() async {
    final ok = await showPinPrompt(context, widget.state,
        title: context.t('关闭儿童锁'), hint: context.t('输入 PIN 才能关闭'));
    if (!ok || !mounted) return;
    await widget.state
        .setChildLock(on: false, groups: widget.state.childLockGroups);
    if (!mounted) return;
    _notify(context.t('儿童锁已关闭，所有分组回到列表'));
  }

  Future<void> _unlockChildLock() async {
    final ok = await showPinPrompt(context, widget.state,
        title: context.t('临时解锁分组'), hint: context.t('解锁后本次前台会话可见；切到后台会重新锁上'));
    if (!ok || !mounted) return;
    await widget.state.unlockChildLockVerified();
    if (!mounted) return;
    _notify(context.t('分组已临时解锁；切到后台或重启后会重新锁上'));
  }

  Future<List<String?>?> _pickLockedGroups() async {
    final selected = {...widget.state.childLockGroups};
    final options = widget.state.allGroups;
    final picked = await showDialog<Set<String?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(context.t('选择要锁定的分组')),
          content: SizedBox(
            width: 380,
            height: 420,
            child: options.isEmpty
                ? Center(child: Text(context.t('还没有频道分组；先接入一个源')))
                : ListView(
                    children: [
                      for (final group in options)
                        CheckboxListTile(
                          value: selected.contains(group),
                          title: Text(widget.state.groupLabel(group)),
                          subtitle: Text(group == null
                              ? context.t('没有写分组的频道')
                              : context.t('订阅里的分组名：{group}',
                                  {'group': group})),
                          onChanged: (checked) => setDialog(() {
                            if (checked == true) {
                              selected.add(group);
                            } else {
                              selected.remove(group);
                            }
                          }),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.t('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop({...selected}),
              child: Text(context.t('保存')),
            ),
          ],
        ),
      ),
    );
    return picked?.toList();
  }

  Future<void> _showEpgForm(BuildContext context) async {
    final saved = await showEpgSourceForm(context, widget.state);
    if (saved != null) {
      _notify(context.t('已添加节目单地址 {url}', {'url': saved.url}));
    }
  }

  Map<String, String> _mergedDraft() {
    final headers = parseHeaderLines(_other.text);
    final ua = _userAgent.text.trim();
    if (ua.isNotEmpty) headers['User-Agent'] = ua;
    return headers;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sections = <_Section>[
      _Section(
        weight: 5,
        title: context.t('全局请求头'),
        subtitle: context.t('拉列表、抓节目单、实时预览和播放都会带上；源级与频道级的同名请求头优先级更高。'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _userAgent,
              decoration: InputDecoration(
                labelText: 'User-Agent',
                hintText: 'okHttp/Mod-1.5.0.0',
                helperText: context.t('不少转播流只认特定 UA，没有 UA 会一直返回 403'),
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _other,
              minLines: 2,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: context.t('其余请求头'),
                hintText: 'Referer: https://example.test\nCookie: xxx=1',
                helperText: context.t('每行一条「名称: 值」，也接受「名称=值」'),
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () =>
                      setState(() => _userAgent.text = 'okHttp/Mod-1.5.0.0'),
                  icon: const Icon(LucideIcons.zap),
                  label: Text(context.t('填入常见 UA')),
                ),
                OutlinedButton.icon(
                  onPressed: _save,
                  icon: const Icon(LucideIcons.check),
                  label: Text(context.t('保存')),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: Listenable.merge([_userAgent, _other, widget.state]),
              builder: (context, _) => _HeaderPreview(
                  effective: _mergedDraft(), saved: widget.state.globalHeaders),
            ),
          ],
        ),
      ),
      _Section(
        weight: 6,
        title: context.t('外观'),
        subtitle: context.t('「配色模式」决定明暗，「视觉基调」决定形状与背景。'),
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) {
            // 手机宽度下三段控件放不下图标 + 勾选标记，文字会被压成两行。
            final tight = MediaQuery.sizeOf(context).width < 430;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FieldLabel(widget.state.strings.languageLabel),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (code, label) in [
                      ('', widget.state.strings.langSystem),
                      ('zh', '🇨🇳 简体中文'),
                      ('en', '🇺🇸 English'),
                      ('ja', '🇯🇵 日本語'),
                      ('ko', '🇰🇷 한국어'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: widget.state.appLocale == code,
                        onSelected: (_) => widget.state.setAppLocale(code),
                      ),
                  ],
                ),
                _FieldLabel(context.t('配色模式')),
                SegmentedButton<String>(
                  showSelectedIcon: !tight,
                  style: tight
                      ? const ButtonStyle(
                          padding: WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 6)),
                          visualDensity: VisualDensity.compact,
                        )
                      : null,
                  segments: [
                    ButtonSegment(
                        value: 'system',
                        label: Text(context.t('跟随系统')),
                        icon: tight ? null : const Icon(LucideIcons.monitor)),
                    ButtonSegment(
                        value: 'light',
                        label: Text(context.t('明亮')),
                        icon: tight ? null : const Icon(LucideIcons.sun)),
                    ButtonSegment(
                        value: 'dark',
                        label: Text(context.t('暗色')),
                        icon: tight ? null : const Icon(LucideIcons.moon)),
                  ],
                  selected: {widget.state.themeMode},
                  onSelectionChanged: (selection) =>
                      widget.state.setThemeMode(selection.first),
                ),
                _FieldLabel(context.t('视觉基调')),
                SegmentedButton<String>(
                  showSelectedIcon: !tight,
                  style: tight
                      ? const ButtonStyle(
                          padding: WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 6)),
                          visualDensity: VisualDensity.compact,
                        )
                      : null,
                  segments: [
                    ButtonSegment(
                        value: 'yangshipin',
                        label: Text(context.t('央视频')),
                        icon: tight
                            ? null
                            : const Icon(LucideIcons.clapperboard)),
                    ButtonSegment(
                        value: 'fluent',
                        label: const Text('Fluent 2'),
                        icon:
                            tight ? null : const Icon(LucideIcons.layout_grid)),
                    ButtonSegment(
                        value: 'cinema',
                        label: Text(context.t('影音渐变')),
                        icon: tight ? null : const Icon(LucideIcons.sparkles)),
                  ],
                  selected: {widget.state.visualTheme},
                  onSelectionChanged: (selection) =>
                      widget.state.setVisualTheme(selection.first),
                ),
                // 强调色只在 Fluent 基调下跟系统走，其余两套用自己固定的强调色。
                Text(
                  switch (widget.state.visualTheme) {
                    'yangshipin' => context.t(
                        '央视频基调用央视红、纸白/炭黑平面卡与小圆角，强调色固定为央视红，不跟系统设置。'),
                    'cinema' =>
                      context.t('影音渐变用蓝紫壁纸与大圆角卡片，强调色固定，不跟系统设置。'),
                    _ =>
                      context.t('Fluent 2 沿用 WinUI 的小圆角与紧凑间距，强调色取自 Windows 系统设置。'),
                  },
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                _FieldLabel(context.t('面材质')),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                        value: 'mica',
                        label: Text(context.t('Mica 通透')),
                        icon: const Icon(LucideIcons.layers)),
                    ButtonSegment(
                        value: 'solid',
                        label: Text(context.t('实心')),
                        icon: const Icon(LucideIcons.square)),
                  ],
                  selected: {widget.state.paneMaterial},
                  // 央视频基调是平面纸卡，材质开关对它不起作用，这里禁用免得点了没反应。
                  onSelectionChanged: widget.state.isYangshipinTheme
                      ? null
                      : (selection) =>
                          widget.state.setPaneMaterial(selection.first),
                ),
                Text(
                    widget.state.isYangshipinTheme
                        ? context.t('央视频基调固定为实心纸卡：侧栏、画布与卡片都不做半透明。')
                        : context.t(
                            'Mica 把侧栏与卡片压成半透明，让底下的壁纸渐变透上来；实心把每块面压成整块颜色。'),
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 6),
                SwitchListTile(
                  title: Text(context.t('紧凑布局')),
                  subtitle: Text(context.t('行高与间距收紧，一屏容纳更多频道')),
                  value: widget.state.compactLayout,
                  onChanged: (value) => widget.state.setCompactLayout(value),
                ),
                SwitchListTile(
                  title: Text(context.t('展开侧栏')),
                  subtitle: Text(context.t('关掉后侧栏只留一列图标，悬停显示名称')),
                  value: widget.state.panePinned,
                  onChanged: (value) => widget.state.setPanePinned(value),
                ),
                _AccentPalette(state: widget.state),
              ],
            );
          },
        ),
      ),
      if (StartupService.isSupported)
        _Section(
          weight: 1,
          title: context.t('系统'),
          subtitle: context.t(
              '登录启动项由系统自己保管：Windows 记在注册表当前用户的 Run 键里，Linux 记在 ~/.config/autostart 里。在系统的启动管理界面里改掉，这里的开关会跟着变。'),
          child: ListenableBuilder(
            listenable: widget.state,
            builder: (context, _) => SwitchListTile(
              title: Text(context.t('开机自启')),
              subtitle: Text(widget.state.launchAtStartup
                  ? context.t('登录系统后自动启动 StreamTV')
                  : context.t('登录系统时不自动启动')),
              value: widget.state.launchAtStartup,
              onChanged: (value) => widget.state.setLaunchAtStartup(value),
            ),
          ),
        ),
      _Section(
        weight: 1,
        title: context.t('安全'),
        subtitle: context.t(
            '应用锁在启动、从后台回来或窗口最小化后要求输入 PIN；儿童锁把选定分组从频道列表、搜索与换台里收起，解锁同样要输 PIN。两者共用同一个 PIN。'),
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                title: Text(context.t('应用锁')),
                subtitle: Text(widget.state.hasAppLock
                    ? context.t('已开启：启动、从后台回来或窗口最小化后都要输入 PIN')
                    : widget.state.hasPin
                        ? context.t('已设 PIN：开启时输入现有 PIN；启动、从后台回来或窗口最小化后都要输入')
                        : context.t('开启前先设一个 4–6 位数字 PIN；只存在本机，配置备份里没有')),
                value: widget.state.hasAppLock,
                onChanged: (value) => value
                    ? unawaited(_enableAppLock())
                    : unawaited(_disableAppLock()),
              ),
              if (widget.state.hasPin)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => unawaited(_changeAppLockPin()),
                    icon: const Icon(LucideIcons.key_round, size: 18),
                    label: Text(context.t('修改 PIN')),
                  ),
                ),
              const Divider(height: 8),
              SwitchListTile(
                title: Text(context.t('儿童锁')),
                subtitle: Text(_childLockSubtitle()),
                value: widget.state.childLockActive,
                onChanged: (value) => value
                    ? unawaited(_enableChildLock())
                    : unawaited(_disableChildLock()),
              ),
              if (widget.state.childLockActive)
                Padding(
                  padding: const EdgeInsets.only(left: 16, bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => unawaited(_editChildLockGroups()),
                        icon: const Icon(LucideIcons.list_checks, size: 18),
                        label: Text(context.t('锁定范围')),
                      ),
                      if (!widget.state.childLockUnlocked)
                        FilledButton.tonalIcon(
                          onPressed: () => unawaited(_unlockChildLock()),
                          icon: const Icon(LucideIcons.lock_open, size: 18),
                          label: Text(context.t('临时解锁')),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      _Section(
        weight: 1,
        title: context.t('播放'),
        subtitle: context.t('直播地址背后的脚本常有几秒钟的抖动，重连先把同一地址退避重试几次。'),
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) => SwitchListTile(
            title: Text(context.t('打不开时自动重连')),
            subtitle: Text(widget.state.autoReconnect
                ? context.t('最多重试 3 次，仍失败才报错并列出其他源的同名台供换源')
                : context.t('失败立刻报错，由播放页的「重试」按钮手动重来')),
            value: widget.state.autoReconnect,
            onChanged: widget.state.setAutoReconnect,
          ),
        ),
      ),
      _Section(
        weight: 1,
        title: context.t('订阅检测'),
        subtitle: context.t('启动后取一遍每个订阅地址，看还能不能解析出频道，结论写在「源」页的卡片上。'),
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) => SwitchListTile(
            title: Text(context.t('启动后自动检测源')),
            subtitle: Text(widget.state.autoCheckSources
                ? context.t('只取列表本身判可达，不重建频道表；本机 .py/.php 脚本源不会被自动执行')
                : context.t('不自动取；可在「源」页点「检测失效」手动查一遍')),
            value: widget.state.autoCheckSources,
            onChanged: widget.state.setAutoCheckSources,
          ),
        ),
      ),
      _Section(
        weight: 2,
        title: context.t('源列表存放'),
        subtitle: context.t(
            '「索引接入」勾出来的台会写成一份 .m3u，按普通订阅源接进来。这些列表默认放在应用数据目录；填一个自己的文件夹，换台机器或换播放器接手时都找得到。改目录时已经接入的列表会连文件一起搬过去，源地址跟着改。'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListenableBuilder(
              listenable: _sourceDir,
              builder: (context, _) => TextField(
                controller: _sourceDir,
                decoration: InputDecoration(
                  labelText: context.t('保存目录'),
                  hintText: context.t('留空使用默认目录'),
                  helperText: _sourceHint,
                  helperMaxLines: 2,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final moved =
                        await widget.state.setSourcesDirectory(_sourceDir.text);
                    if (!mounted) return;
                    final where = widget.state.sourcesDirectory;
                    // 目录建不出来时状态层已经写好原因，并已退回默认目录：照实说，别报「已保存」了事。
                    _notify(widget.state.error ??
                        (moved > 0
                            ? context.t('已保存，{count} 份索引列表已搬到{where}', {
                                'count': moved,
                                'where': where.isEmpty
                                    ? context.t('默认目录')
                                    : where,
                              })
                            : where.isEmpty
                                ? context.t('已保存，改用默认目录')
                                : context.t('已保存，{where}', {'where': where})));
                    setState(() => _sourceDir.text = where);
                    await _refreshSourceHint();
                  },
                  icon: const Icon(LucideIcons.check),
                  label: Text(context.t('保存')),
                ),
                if (AppState.supportsLocalScripts)
                  TextButton.icon(
                    onPressed: () async {
                      final dir = await widget.state.playlistsDirectory();
                      if (Platform.isWindows) {
                        await Process.run('explorer', [dir.path]);
                      } else if (Platform.isMacOS) {
                        await Process.run('open', [dir.path]);
                      } else if (Platform.isLinux) {
                        await Process.run('xdg-open', [dir.path]);
                      }
                    },
                    icon: const Icon(LucideIcons.folder_open),
                    label: Text(context.t('打开目录')),
                  ),
              ],
            ),
          ],
        ),
      ),
      _Section(
        weight: 3,
        title: context.t('节目单地址'),
        subtitle: context.t(
            '手工登记的 XMLTV（.xml / .xml.gz）地址。抓取节目单时会和源里声明的 x-tvg-url 一起取，每条地址的最近结果记在这里，坏了能直接看到原因。'),
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final item in widget.state.epgSources)
                _EpgSourceTile(state: widget.state, item: item),
              if (widget.state.epgSources.isEmpty)
                Text(context.t('还没有手工地址。只靠源里的 x-tvg-url 也可以，不必非要加。'),
                    style: theme.textTheme.bodySmall),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _showEpgForm(context),
                    icon: const Icon(LucideIcons.plus),
                    label: Text(context.t('添加地址')),
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.state.busy
                        ? null
                        : () async {
                            final count = await widget.state.refreshEpg();
                            _notify(
                                context.t('抓到 {count} 条节目', {'count': count}));
                          },
                    icon: const Icon(LucideIcons.calendar_check),
                    label: Text(context.t('一键抓取')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      _Section(
        weight: 2,
        title: context.t('本地脚本订阅'),
        subtitle: context.t('地址指向本机 .py / .php 时，由本机解释器执行并把输出当列表解析。'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in _interpreterStatus().entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      entry.value == null
                          ? LucideIcons.circle_alert
                          : LucideIcons.circle_check,
                      size: 18,
                      color:
                          entry.value == null ? scheme.error : scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.value == null
                            ? context.t('{key}：未找到解释器', {'key': entry.key})
                            : '${entry.key}：${entry.value}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            if (!AppState.supportsLocalScripts)
              Text(context.t('当前平台只支持 http(s) 订阅地址。'),
                  style: theme.textTheme.bodySmall),
          ],
        ),
      ),
      _Section(
        weight: 2,
        title: context.t('备份与迁移'),
        subtitle:
            context.t('把配置写成一个 JSON 文件，重装或换机器时一次导回来。导回来的只有配置：频道要重新刷新订阅才会出现。'),
        child: BackupSection(state: widget.state, notify: _notify),
      ),
    ];
    // 宽屏两列：卡片按权重分给矮的那一列，读序基本不变，
    // 也不像 Wrap 那样让矮卡片陪着旁边的高卡片空出一截。
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        child:
            _Columns(sections: sections, columns: box.maxWidth >= 1040 ? 2 : 1),
      ),
    );
  }

  static String _uaOf(Map<String, String> headers) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'user-agent') return entry.value;
    }
    return '';
  }

  static Map<String, String> _withoutUa(Map<String, String> headers) => {
        for (final entry in headers.entries)
          if (entry.key.toLowerCase() != 'user-agent') entry.key: entry.value,
      };

  Map<String, String?> _interpreterStatus() {
    if (!AppState.supportsLocalScripts) return const {};
    return {
      'Python': findInterpreter(ScriptKind.python),
      'PHP': findInterpreter(ScriptKind.php),
    };
  }
}

/// 强调色：默认跟系统走，点一颗圆点就固定成那个色。
/// 影音渐变与央视频用自己固定的强调色、不吃这颗色，所以那时整排圆点不响应点击。
class _AccentPalette extends StatelessWidget {
  const _AccentPalette({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final skin = context.skin;
    final accent = skin.accent;
    final selectable = !skin.accentFixed;
    final caption = !selectable
        ? skin.isYangshipin
            ? context.t('央视频基调的强调色固定为央视红 {hex}；把「视觉基调」切到 Fluent 2 才能挑颜色。',
                {'hex': _hex(accent)})
            : context.t('影音渐变的强调色固定为 {hex}；把「视觉基调」切到 Fluent 2 才能挑颜色。',
                {'hex': _hex(accent)})
        : state.accentSeed == null
            ? '${context.t('当前跟随系统：{hex}。', {'hex': _hex(accent)})}'
                '${Platform.isWindows ? context.t('在系统「设置 → 个性化 → 颜色」里改，重启本应用生效。') : context.t('本平台不读系统强调色，用的是内置蓝。')}'
            : context.t('已固定为 {hex}；点第一颗圆点改回跟随系统。', {'hex': _hex(accent)});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(context.t('强调色')),
        // 不可挑时整排压暗：只靠「点了没反应」，用户会以为按钮按坏了。
        Opacity(
          opacity: selectable ? 1 : .45,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final seed in AppState.accentSeeds)
                _AccentDot(
                  color: seed == null
                      ? Fluent.accentFor(theme.brightness)
                      : Color(int.parse(seed, radix: 16)),
                  selected: state.accentSeed == seed,
                  tooltip: seed == null
                      ? context.t('跟随系统强调色')
                      : context.t('固定用 {hex}', {
                          'hex': _hex(Color(int.parse(seed, radix: 16))),
                        }),
                  onTap: selectable ? () => state.setAccentSeed(seed) : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(caption, style: theme.textTheme.bodySmall),
      ],
    );
  }

  static String _hex(Color color) => '#${[
        color.r,
        color.g,
        color.b
      ].map((v) => (v * 255).round().toRadixString(16).padLeft(2, '0')).join()}';
}

/// 色板里的一颗圆点；选中靠外圈描边加对勾区分，不只靠颜色。
class _AccentDot extends StatelessWidget {
  const _AccentDot(
      {required this.color,
      required this.selected,
      required this.tooltip,
      required this.onTap});

  final Color color;
  final bool selected;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(
              color: selected ? scheme.onSurface : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: selected
              ? const Icon(LucideIcons.check, size: 14, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

/// 一组控件上方的小标题；同一卡片里放多组开关时用，免得用户分不清哪段对应哪个设置。
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Text(text,
          style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600)),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(
      {required this.title,
      required this.subtitle,
      required this.child,
      this.weight = 1});

  final String title;
  final String subtitle;
  final Widget child;

  /// 两列配平用的估算高度份数，见 [_Columns]。
  final int weight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(subtitle,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

/// 把分区卡片分到 N 列：按各自的高度份数依次放进当前最矮的那一列。
class _Columns extends StatelessWidget {
  const _Columns({required this.sections, required this.columns});

  final List<_Section> sections;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final cells = List.generate(columns, (_) => <Widget>[]);
    final heights = List.filled(columns, 0);
    for (final section in sections) {
      var target = 0;
      for (var i = 1; i < columns; i++) {
        if (heights[i] < heights[target]) {
          target = i;
        }
      }
      cells[target].add(section);
      heights[target] += section.weight;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < columns; i++)
          // 卡片自己的下边距只分开上下，列之间还要再留一条缝。
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: cells[i]),
            ),
          ),
      ],
    );
  }
}

/// 一条节目单地址：开关、编辑、删除，并显示最近一次抓取结果。
class _EpgSourceTile extends StatelessWidget {
  const _EpgSourceTile({required this.state, required this.item});

  final AppState state;
  final EpgSourceRecord item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = item.lastError != null
        ? context.t('上次抓取失败：{error}', {'error': item.lastError})
        : item.lastFetchedAt == null
            ? context.t('还没抓过')
            : context.t('上次抓取 {time}', {'time': _stamp(item.lastFetchedAt!)});
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(item.title ?? item.url.toString(),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${item.url}\n$status',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
            color: item.lastError != null ? theme.colorScheme.error : null),
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(
            value: item.enabled,
            onChanged: (value) => state.updateEpgSource(
              EpgSourceRecord(
                  id: item.id,
                  url: item.url,
                  title: item.title,
                  enabled: value),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'edit':
                  await _edit(context);
                case 'delete':
                  await state.deleteEpgSource(item.id);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'edit', child: Text(context.t('修改'))),
              PopupMenuItem(value: 'delete', child: Text(context.t('删除'))),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context) async =>
      showEpgSourceForm(context, state, existing: item);

  static String _stamp(DateTime value) =>
      '${value.year}/${value.month}/${value.day} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}

/// 节目单地址的添加/修改表单。返回 null 表示地址不合法，没保存成功。
Future<EpgSourceRecord?> showEpgSourceForm(BuildContext context, AppState state,
    {EpgSourceRecord? existing}) async {
  final url = TextEditingController(text: existing?.url.toString() ?? '');
  final title = TextEditingController(text: existing?.title ?? '');
  EpgSourceRecord? result;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(existing == null
          ? dialogContext.t('添加节目单地址')
          : dialogContext.t('修改节目单地址')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: url,
              autofocus: existing == null,
              decoration: InputDecoration(
                labelText: dialogContext.t('XMLTV 地址'),
                hintText: 'https://epg.example.test/epg.xml.gz',
                helperText: dialogContext.t('支持 .xml 与 .xml.gz，抓取时会带上全局请求头'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
                controller: title,
                decoration:
                    InputDecoration(labelText: dialogContext.t('名称（可选）'))),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(dialogContext.t('取消'))),
        FilledButton(
          onPressed: () async {
            final text = url.text.trim();
            if (existing == null) {
              result = await state.addEpgSource(text, title: title.text);
            } else {
              final parsed = Uri.tryParse(text);
              if (parsed == null) {
                result = null;
              } else {
                await state.updateEpgSource(
                  EpgSourceRecord(
                    id: existing.id,
                    url: parsed,
                    title: title.text.trim().isEmpty ? null : title.text.trim(),
                    enabled: existing.enabled,
                  ),
                );
                result = existing;
              }
            }
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: Text(dialogContext.t('保存')),
        ),
      ],
    ),
  );
  url.dispose();
  title.dispose();
  return result;
}

/// 让「这次改的头会发出去哪些」看得见，避免填错名字以为生效了。
class _HeaderPreview extends StatelessWidget {
  const _HeaderPreview({required this.effective, required this.saved});

  final Map<String, String> effective;
  final Map<String, String> saved;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unchanged = _same(effective, saved);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(Fluent.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            unchanged
                ? (effective.isEmpty
                    ? context.t('当前没有全局请求头')
                    : context.t('生效中的请求头'))
                : context.t('保存后将生效（与当前不同）'),
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          for (final entry in effective.entries)
            Text('${entry.key}: ${entry.value}',
                style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  static bool _same(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
