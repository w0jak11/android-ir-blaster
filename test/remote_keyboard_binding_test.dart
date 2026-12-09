import 'dart:ui' show KeyEventDeviceType;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irblaster_controller/l10n/app_localizations.dart';
import 'package:irblaster_controller/state/last_action_strip.dart';
import 'package:irblaster_controller/utils/ir.dart';
import 'package:irblaster_controller/utils/remote.dart';
import 'package:irblaster_controller/utils/remote_grid_layout.dart';
import 'package:irblaster_controller/widgets/keyboard_binding_tile.dart';
import 'package:irblaster_controller/widgets/remote_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

const power = IRButton(
  id: 'power',
  image: 'Power',
  isImage: false,
  frequency: 38000,
  rawData: '9000 4500 560 560',
);
const volume = IRButton(id: 'volume', image: 'Volume', isImage: false);
final binding = (usbHidUsage: PhysicalKeyboardKey.keyA.usbHidUsage, label: 'a');

void pressDirectionalKey() {
  const event = KeyDownEvent(
    physicalKey: PhysicalKeyboardKey.arrowUp,
    logicalKey: LogicalKeyboardKey.arrowUp,
    timeStamp: Duration.zero,
    deviceType: KeyEventDeviceType.directionalPad,
  );
  // The widget tester's key simulation always uses the keyboard device type.
  // ignore: deprecated_member_use
  ServicesBinding.instance.keyEventManager.keyMessageHandler!(
    // ignore: deprecated_member_use
    const KeyMessage([event], null),
  );
}

Widget app(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

void main() {
  test('keyboard binding survives remote serialization and button edits', () {
    final remote = Remote(
      name: 'TV',
      buttons: [power.copyWith(keyboardBinding: binding), volume],
    );
    final restored = Remote.fromJson(remote.toJson());
    expect(
      restored.buttons.first.copyWith(image: 'On').keyboardBinding,
      binding,
    );
    expect(restored.buttons.last.keyboardBinding, isNull);
  });

  testWidgets('a physical key can be reassigned and removed', (tester) async {
    final buttons = [power.copyWith(keyboardBinding: binding), volume];
    await tester.pumpWidget(app(Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => editKeyboardBinding(context, buttons, buttons.last),
          child: const Text('Bind volume'),
        ),
      ),
    )));

    await tester.tap(find.text('Bind volume'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    expect(buttons.first.keyboardBinding, isNull);
    expect(buttons.last.keyboardBinding?.usbHidUsage, binding.usbHidUsage);

    await tester.tap(find.text('Bind volume'));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(AlertDialog));
    await tester.tap(find.text(AppLocalizations.of(context)!.remove));
    await tester.pumpAndSettle();
    expect(buttons.last.keyboardBinding, isNull);

    await tester.tap(find.text('Bind volume'));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    pressDirectionalKey();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      buttons.last.keyboardBinding?.usbHidUsage,
      PhysicalKeyboardKey.arrowUp.usbHidUsage,
    );
  });

  for (final layout in ['compact', 'comfort', 'custom']) {
    testWidgets('$layout remote shows the pressed key and sends once',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      var sends = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(platform, (call) async {
        if (call.method == 'performHaptic') return true;
        if (call.method == 'transmitRaw') {
          sends++;
          return true;
        }
        return {'hasInternal': true};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(platform, null));

      final remote = Remote(
        name: 'TV',
        useNewStyle: layout == 'comfort',
        gridLayout: layout == 'custom'
            ? RemoteGridLayout(columns: 2, cells: ['power', 'arrow'])
            : null,
        buttons: [
          power.copyWith(keyboardBinding: binding),
          power.copyWith(
            id: 'arrow',
            image: 'Up',
            keyboardBinding: (
              usbHidUsage: PhysicalKeyboardKey.arrowUp.usbHidUsage,
              label: 'Arrow Up',
            ),
          ),
        ],
      );
      await tester.pumpWidget(app(RemoteView(remote: remote)));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(RemoteView));
      final routeFocus = FocusScope.of(context);
      routeFocus.requestScopeFocus();
      await tester.pump();
      expect(routeFocus.hasPrimaryFocus, isTrue);

      double scaleOf(String label) {
        final animation = find.ancestor(
          of: find.text(label),
          matching: find.byType(AnimatedScale),
        );
        return tester.widget<AnimatedScale>(animation).scale;
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pump();
      expect(sends, 0);
      expect(scaleOf('Power'), 1);

      const logical = LogicalKeyboardKey.keyQ;
      const physical = PhysicalKeyboardKey.keyA;
      await tester.sendKeyDownEvent(logical, physicalKey: physical);
      await tester.sendKeyRepeatEvent(logical, physicalKey: physical);
      await tester.sendKeyUpEvent(logical, physicalKey: physical);
      await tester.pump();
      expect(sends, 1);
      final pressedScale = scaleOf('Power');
      expect(pressedScale, lessThan(1));
      expect(scaleOf('Up'), 1);

      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expect(scaleOf('Power'), 1);

      final touch = await tester.startGesture(
        tester.getCenter(find.text('Power')),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(scaleOf('Power'), pressedScale);
      await touch.cancel();
      await tester.pumpAndSettle();
      expect(scaleOf('Power'), 1);

      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('Dialog')),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(logical, physicalKey: physical);
      await tester.pumpAndSettle();
      expect(sends, 1);

      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(logical, physicalKey: physical);
      await tester.pumpAndSettle();
      expect(sends, 2);

      pressDirectionalKey();
      await tester.pump();
      expect(sends, 3);
      expect(scaleOf('Up'), lessThan(1));
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expect(scaleOf('Up'), 1);
      clearLastAction();
    });
  }
}
