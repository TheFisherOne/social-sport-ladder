import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:social_sport_ladder/Utilities/person_outline_icon.dart';

void main() {
  testWidgets('draws a person without a font at the requested size and color',
      (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: const PersonOutlineIcon(size: 48, color: Colors.red),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(PersonOutlineIcon)), const Size(48, 48));
    expect(find.byType(Icon), findsNothing);

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final pixels =
          (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int channel(int x, int y, int offset) =>
          pixels.getUint8((y * image.width + x) * 4 + offset);

      expect(channel(24, 8, 0), greaterThan(200));
      expect(channel(24, 8, 1), lessThan(80));
      expect(channel(24, 8, 3), greaterThan(200));
      expect(channel(24, 16, 3), 0);
      expect(channel(24, 38, 3), 255);
      expect(channel(0, 0, 3), 0);
      image.dispose();
    });
  });
}
