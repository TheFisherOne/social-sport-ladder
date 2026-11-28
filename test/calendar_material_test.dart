// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:table_calendar/table_calendar.dart';

void main() {
  testWidgets('calendar renders and navigates inside the app Material scaffold',
      (tester) async {
    final firstDay = DateTime(2025, 1, 1);
    final lastDay = DateTime(2025, 12, 31);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TableCalendar(
          firstDay: firstDay,
          lastDay: lastDay,
          focusedDay: DateTime(2025, 6, 15),
          headerStyle: const HeaderStyle(formatButtonVisible: false),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('June 2025'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('July 2025'), findsOneWidget);
  });
}
