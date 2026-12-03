import 'package:basma/core/theme/theme.dart';
import 'package:basma/core/widgets/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('components render RTL without overflow', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildBasmaTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(children: const [
            MsgBanner(tone: Tone.ok, title: 'السيرفر يعمل', body: 'Basma API'),
            SimilarityPill(similarity: 94, status: 'match'),
            BButton(label: 'تسجيل الدخول'),
            ScoreRing(value: 94, color: Colors.green),
          ]),
        ),
      ),
    ));
    expect(find.text('السيرفر يعمل'), findsOneWidget);
    expect(find.text('94%'), findsNWidgets(2));
  });
}
