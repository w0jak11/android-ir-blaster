import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:irblaster_controller/l10n/l10n.dart';
import 'package:irblaster_controller/utils/remote.dart';

class KeyboardBindingTile extends StatelessWidget {
  const KeyboardBindingTile({
    super.key,
    required this.button,
    required this.onTap,
    this.contentPadding,
  });

  final IRButton button;
  final VoidCallback onTap;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    final label = button.keyboardBinding?.label;
    return ListTile(
      contentPadding: contentPadding,
      leading: const Icon(Icons.keyboard_outlined),
      title: Text(context.l10n.remoteKeyboardKey),
      subtitle: label == null ? null : Text(label),
      onTap: onTap,
    );
  }
}

Future<bool> editKeyboardBinding(
  BuildContext context,
  List<IRButton> buttons,
  IRButton button,
) async {
  final String buttonId = button.id;
  final result = await showDialog<({KeyboardBinding? binding})>(
    context: context,
    builder: (_) => _KeyboardBindingDialog(
      canRemove: button.keyboardBinding != null,
    ),
  );
  if (result == null || !context.mounted) return false;
  final index = buttons.indexWhere((candidate) => candidate.id == buttonId);
  if (index < 0) return false;

  final binding = result.binding;
  for (var i = 0; i < buttons.length; i++) {
    final candidate = buttons[i];
    if (i == index) {
      buttons[i] = candidate.copyWith(
        keyboardBinding: binding,
        clearKeyboardBinding: binding == null,
      );
    } else if (binding != null &&
        candidate.keyboardBinding?.usbHidUsage == binding.usbHidUsage) {
      buttons[i] = candidate.copyWith(clearKeyboardBinding: true);
    }
  }
  return true;
}

class _KeyboardBindingDialog extends StatefulWidget {
  const _KeyboardBindingDialog({required this.canRemove});

  final bool canRemove;

  @override
  State<_KeyboardBindingDialog> createState() => _KeyboardBindingDialogState();
}

class _KeyboardBindingDialogState extends State<_KeyboardBindingDialog> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_captureKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_captureKey);
    super.dispose();
  }

  KeyEventResult _captureKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.synthesized ||
        ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }

    final usage = event.physicalKey.usbHidUsage;
    if (usage <= 0) return KeyEventResult.ignored;
    final label = event.logicalKey.keyLabel;
    final KeyboardBinding binding = (
      usbHidUsage: usage,
      label: label.isEmpty ? '0x${usage.toRadixString(16)}' : label,
    );
    Navigator.of(context).pop((binding: binding));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(context.l10n.remoteKeyboardKey),
        content: Text(context.l10n.remotePressKeyboardKey),
        actions: [
          if (widget.canRemove)
            TextButton(
              onPressed: () => Navigator.of(context).pop((binding: null)),
              child: Text(context.l10n.remove),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.cancel),
          ),
        ],
      );
}
