// The audit of every text field, kept honest: a new one names its keyboard key, and reaches the user inside
// KeyboardFrame (lib/core/widgets/keyboard.dart), which gives it "تم" and the tap outside.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The text from [start] to the parenthesis that closes the one opened there.
String _call(String source, int start) {
  var depth = 0;
  for (var i = source.indexOf('(', start); i < source.length; i++) {
    if (source[i] == '(') depth++;
    if (source[i] == ')' && --depth == 0) return source.substring(start, i);
  }
  return source.substring(start);
}

void main() {
  final files = {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart')) f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
  };

  test('TC-UNIT-113 every text field in lib/ names its keyboard action', () {
    var fields = 0;
    final silent = <String>[];
    files.forEach((path, source) {
      for (final m in RegExp(r'(?<![\w.])(TextField|TextFormField|CupertinoTextField|EditableText)\(').allMatches(source)) {
        fields++;
        if (!_call(source, m.start).contains('textInputAction:')) {
          silent.add('$path:${'\n'.allMatches(source.substring(0, m.start)).length + 1}');
        }
      }
    });
    expect(silent, isEmpty);
    expect(fields, greaterThan(20), reason: 'the search still finds the fields');
  });

  test('TC-UNIT-114 both apps are inside the keyboard frame', () {
    final apps = files.entries.where((e) => RegExp(r'(?<!\w)MaterialApp\(').hasMatch(e.value));
    expect({for (final e in apps) e.key: e.value.contains('KeyboardFrame(child:')},
        {'lib/main.dart': true, 'lib/admin/shell.dart': true});
  });
}
