// The phone's keyboard, once for the whole app and the dashboard: every text field on every screen, sheet and dialog
// closes it with a tap anywhere outside the field, or with "تم" on the bar above the keyboard. No field asks for
// this; it only names its textInputAction (test/unit/fields_test.dart checks that each one does).

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/theme/app_theme.dart';

/// Closes the keyboard: "I finished typing".
void closeKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

bool _isField(FocusNode? n) => n?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

/// The text fields of the screen being typed in, from top to bottom, and which of them has the cursor.
(List<FocusNode>, int) _fields() {
  final now = FocusManager.instance.primaryFocus;
  if (!_isField(now)) return (const [], -1);
  final all = [...now!.enclosingScope!.traversalDescendants.where(_isField)]
    ..sort((a, b) => a.rect.top.compareTo(b.rect.top));
  return (all, all.indexOf(now));
}

/// The next text field, for `onEditingComplete` beside TextInputAction.next; the keyboard closes after the last one.
/// Flutter's own "next" stops at the button that shows the password, which closes the keyboard.
void nextField() {
  final (all, i) = _fields();
  i >= 0 && i + 1 < all.length ? all[i + 1].requestFocus() : closeKeyboard();
}

void _previousField() {
  final (all, i) = _fields();
  if (i > 0) all[i - 1].requestFocus();
}

/// A field's scrollPadding where the main button scrolls with the page: while the keyboard is open, [below] points under
/// the cursor stay in sight too, down to that button. [context] is the page's own, above its Scaffold.
EdgeInsets keepBelow(BuildContext context, double below) =>
    EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom > 0 ? below : 20);

/// Around the whole app, in MaterialApp.builder. While the keyboard is up, pages, sheets and dialogs below also leave
/// room for the bar ([MediaQueryData.viewInsets]), so their main button stays above both.
class KeyboardFrame extends StatelessWidget {
  const KeyboardFrame({super.key, required this.child});
  final Widget child;

  static const barHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context), keyboard = media.viewInsets.bottom;
    // Safari on the iPhone draws its own bar, with ✓, above every keyboard.
    final bar = keyboard > 0 && !(kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);
    return Stack(children: [
      MediaQuery(
        data: bar ? media.copyWith(viewInsets: media.viewInsets.copyWith(bottom: keyboard + barHeight)) : media,
        child: child,
      ),
      // One more part of the group every text field is in, its icons and copy menu too: it hears each touch outside all
      // of them. A field alone ignores touches in the phone apps.
      TextFieldTapRegion(
        onTapOutside: (_) {
          if (_isField(FocusManager.instance.primaryFocus)) closeKeyboard();
        },
        child: const SizedBox.shrink(),
      ),
      if (bar) Positioned(left: 0, right: 0, bottom: keyboard, height: barHeight, child: const _Bar()),
    ]);
  }
}

class _Bar extends StatelessWidget {
  const _Bar();

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
        child: Material(
          color: C.group,
          shape: const Border(top: BorderSide(color: C.line, width: 0.6)),
          child: ListenableBuilder(
            listenable: FocusManager.instance,
            builder: (context, _) {
              final (all, i) = _fields();
              return Row(children: [
                if (all.length > 1) ...[
                  IconButton(
                    key: const Key('keyboard-previous'),
                    onPressed: i > 0 ? _previousField : null,
                    icon: const Icon(Symbols.keyboard_arrow_up_rounded, semanticLabel: 'الخانة السابقة'),
                  ),
                  IconButton(
                    key: const Key('keyboard-next'),
                    onPressed: i + 1 < all.length ? nextField : null,
                    icon: const Icon(Symbols.keyboard_arrow_down_rounded, semanticLabel: 'الخانة التالية'),
                  ),
                ],
                const Spacer(),
                TextButton.icon(
                  key: const Key('keyboard-done'),
                  onPressed: closeKeyboard,
                  icon: const Icon(Symbols.check_rounded),
                  label: const Text('تم'),
                ),
              ]);
            },
          ),
        ),
      );
}
