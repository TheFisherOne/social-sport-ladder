import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:social_sport_ladder/Utilities/html_none.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('shows update instructions for $platform', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(builder: (context) => reloadHtml(context, 99)),
        ),
      ));

      if (platform == TargetPlatform.iOS) {
        expect(
          find.textContaining('Please open TestFlight and update the app'),
          findsOneWidget,
        );
        expect(find.textContaining('Android'), findsNothing);
        expect(find.textContaining('Google Play'), findsNothing);
        expect(find.textContaining('Play Store'), findsNothing);
      } else {
        expect(find.textContaining('update the Android app'), findsOneWidget);
        expect(find.text('Open Google Play'), findsOneWidget);
        expect(find.textContaining('TestFlight'), findsNothing);
      }
    });
  }
}
