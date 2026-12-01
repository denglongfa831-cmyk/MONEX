import 'dart:async';

import 'package:fl_clash/common/preferences.dart';
import 'package:fl_clash/views/release_notice.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('records acknowledgement per installed build', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await preferences.rebind();
    await tester.pumpWidget(
      const TestApp(locale: Locale('zh'), child: SizedBox.expand()),
    );

    final first = showReleaseNotice('1.0+2007');
    await tester.pumpAndSettle();
    expect(find.text('Monex Flow 版本更新'), findsOneWidget);
    expect(find.text('MoQiu'), findsOneWidget);
    expect(await preferences.getReleaseNoticeSeen(), isNull);

    await tester.tap(find.text('开始使用'));
    await tester.pumpAndSettle();
    expect(await first, isTrue);
    await preferences.rebind();
    expect(await showReleaseNotice('1.0+2007'), isFalse);

    unawaited(showReleaseNotice('1.0+2008'));
    await tester.pumpAndSettle();
    expect(find.text('开始使用'), findsOneWidget);
    await tester.tap(find.text('开始使用'));
    await tester.pumpAndSettle();
    expect(await preferences.getReleaseNoticeSeen(), '1.0+2008');
  });
}
