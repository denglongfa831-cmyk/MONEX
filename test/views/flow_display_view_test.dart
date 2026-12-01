import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/flow_display.dart';
import 'package:fl_clash/widgets/flow_display_preview.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final channel = App().methodChannel;
  const streamChannel = MethodChannel('$packageName/flowPreview');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const defaults = <String, Object?>{
    'capsule': 'usage',
    'order': ['state', 'node', 'usage', 'up', 'down', 'delay', 'elapsed'],
    'visible': ['state', 'node', 'usage'],
    'disconnect': true,
    'changeNode': true,
  };
  late Map<Object?, Object?> settings;
  late bool allowSave;

  setUp(() {
    settings = {...defaults};
    allowSave = true;
    messenger.setMockMethodCallHandler(streamChannel, (_) async => null);
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'flowDisplayGet':
          return {'settings': settings, 'liveUpdates': true};
        case 'flowDisplaySet':
          if (!allowSave) return false;
          final next = call.arguments as Map<Object?, Object?>;
          settings = next.isEmpty ? {...defaults} : next;
          return true;
        default:
          throw MissingPluginException(call.method);
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(streamChannel, null);
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> open(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.light,
    Size screen = const Size(360, 660),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = screen;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      TestApp(
        themeMode: mode,
        darkTheme: ThemeData(brightness: Brightness.dark),
        locale: const Locale('en'),
        overrides: [viewSizeProvider.overrideWithBuild((_, _) => screen)],
        homeBuilder: (child) => Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child,
          ),
        ),
        child: const FlowDisplayView(),
      ),
    );
    await tester.pumpAndSettle();
  }

  const liveValues = {
    'values': {
      'state': 'VPN connected',
      'node': 'Current node: HK 02',
      'usage': '8 MB',
      'delay': 'Latency: 90 ms',
    },
    'compactValues': {'usage': '8MB', 'node': 'HK 02'},
    'delayTone': 'fast',
  };

  Future<void> sendPreview(
    WidgetTester tester,
    Map<String, Object?> values,
  ) async {
    await messenger.handlePlatformMessage(
      streamChannel.name,
      const StandardMethodCodec().encodeSuccessEnvelope(values),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  FlowPreview preview(WidgetTester tester) =>
      tester.widget<FlowPreview>(find.byType(FlowPreview));

  Future<void> expand(WidgetTester tester) async {
    final segment = find.text('Expanded view');
    await tester.ensureVisible(segment);
    await tester.tap(segment);
    await tester.pumpAndSettle();
  }

  final resetButton = find.byWidgetPredicate(
    (widget) => widget is IconButton && widget.tooltip == 'Restore defaults',
  );

  Future<void> openReset(WidgetTester tester) async {
    await tester.tap(resetButton);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  Finder resetAction(String label) => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(TextButton, label),
  );

  testWidgets('labels examples and swaps them for the live capsule', (
    tester,
  ) async {
    await open(tester, mode: ThemeMode.dark);
    await sendPreview(tester, {});
    expect(find.text('Example data'), findsOneWidget);
    expect(preview(tester).capsuleText, '248 MB');
    expect(find.text('Quick actions'), findsNothing);

    await sendPreview(tester, liveValues);
    expect(find.text('Example data'), findsNothing);
    expect(preview(tester).capsuleText, '8MB');

    await tester.tap(find.text('Right side'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Current node'));
    await tester.pumpAndSettle();
    expect(settings['capsule'], 'node');
    expect(preview(tester).capsuleText, 'HK 02');

    await expand(tester);
    expect(find.text('Right side'), findsNothing);
    expect(preview(tester).expanded, isTrue);
    expect(preview(tester).fields.map((item) => item.text), [
      'VPN connected',
      'Current node: HK 02',
      '8 MB',
    ]);
  });

  testWidgets('long-press reorder updates the stored order and preview', (
    tester,
  ) async {
    await open(tester);
    await sendPreview(tester, liveValues);
    await expand(tester);
    final node = find.byKey(const ValueKey('flow-drag-node'));
    final state = find.byKey(const ValueKey('flow-drag-state'));
    await tester.scrollUntilVisible(node, 100);
    await Scrollable.ensureVisible(tester.element(node), alignment: 0.55);
    await tester.pumpAndSettle();
    expect(node.hitTestable(), findsOneWidget);
    expect(state.hitTestable(), findsOneWidget);
    final from = tester.getCenter(node);
    final to = tester.getCenter(state);
    final drag = await tester.startGesture(from);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 30));
    await drag.moveTo(Offset.lerp(from, to, 0.6)!);
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveTo(to);
    await tester.pump(const Duration(milliseconds: 250));
    await drag.up();
    await tester.pumpAndSettle();
    expect((settings['order'] as List).take(2), ['node', 'state']);
    expect(preview(tester).fields.first.text, 'Current node: HK 02');
    expect(tester.takeException(), isNull);
  });

  testWidgets('visibility updates the preview and is retained on reopening', (
    tester,
  ) async {
    await open(tester);
    await sendPreview(tester, liveValues);
    await expand(tester);

    final latency = find.byWidgetPredicate(
      (widget) => widget is Switch && widget.semanticLabel == 'Node delay',
    );
    await tester.scrollUntilVisible(latency, 130);
    await Scrollable.ensureVisible(tester.element(latency), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(latency);
    await tester.pumpAndSettle();
    expect(settings['visible'], contains('delay'));

    final disconnect = find.byWidgetPredicate(
      (widget) => widget is Switch && widget.semanticLabel == 'Disconnect',
    );
    await tester.scrollUntilVisible(disconnect, 130);
    await Scrollable.ensureVisible(tester.element(disconnect), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(disconnect);
    await tester.pumpAndSettle();
    expect(settings['disconnect'], false);
    expect(settings['changeNode'], true);

    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    await sendPreview(tester, liveValues);
    await expand(tester);
    expect(preview(tester).disconnectLabel, isNull);
    expect(preview(tester).changeNodeLabel, 'Change node');
    final delay = preview(tester).fields.last;
    expect(delay.text, 'Latency: 90 ms');
    expect(delay.color, const Color(0xFF83E0AB));
  });

  testWidgets('custom title updates the preview, persists and resets', (
    tester,
  ) async {
    await open(tester);
    await expand(tester);
    final title = find.text('Display title');
    await tester.ensureVisible(title);
    await tester.tap(title);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Evening route');
    await tester.pumpAndSettle();
    final alert = find.byType(AlertDialog);
    await tester.tap(
      find.descendant(of: alert, matching: find.byType(TextButton)).last,
    );
    await tester.pumpAndSettle();
    expect(settings['title'], 'Evening route');
    expect(preview(tester).appTitle, 'Evening route');

    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    await expand(tester);
    expect(preview(tester).appTitle, 'Evening route');
    await tester.ensureVisible(title);
    await tester.tap(title);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: alert, matching: find.byType(TextButton)).first,
    );
    await tester.pumpAndSettle();
    expect(settings['title'], '');
    expect(preview(tester).appTitle, appName);
  });

  testWidgets('restore defaults requires confirmation', (tester) async {
    settings = {...defaults, 'disconnect': false, 'capsule': 'node'};
    await open(tester);
    await openReset(tester);
    await tester.tap(resetAction('Cancel'));
    await tester.pumpAndSettle();
    expect(settings['disconnect'], false);
    expect(settings['capsule'], 'node');

    await openReset(tester);
    await tester.tap(resetAction('Restore defaults'));
    await tester.pumpAndSettle();
    expect(settings, defaults);
  });

  testWidgets('reports a rejected save and retains the previous preview', (
    tester,
  ) async {
    settings = {...defaults, 'disconnect': false};
    allowSave = false;
    await open(tester);
    await openReset(tester);
    await tester.tap(resetAction('Restore defaults'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not load or save Fluid Cloud settings.'),
      findsOneWidget,
    );
    expect(settings['disconnect'], false);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('fits both modes at 320dp with large text in ${mode.name}', (
      tester,
    ) async {
      settings = {...defaults, 'visible': defaults['order']};
      await open(
        tester,
        mode: mode,
        screen: const Size(320, 600),
        textScale: 2,
      );
      await sendPreview(tester, {
        ...liveValues,
        'values': {
          ...liveValues['values']! as Map<String, String>,
          'node':
              'Current node: A long Hong Kong proxy endpoint for the mobile preview',
        },
      });
      await expand(tester);
      expect(preview(tester).fields, hasLength(7));
      final actions = find.text('Quick actions');
      await tester.scrollUntilVisible(actions, 160);
      await Scrollable.ensureVisible(tester.element(actions), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(actions.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
