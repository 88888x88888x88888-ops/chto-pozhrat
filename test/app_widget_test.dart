import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chto_pozhrat/main.dart';

void main() {
  testWidgets('ChtoPozhratApp renders cookbook and navigation on desktop layout',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const ProviderScope(child: ChtoPozhratApp()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));

    expect(find.text('Что пожрать?'), findsWidgets);
    expect(find.text('Меню недели'), findsOneWidget);
    expect(find.text('Чё купила?'), findsOneWidget);
    expect(find.text('Домашний борщ на говядине'), findsOneWidget);
  });
}
