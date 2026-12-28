import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pecule/l10n/l10n.dart';
import 'package:pecule/ui/widgets.dart';

import 'harness.dart';

/// How many amounts are blurred afresh in each frame.
int _blurs(WidgetTester tester) => tester
    .widgetList<ImageFiltered>(
      find.descendant(
        of: find.byType(Amount),
        matching: find.byType(ImageFiltered),
      ),
    )
    .where((w) => w.enabled)
    .length;

void main() {
  testApp(
    'the eye blurs the amounts without blurring them in each frame',
    const Size(390, 844),
    (tester) async {
      final amounts = find.byType(Amount).evaluate().length;
      expect(amounts, greaterThan(10));
      expect(_blurs(tester), 0);

      await tester.tap(find.bySemanticsLabel(l10n.navHideAmounts));
      await tester.pump();
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 32));
        expect(_blurs(tester), 0);
      }
      await settle(tester);
      expect(_blurs(tester), amounts);

      await tester.tap(find.bySemanticsLabel(l10n.navShowAmounts));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(_blurs(tester), 0);
      await settle(tester);
      expect(_blurs(tester), 0);
    },
  );
}
