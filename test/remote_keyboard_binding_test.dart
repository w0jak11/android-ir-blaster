import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irblaster_controller/l10n/app_localizations.dart';
import 'package:irblaster_controller/state/last_action_strip.dart';
import 'package:irblaster_controller/utils/ir.dart';
import 'package:irblaster_controller/utils/remote.dart';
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
  });

  testWidgets('remote sends once per press and ignores keys behind dialogs',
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
      buttons: [power.copyWith(keyboardBinding: binding)],
    );
    await tester.pumpWidget(app(RemoteView(remote: remote)));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    expect(sends, 0);

    const logical = LogicalKeyboardKey.keyQ;
    const physical = PhysicalKeyboardKey.keyA;
    await tester.sendKeyDownEvent(logical, physicalKey: physical);
    await tester.sendKeyRepeatEvent(logical, physicalKey: physical);
    await tester.sendKeyUpEvent(logical, physicalKey: physical);
    await tester.pumpAndSettle();
    expect(sends, 1);

    final context = tester.element(find.byType(RemoteView));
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
    clearLastAction();
  });
}
