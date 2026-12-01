import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/settings_panel.dart';
import 'package:fl_clash/widgets/flow_display_preview.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum _Field {
  icon,
  state,
  node,
  usage,
  up,
  down,
  delay,
  elapsed;

  String label(AppLocalizations l) => switch (this) {
    icon => l.flowDisplayAppIcon,
    state => l.flowDisplayState,
    node => l.flowDisplayNode,
    usage => l.usedTraffic,
    up => l.flowDisplayUp,
    down => l.flowDisplayDown,
    delay => l.flowDisplayDelay,
    elapsed => l.flowDisplayElapsed,
  };
  Glyph get glyph => switch (this) {
    icon => AppGlyphs.iconTile,
    state => AppGlyphs.vpn,
    node => AppGlyphs.nodeGroup,
    usage => AppGlyphs.dataUsage,
    up => AppGlyphs.arrowUp,
    down => AppGlyphs.arrowDown,
    delay => AppGlyphs.speed,
    elapsed => AppGlyphs.clock,
  };

  String example(AppLocalizations l) => switch (this) {
    icon => l.flowDisplayAppIcon,
    state => l.connected,
    node => 'HK 02',
    usage => '248 MB',
    up => '128 KB/s',
    down => '2.4 MB/s',
    delay => '82 ms',
    elapsed => '12:38',
  };
}

class FlowDisplayView extends StatefulWidget {
  const FlowDisplayView({super.key});

  @override
  State<FlowDisplayView> createState() => _FlowDisplayViewState();
}

class _FlowDisplayViewState extends State<FlowDisplayView> {
  static const _titleLimit = 32;
  static const _previewChannel = EventChannel('$packageName/flowPreview');

  final _platformApp = App();
  StreamSubscription<Object?>? _previewSubscription;
  Map<Object?, Object?>? _settings;
  Map<Object?, Object?> _previewValues = const {};
  Map<Object?, Object?> _compactValues = const {};
  String? _delayTone;
  bool _liveUpdates = false;
  bool _expanded = false;
  bool _showExample = false;
  bool _saving = false;
  bool _error = false;

  MethodChannel get _channel => _platformApp.methodChannel;

  @override
  void initState() {
    super.initState();
    _previewSubscription = _previewChannel.receiveBroadcastStream().listen(
      (event) {
        if (!mounted || event is! Map<Object?, Object?>) return;
        final snapshot = event;
        setState(() {
          _previewValues = snapshot['values'] as Map<Object?, Object?>? ?? {};
          _compactValues =
              snapshot['compactValues'] as Map<Object?, Object?>? ?? {};
          _delayTone = snapshot['delayTone'] as String?;
          _showExample = snapshot.isEmpty;
        });
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(() {
          _previewValues = const {};
          _compactValues = const {};
          _delayTone = null;
          _showExample = false;
        });
      },
    );
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_previewSubscription?.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final response = await _channel.invokeMapMethod<Object?, Object?>(
        'flowDisplayGet',
      );
      if (!mounted) return;
      setState(() {
        _settings = response?['settings'] as Map<Object?, Object?>?;
        _liveUpdates = response?['liveUpdates'] == true;
        _error = _settings == null;
      });
    } on PlatformException {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _save(Map<Object?, Object?> next) async {
    if (_saving) return;
    final previous = _settings;
    setState(() {
      _saving = true;
      _error = false;
      if (next.isNotEmpty) _settings = next;
    });
    try {
      final saved = await _channel.invokeMethod<bool>('flowDisplaySet', next);
      if (saved != true) throw PlatformException(code: 'flow_display_save');
      if (next.isEmpty) await _load();
    } on PlatformException {
      if (mounted) {
        setState(() {
          _settings = previous;
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _set(String key, Object value) =>
      unawaited(_save({..._settings!, key: value}));

  List<_Field> _fields(String key) {
    final saved = (_settings?[key] as List<Object?>? ?? []).toSet();
    return [
      for (final name in saved)
        if (_Field.values.any((item) => item.name == name))
          _Field.values.byName(name as String),
    ];
  }

  void _move(List<_Field> order, int from, int to) {
    final next = [...order];
    next.insert(to, next.removeAt(from));
    _set('order', next.map((field) => field.name).toList());
  }

  Color? _delayColor(_Field field) {
    if (field != _Field.delay) return null;
    return switch (_showExample ? 'fast' : _delayTone) {
      'fast' => const Color(0xFF83E0AB),
      'medium' => const Color(0xFFFFC765),
      'slow' => const Color(0xFFFFB4AB),
      _ => null,
    };
  }

  void _showPreviewInfo() {
    final l = context.appLocalizations;
    unawaited(
      dialogs.showAlert(
        context: context,
        title: l.flowDisplayPreview,
        message: TextSpan(
          text: '${l.flowDisplaySystemRendering} ${l.flowDisplayTitleHelp}',
        ),
      ),
    );
  }

  Future<void> _confirmReset() async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      context: context,
      title: l.flowDisplayReset,
      message: TextSpan(text: l.flowDisplayResetPrompt),
      confirmText: l.flowDisplayReset,
    );
    if (confirmed == true && mounted) await _save({});
  }

  Widget _buildPreview(_Field capsule, Iterable<_Field> fields) {
    final l = context.appLocalizations;
    final unavailable = l.flowDisplayUnavailable;
    final bool disconnect = _settings!['disconnect'] == true;
    final bool changeNode = _settings!['changeNode'] == true;
    return FlowPreview(
      title: l.flowDisplayPreview,
      infoLabel: l.details(l.flowDisplayPreview),
      iconLabel: l.flowDisplayAppIcon,
      onInfo: _showPreviewInfo,
      sampleLabel:
          _showExample &&
              (_expanded ? fields.isNotEmpty : capsule != _Field.icon)
          ? l.flowDisplaySample
          : null,
      expanded: _expanded,
      appTitle: _displayTitle,
      capsuleText: capsule == _Field.icon
          ? null
          : _compactValues[capsule.name] as String? ??
                (_showExample ? capsule.example(l) : unavailable),
      capsuleColor: _delayColor(capsule),
      fields: [
        for (final field in fields)
          (
            glyph: field.glyph,
            text:
                _previewValues[field.name] as String? ??
                (field == _Field.state && _showExample
                    ? l.connected
                    : '${field.label(l)} · ${_showExample ? field.example(l) : unavailable}'),
            color: _delayColor(field),
          ),
      ],
      disconnectLabel: disconnect ? l.flowDisplayDisconnect : null,
      changeNodeLabel: changeNode ? l.flowDisplayChangeNode : null,
    );
  }

  Widget _buildCollapsedSettings(_Field capsule) {
    final l = context.appLocalizations;
    return Card(
      inert: true,
      padding: EdgeInsets.zero,
      shape: AppShape.xl,
      child: Column(
        children: [
          ListItem(
            leading: const GlyphIcon(AppGlyphs.iconTile, size: 20),
            title: Text(l.flowDisplayLeft),
            subtitle: Text(l.flowDisplaySystemIcon),
          ),
          if (_liveUpdates)
            IgnorePointer(
              ignoring: _saving,
              child: ListItem.options(
                leading: const GlyphIcon(AppGlyphs.textShort, size: 20),
                title: Text(l.flowDisplayRight),
                options: _Field.values,
                value: capsule,
                textBuilder: (field) => field == _Field.icon
                    ? l.flowDisplayIconOnly
                    : field.label(l),
                onChanged: (field) => _set('capsule', field.name),
              ),
            )
          else
            ListItem(
              title: Text(l.flowDisplayRight),
              subtitle: Text(l.flowDisplayUnsupported),
            ),
        ],
      ),
    );
  }

  Widget _toggleRow({
    required String label,
    required Glyph glyph,
    required bool enabled,
    required ValueChanged<bool> onChanged,
    Widget? handle,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          14,
          0,
          handle == null ? 12 : 4,
          0,
        ),
        child: Row(
          spacing: 8,
          children: [
            GlyphIcon(
              glyph,
              size: 19,
              color: context.colorScheme.onSurfaceVariant,
            ),
            Expanded(
              child: Text(label, style: AppTextStyle.subheadline.of(context)),
            ),
            Transform.scale(
              scale: 0.8,
              transformHitTests: false,
              child: Switch(
                semanticLabel: label,
                value: enabled,
                onChanged: _saving ? null : onChanged,
              ),
            ),
            ?handle,
          ],
        ),
      ),
    );
  }

  Widget _fieldList(List<_Field> order, Set<_Field> visible) {
    final colors = context.colorScheme;
    return DecoratedSliver(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colors),
        shape: AppShape.xl,
      ),
      sliver: SliverPrismReorderableList(
        itemCount: order.length,
        estimatedItemExtent: 52,
        onReorderItem: (from, to) {
          if (from != to) _move(order, from, to);
        },
        proxyDecorator: (child, _, _) => DecoratedBox(
          decoration: ShapeDecoration(
            color: SurfaceLevel.floatingOf(colors).colorOf(colors),
            shape: AppShape.md,
          ),
          child: child,
        ),
        itemBuilder: (context, index) {
          final field = order[index];
          return KeyedSubtree(
            key: ValueKey(field),
            child: _toggleRow(
              label: field.label(context.appLocalizations),
              glyph: field.glyph,
              enabled: visible.contains(field),
              onChanged: (enabled) {
                final next = {...visible};
                if (enabled) {
                  next.add(field);
                } else {
                  next.remove(field);
                }
                _set('visible', next.map((item) => item.name).toList());
              },
              handle: ExcludeFocus(
                excluding: _saving,
                child: ReorderDragStartListener(
                  key: ValueKey('flow-drag-${field.name}'),
                  index: index,
                  enabled: !_saving,
                  child: SortHandle(index: index),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _quickActions() {
    final l = context.appLocalizations;
    return Card(
      inert: true,
      padding: EdgeInsets.zero,
      shape: AppShape.xl,
      child: Column(
        children: [
          _toggleRow(
            label: l.flowDisplayDisconnect,
            glyph: AppGlyphs.block,
            enabled: _settings!['disconnect'] == true,
            onChanged: (value) => _set('disconnect', value),
          ),
          _toggleRow(
            label: l.flowDisplayChangeNode,
            glyph: AppGlyphs.swap,
            enabled: _settings!['changeNode'] == true,
            onChanged: (value) => _set('changeNode', value),
          ),
        ],
      ),
    );
  }

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(
      title,
      style: AppTextStyle.footnote
          .of(context, emphasized: true)
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    ),
  );

  Widget _errorNotice() {
    final l = context.appLocalizations;
    return ListItem(
      title: Text(
        l.flowDisplayError,
        style: TextStyle(color: context.colorScheme.error),
      ),
      subtitle: Text(l.retry),
      onTap: _saving ? null : () => unawaited(_load()),
    );
  }

  String get _customTitle => (_settings?['title'] as String?) ?? '';

  String get _displayTitle => _customTitle.isEmpty ? appName : _customTitle;

  Widget _titleSettings() {
    final l = context.appLocalizations;
    return SettingsPanel(
      child: IgnorePointer(
        ignoring: _saving,
        child: ListItem.input(
          leading: const GlyphIcon(AppGlyphs.textShort, size: 20),
          title: Text(l.flowDisplayTitle),
          subtitle: Text(
            _displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          dialogTitle: l.flowDisplayTitle,
          value: _customTitle,
          resetValue: '',
          maxLength: _titleLimit,
          onChanged: (value) {
            if (value == null) return;
            final title = String.fromCharCodes(
              value.runes.where(
                (c) =>
                    c >= 32 &&
                    (c < 127 || c > 159) &&
                    (c < 0x2028 || c > 0x202e) &&
                    (c < 0x2066 || c > 0x2069),
              ),
            ).trim();
            _set('title', String.fromCharCodes(title.runes.take(_titleLimit)));
          },
        ),
      ),
    );
  }

  List<Widget> _buildSlivers() {
    final l = context.appLocalizations;
    if (_settings == null) {
      return [
        SliverToBoxAdapter(
          child: _error ? _errorNotice() : ListItem(title: Text(l.loading)),
        ),
      ];
    }

    final order = _fields('order');
    final visible = _fields('visible').toSet();
    final capsule = _Field.values.byName(_settings!['capsule']! as String);
    return [
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildPreview(capsule, order.where(visible.contains)),
            const SizedBox(height: 16),
            SettingsSegments(
              segments: [
                (false, l.flowDisplayCollapsed),
                (true, l.flowDisplayExpanded),
              ],
              value: _expanded,
              onChanged: (expanded) => setState(() => _expanded = expanded),
            ),
            if (_error) _errorNotice(),
          ],
        ),
      ),
      if (_expanded) ...[
        SliverPadding(
          padding: const EdgeInsets.only(top: 16),
          sliver: SliverToBoxAdapter(child: _titleSettings()),
        ),
        SliverToBoxAdapter(child: _heading(l.flowDisplayFields)),
        _fieldList(order, visible),
        SliverToBoxAdapter(child: _heading(l.flowDisplayActions)),
        SliverToBoxAdapter(child: _quickActions()),
      ] else
        SliverPadding(
          padding: const EdgeInsets.only(top: 16),
          sliver: SliverToBoxAdapter(child: _buildCollapsedSettings(capsule)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return Scaffold(
      title: l.flowDisplaySettings,
      iconActions: [
        IconButtonData(
          tooltip: l.flowDisplayReset,
          glyph: AppGlyphs.reset,
          onPressed: _settings == null || _saving
              ? null
              : () => unawaited(_confirmReset()),
        ),
      ],
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              context.sectionsTopPadding,
              16,
              context.bottomInset + 16,
            ),
            sliver: SliverMainAxisGroup(slivers: _buildSlivers()),
          ),
        ],
      ),
    );
  }
}
