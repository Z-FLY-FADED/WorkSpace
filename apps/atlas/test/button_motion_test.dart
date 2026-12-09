import 'package:atlas_workspace/core/theme/atlas_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const buttonKey = ValueKey('action');
  final action = find.byKey(buttonKey);

  Widget host(Widget button, {bool reduceMotion = false}) => MaterialApp(
    theme: buildAtlasTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(body: Center(child: button)),
  );

  Transform motion(WidgetTester tester) => tester.widget<Transform>(
    find.descendant(
      of: action,
      matching: find.byWidgetPredicate(
        (widget) => widget is Transform && !widget.transformHitTests,
      ),
    ),
  );

  testWidgets('Button hover and press provide feedback without changing size', (
    tester,
  ) async {
    var activations = 0;
    await tester.pumpWidget(
      host(
        FilledButton(
          key: buttonKey,
          onPressed: () => activations++,
          child: const Text('Save'),
        ),
      ),
    );
    final bounds = tester.getRect(action);
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    addTearDown(pointer.removePointer);

    await pointer.moveTo(bounds.center);
    await tester.pumpAndSettle();
    expect(motion(tester).transform.getTranslation().y, -1);

    await pointer.down(bounds.center);
    await tester.pumpAndSettle();
    expect(motion(tester).transform.getTranslation().y, 1);
    expect(motion(tester).transform.storage[0], lessThan(1));
    expect(tester.getRect(action), bounds);

    await pointer.up();
    await tester.pumpAndSettle();
    expect(activations, 1);
    await pointer.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(motion(tester).transform.isIdentity(), isTrue);
  });

  testWidgets('Reduced motion keeps the focus ring and keyboard action', (
    tester,
  ) async {
    var activations = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final focusManager = FocusManager.instance;
    final previousStrategy = focusManager.highlightStrategy;
    focusManager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => focusManager.highlightStrategy = previousStrategy);
    await tester.pumpWidget(
      host(
        OutlinedButton(
          key: buttonKey,
          focusNode: focus,
          onPressed: () => activations++,
          child: const Text('Open'),
        ),
        reduceMotion: true,
      ),
    );

    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(focus.hasPrimaryFocus, isTrue);
    expect(
      find.descendant(
        of: action,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is ShapeDecoration &&
              (widget.decoration as ShapeDecoration).shape is OutlinedBorder &&
              ((widget.decoration as ShapeDecoration).shape as OutlinedBorder)
                      .side
                      .color ==
                  AtlasColors.accent,
        ),
      ),
      findsOneWidget,
    );
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    addTearDown(pointer.removePointer);
    final center = tester.getCenter(action);
    await pointer.moveTo(center);
    await tester.pumpAndSettle();
    expect(motion(tester).transform.isIdentity(), isTrue);
    await pointer.down(center);
    await tester.pumpAndSettle();
    expect(motion(tester).transform.isIdentity(), isTrue);
    await pointer.up();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(activations, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Disabled icon button does not move or take focus', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      host(
        IconButton(
          key: buttonKey,
          focusNode: focus,
          onPressed: null,
          icon: const Icon(Icons.add),
        ),
      ),
    );
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    addTearDown(pointer.removePointer);
    await pointer.moveTo(tester.getCenter(action));
    await tester.pumpAndSettle();
    expect(motion(tester).transform.isIdentity(), isTrue);
    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
