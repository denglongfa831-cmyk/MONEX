import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/settings_panel.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class SmartConnectView extends StatefulWidget {
  const SmartConnectView({super.key, this.platformApp});

  final App? platformApp;

  @override
  State<SmartConnectView> createState() => _SmartConnectViewState();
}

class _SmartConnectViewState extends State<SmartConnectView>
    with WidgetsBindingObserver {
  static const _presets = [-1, 0, 10, 30, 60, 300, 600];
  static const _custom = -2;
  static const _maxSeconds = 31536000;
  App get _platformApp => widget.platformApp ?? app!;
  MethodChannel get _channel => _platformApp.methodChannel;
  late final StreamSubscription<void> _serviceChanges;
  int _loadRevision = 0;
  int _accessibilityRevision = 0;
  bool _noticeShown = false;

  List<Map<Object?, Object?>> _apps = [];
  Set<String> _selected = {};
  String _query = '';
  final _amount = TextEditingController();
  bool _selectedOnly = false;
  bool _customTime = false;
  String? _timeError;
  bool _enabled = false;
  String _accessibility = 'disabled';
  bool _vpn = false;
  bool _appsPermission = true;
  bool _loaded = false;
  bool _error = false;
  bool _saving = false;
  int _seconds = 30;
  int _unit = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _serviceChanges = _platformApp.smartConnectServiceChanges.listen((_) {
      unawaited(_refreshAccessibility());
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_serviceChanges.cancel());
    _amount.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_saving) unawaited(_load());
  }

  Future<void> _load({bool refreshApps = true}) async {
    final loadRevision = ++_loadRevision;
    final accessibilityRevision = _accessibilityRevision;
    try {
      final settings = await _channel.invokeMapMethod<Object?, Object?>(
        'smartConnectGet',
      );
      if (!mounted || loadRevision != _loadRevision) return;
      if (settings == null) throw PlatformException(code: 'smart_connect_load');
      if (settings['noticeAcknowledged'] != true && !_noticeShown) {
        _noticeShown = true;
        unawaited(_showNotice());
      }
      final appsPermission = refreshApps
          ? await _platformApp.isInstalledAppsPermissionGranted()
          : _appsPermission;
      if (!mounted || loadRevision != _loadRevision) return;
      setState(() {
        _enabled = settings['enabled'] as bool;
        if (accessibilityRevision == _accessibilityRevision) {
          _accessibility = settings['accessibility'] as String;
        }
        _vpn = settings['vpn'] as bool;
        _seconds = settings['seconds'] as int;
        if (!_presets.contains(_seconds) && !_customTime) {
          _customTime = true;
          _amount.text = '$_seconds';
        }
        _selected = (settings['packages'] as List<Object?>)
            .cast<String>()
            .toSet();
        if (!appsPermission) _apps = [];
        _appsPermission = appsPermission;
        _loaded = true;
        _error = false;
      });
      if (refreshApps && appsPermission) {
        final apps = await _channel.invokeListMethod<Map<Object?, Object?>>(
          'smartConnectApps',
        );
        if (mounted && loadRevision == _loadRevision) {
          setState(() => _apps = apps ?? []);
        }
      }
    } on PlatformException {
      if (mounted && loadRevision == _loadRevision) {
        setState(() => _error = true);
      }
    }
  }

  Future<void> _refreshAccessibility() async {
    final revision = ++_accessibilityRevision;
    try {
      final status = await _channel.invokeMethod<String>(
        'smartConnectAccessibility',
      );
      if (mounted && revision == _accessibilityRevision && status != null) {
        setState(() => _accessibility = status);
      }
    } on PlatformException {
      if (mounted && revision == _accessibilityRevision) {
        setState(() => _error = true);
      }
    }
  }

  Future<void> _showNotice() async {
    final l = context.appLocalizations;
    final channel = _channel;
    final confirmed = await dialogs.showAlert(
      context: context,
      title: l.smartConnectNoticeTitle,
      message: TextSpan(
        children: [
          TextSpan(text: '${l.smartConnectNoticeIntro}\n\n'),
          TextSpan(
            text: l.smartConnectNoticeSteps,
            style: TextStyle(color: context.colorScheme.error),
          ),
          TextSpan(text: '\n\n${l.smartConnectNoticeConsequence}'),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final saved = await channel.invokeMethod<bool>('smartConnectSet', {
        'noticeAcknowledged': true,
      });
      if (saved != true) throw PlatformException(code: 'smart_connect_notice');
    } on PlatformException {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _save(String key, Object value) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await _channel.invokeMethod<bool>('smartConnectSet', {
        key: value,
      });
      if (saved != true) throw PlatformException(code: 'smart_connect_save');
      await _load(refreshApps: false);
    } on PlatformException {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openPermissions() async {
    try {
      await _channel.invokeMethod<void>('smartConnectPermissions');
    } on PlatformException {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _requestAppsPermission() async {
    try {
      await _platformApp.requestInstalledAppsPermission();
      if (!await _platformApp.isInstalledAppsPermissionGranted()) {
        await _platformApp.openAppSettings();
      }
      if (mounted) await _load();
    } on PlatformException {
      if (mounted) setState(() => _error = true);
    }
  }

  String _timeLabel(AppLocalizations l, int value) => switch (value) {
    _custom => l.custom,
    -1 => l.smartConnectNever,
    0 => l.smartConnectImmediate,
    _ when value % 60 == 0 => '${value ~/ 60} ${l.minutes}',
    _ => '$value ${l.seconds}',
  };

  Widget _appRow(Map<Object?, Object?> entry) {
    final package = entry['package'] as String;
    return ListItem.checkbox(
      key: ValueKey(package),
      minTileHeight: 48,
      leading: FutureBuilder<ImageProvider?>(
        future: _platformApp.getPackageIcon(package),
        builder: (_, snapshot) => SizedBox.square(
          dimension: 28,
          child: snapshot.data == null ? null : Image(image: snapshot.data!),
        ),
      ),
      title: Text(entry['label'] as String),
      value: _selected.contains(package),
      onChanged: _saving
          ? null
          : (value) {
              final next = Set<String>.of(_selected);
              if (value == true) {
                next.add(package);
              } else {
                next.remove(package);
              }
              unawaited(_save('packages', next.toList()));
            },
    );
  }

  void _chooseDelay(int value) {
    if (_saving) return;
    setState(() {
      _customTime = value == _custom;
      _timeError = null;
      if (_customTime) {
        if (_seconds > 0 && _seconds % _unit != 0) _unit = 1;
        _amount.text = _seconds > 0 ? '${_seconds ~/ _unit}' : '';
      }
    });
    if (!_customTime) unawaited(_save('seconds', value));
  }

  void _saveCustom() {
    final amount = int.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0 || amount > _maxSeconds ~/ _unit) {
      setState(
        () => _timeError = context.appLocalizations.smartConnectInvalidTime,
      );
      return;
    }
    FocusScope.of(context).unfocus();
    unawaited(_save('seconds', amount * _unit));
  }

  Widget _controlPanel(AppLocalizations l, TextStyle warning) {
    final colors = context.colorScheme;
    final running = _accessibility == 'running';
    return SettingsPanel(
      child: Column(
        children: [
          ListItem.toggle(
            leading: const GlyphIcon(AppGlyphs.sparkle),
            title: Text(l.smartConnect),
            subtitle: Text(l.smartConnectPrivacy),
            value: _enabled,
            onChanged: _saving
                ? null
                : (value) => unawaited(_save('enabled', value)),
          ),
          ListItem(
            leading: GlyphIcon(
              running ? AppGlyphs.checkCircle : AppGlyphs.warning,
              color: running ? colors.success : colors.error,
            ),
            title: Text(switch (_accessibility) {
              'running' => l.smartConnectAccessibilityRunning,
              'unavailable' => l.smartConnectAccessibilityUnavailable,
              _ => l.smartConnectAccessibility,
            }, style: running ? TextStyle(color: colors.success) : warning),
            subtitle: _accessibility == 'unavailable'
                ? Text(l.smartConnectAccessibilityRecovery, style: warning)
                : null,
            onTap: running ? null : () => unawaited(_openPermissions()),
          ),
          if (!_vpn)
            ListItem(
              leading: GlyphIcon(AppGlyphs.vpn, color: colors.error),
              title: Text(l.smartConnectVpn, style: warning),
            ),
        ],
      ),
    );
  }

  Widget _delayPanel(AppLocalizations l) => SettingsPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IgnorePointer(
          ignoring: _saving,
          child: ListItem<int>.options(
            leading: const GlyphIcon(AppGlyphs.clock),
            title: Text(l.smartConnectDisconnect),
            options: [..._presets, _custom],
            value: _customTime ? _custom : _seconds,
            textBuilder: (value) => _timeLabel(l, value),
            onChanged: _chooseDelay,
          ),
        ),
        AnimatedSize(
          duration: context.motionDuration(controlMotionDuration),
          curve: controlMotionCurve,
          alignment: Alignment.topCenter,
          child: !_customTime
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListItem<int>.options(
                      title: Text(l.smartConnectUnit),
                      options: const [1, 60],
                      value: _unit,
                      textBuilder: (value) =>
                          value == 1 ? l.seconds : l.minutes,
                      onChanged: (value) => setState(() {
                        _unit = value;
                        _timeError = null;
                      }),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          TextField(
                            controller: _amount,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              hintText: l.smartConnectCustom,
                            ),
                            onChanged: (_) {
                              if (_timeError != null) {
                                setState(() => _timeError = null);
                              }
                            },
                            onSubmitted: (_) => _saveCustom(),
                          ),
                          if (_timeError case final error?)
                            Text(
                              error,
                              style: TextStyle(
                                color: context.colorScheme.error,
                              ),
                            ),
                          FilledButton(
                            onPressed: _saving ? null : _saveCustom,
                            child: Text(l.save),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    ),
  );

  Widget _appControls(AppLocalizations l) => SettingsPanel(
    title: l.smartConnectApps,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            l.smartConnectSelected(_selected.length),
            style: context.listSubtitleStyle,
          ),
          TextField(
            decoration: InputDecoration(
              hintText: l.search,
              prefixIcon: const GlyphIcon(AppGlyphs.search, size: 18),
            ),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          SettingsSegments(
            segments: [
              (false, l.smartConnectAllApps),
              (true, l.smartConnectSelectedApps),
            ],
            value: _selectedOnly,
            onChanged: (value) => setState(() => _selectedOnly = value),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final warning = TextStyle(color: context.colorScheme.error);
    final apps = _apps.where((item) {
      final package = item['package'] as String;
      return (!_selectedOnly || _selected.contains(package)) &&
          ((item['label'] as String).toLowerCase().contains(_query) ||
              package.toLowerCase().contains(_query));
    }).toList();
    final settings = [
      if (_error)
        ListItem(
          title: Text(l.smartConnectError, style: warning),
          onTap: () => unawaited(_load()),
        ),
      if (!_loaded && !_error) ListItem(title: Text(l.loading)),
      if (_loaded) ...[
        _controlPanel(l, warning),
        _delayPanel(l),
        if (_appsPermission)
          _appControls(l)
        else
          SettingsPanel(
            title: l.smartConnectApps,
            child: ListItem(
              leading: GlyphIcon(
                AppGlyphs.warning,
                color: context.colorScheme.error,
              ),
              title: Text(l.installedAppsPermissionRequired, style: warning),
              subtitle: Text(l.smartConnectAppPermission, style: warning),
              onTap: () => unawaited(_requestAppsPermission()),
            ),
          ),
        if (_appsPermission && apps.isEmpty)
          ListItem(title: Text(l.smartConnectEmpty)),
      ],
    ];
    return Scaffold(
      title: l.smartConnect,
      body: PrismListView(
        padding: EdgeInsets.fromLTRB(
          16,
          context.sectionsTopPadding,
          16,
          context.bottomInset + 16,
        ),
        itemCount: settings.length + (_loaded ? apps.length : 0),
        itemBuilder: (_, index) => index < settings.length
            ? Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: settings[index],
              )
            : _appRow(apps[index - settings.length]),
      ),
    );
  }
}
