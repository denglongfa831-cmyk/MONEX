import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/smart_connect.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final platformApp = App();
  final channel = platformApp.methodChannel;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  var acknowledged = false;
  var grantApps = false;
  var accessibility = 'disabled';
  var writes = 0;
  var seconds = 30;
  var selected = <String>[];
  var installed = <Map<String, String>>[];
  final calls = <String>[];

  setUp(() {
    acknowledged = false;
    grantApps = false;
    accessibility = 'disabled';
    writes = 0;
    seconds = 30;
    selected = [];
    installed = [];
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'smartConnectGet':
          return {
            'enabled': false,
            'packages': selected,
            'seconds': seconds,
            'vpn': false,
            'accessibility': accessibility,
            'noticeAcknowledged': acknowledged,
          };
        case 'smartConnectApps':
          return installed;
        case 'getPackageIcon':
          return null;
        case 'isInstalledAppsPermissionGranted':
          return grantApps;
        case 'smartConnectAccessibility':
          return accessibility;
        case 'smartConnectSet':
          final values = call.arguments as Map;
          if (values['noticeAcknowledged'] == true) {
            writes++;
            acknowledged = true;
          }
          if (values['seconds'] is int) seconds = values['seconds'] as int;
          if (values['packages'] is List) {
            selected = (values['packages'] as List).cast<String>();
          }
          return true;
        default:
          throw MissingPluginException(call.method);
      }
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> open(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.light,
  }) async {
    await tester.pumpWidget(
      TestApp(
        themeMode: mode,
        darkTheme: ThemeData(brightness: Brightness.dark),
        locale: const Locale('en'),
        overrides: [
          viewSizeProvider.overrideWithBuild((_, _) => const Size(800, 1000)),
        ],
        child: SmartConnectView(platformApp: platformApp),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('only confirming the notice saves acknowledgement', (
    tester,
  ) async {
    await open(tester);
    final alert = find.byType(AlertDialog);
    expect(tester.widget<AlertDialog>(alert).title, 'Using Smart Connect');
    expect(tester.widget<AlertDialog>(alert).actions, hasLength(1));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(alert, findsNothing);
    expect(writes, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    await tester.tap(
      find.descendant(of: alert, matching: find.byType(TextButton)),
    );
    await tester.pumpAndSettle();
    expect(alert, findsNothing);
    expect(writes, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    expect(alert, findsNothing);
    expect(writes, 1);
  });

  testWidgets('shows the time field only for custom and saves seconds', (
    tester,
  ) async {
    acknowledged = true;
    await open(tester);
    expect(find.byType(EditableText), findsNothing);
    await tester.tap(find.text('Automatic disconnect'));
    await tester.pumpAndSettle();
    final options = find.descendant(
      of: find.byType(PopupMenu),
      matching: find.byType(Scrollable),
    );
    final custom = find.descendant(
      of: find.byType(PopupMenu),
      matching: find.text('Custom'),
    );
    await tester.scrollUntilVisible(custom, 120, scrollable: options);
    await tester.tap(custom.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '45');
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(seconds, 45);
    await tester.tap(find.text('Automatic disconnect'));
    await tester.pumpAndSettle();
    final preset = find.descendant(
      of: find.byType(PopupMenu),
      matching: find.text('30 seconds'),
    );
    await tester.scrollUntilVisible(preset, -120, scrollable: options);
    await tester.tap(preset.hitTestable());
    await tester.pumpAndSettle();
    expect(seconds, 30);
    expect(find.byType(EditableText), findsNothing);
  });

  testWidgets('selected filter and search preserve the saved app selection', (
    tester,
  ) async {
    acknowledged = true;
    grantApps = true;
    accessibility = 'running';
    installed = [
      {'package': 'test.alpha', 'label': 'Alpha App'},
      {'package': 'test.beta', 'label': 'Beta App'},
    ];
    selected = ['test.alpha'];
    await open(tester);
    final filter = find.text('Selected');
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Alpha App'));
    expect(find.text('Beta App'), findsNothing);
    await tester.ensureVisible(find.text('All apps'));
    await tester.tap(find.text('All apps'));
    await tester.pumpAndSettle();
    final search = find.byType(EditableText);
    await tester.ensureVisible(search);
    await tester.enterText(search, 'test.beta');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Beta App'));
    expect(find.text('Alpha App'), findsNothing);
    expect(selected, ['test.alpha']);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('shows and clears permission warnings in ${mode.name}', (
      tester,
    ) async {
      acknowledged = true;
      await open(tester, mode: mode);
      final disabled = find.text(
        'Enable Monex Flow in Android Accessibility settings',
      );
      final appsHelp = find.text(
        'Grant access to the installed app list so you can choose apps that trigger Smart Connect.',
      );
      expect(calls, isNot(contains('smartConnectApps')));
      final scheme = tester.element(disabled).colorScheme;
      expect(
        scheme.brightness,
        mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
      );
      final color = scheme.error;
      final textLuminance = color.computeLuminance();
      final backgroundLuminance = scheme.surface.computeLuminance();
      final contrast = (textLuminance + 0.05) / (backgroundLuminance + 0.05);
      expect(
        contrast >= 1 ? contrast : 1 / contrast,
        greaterThanOrEqualTo(4.5),
      );
      expect(tester.widget<Text>(disabled).style?.color, color);
      expect(tester.widget<Text>(appsHelp).style?.color, color);

      accessibility = 'unavailable';
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('smartConnectServiceChanged'),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(disabled, findsNothing);
      final unavailable = find.text(
        'Accessibility is enabled, but the service is unavailable',
      );
      expect(tester.widget<Text>(unavailable).style?.color, color);

      accessibility = 'running';
      grantApps = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(unavailable, findsNothing, reason: calls.toString());
      expect(appsHelp, findsNothing);
      expect(find.text('Accessibility service is running'), findsOneWidget);
    });
  }
}
