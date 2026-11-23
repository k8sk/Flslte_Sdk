import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Directories the layering rules talk about, relative to the package root.
const _sources = 'lib/src';

/// Modules a model may import: pure constants and pure codec helpers.
const _modelAllowedCore = <String>{'core/config/constants/', 'core/utils/'};

/// Modules no model may ever reach.
const _modelForbiddenCore = <String>{
  'core/error/',
  'core/http/',
  'core/auth/',
  'core/logging/',
  'core/response/',
};

List<String> _importsOf(File file) {
  final imports = <String>[];
  for (final line in file.readAsLinesSync()) {
    final match = RegExp(r"""^import\s+'([^']+)'""").firstMatch(line.trim());
    if (match != null) {
      imports.add(match.group(1)!);
    }
  }
  return imports;
}

Iterable<File> _dartFilesIn(String directory) => Directory(directory)
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));

String _relative(String path) =>
    path.replaceAll('\\', '/').replaceAll(RegExp(r'^.*?lib/src/'), '');

void main() {
  group('models stay pure', () {
    test('never import error, http, auth, logging or response', () {
      final offenders = <String>[];
      for (final file in _dartFilesIn('$_sources/models')) {
        for (final import in _importsOf(file)) {
          final resolved = _resolve(_relative(file.path), import);
          final forbidden = _modelForbiddenCore.any(resolved.contains);
          if (forbidden) {
            offenders.add('${_relative(file.path)} -> $import');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    test('only reach core constants and codec utilities', () {
      final offenders = <String>[];
      for (final file in _dartFilesIn('$_sources/models')) {
        for (final import in _importsOf(file)) {
          final resolved = _resolve(_relative(file.path), import);
          if (!resolved.contains('core/')) {
            continue;
          }
          if (!_modelAllowedCore.any(resolved.contains)) {
            offenders.add('${_relative(file.path)} -> $import');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });

  group('core stays below', () {
    test('never imports panels or contracts', () {
      final offenders = <String>[];
      for (final file in _dartFilesIn('$_sources/core')) {
        for (final import in _importsOf(file)) {
          if (import.contains('panels/') || import.contains('contracts/')) {
            offenders.add('${_relative(file.path)} -> $import');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });

  group('contracts depend on models only', () {
    test('never import dio or core', () {
      final offenders = <String>[];
      for (final file in _dartFilesIn('$_sources/contracts')) {
        for (final import in _importsOf(file)) {
          if (import.startsWith('package:dio') || import.contains('core/')) {
            offenders.add('${_relative(file.path)} -> $import');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });

  group('panels stay apart', () {
    test('v2board never imports xboard', () {
      final offenders = <String>[];
      for (final file in _dartFilesIn('$_sources/panels/v2board')) {
        for (final import in _importsOf(file)) {
          if (import.contains('xboard')) {
            offenders.add('${_relative(file.path)} -> $import');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    test('xboard never imports v2board', () {
      final offenders = <String>[];
      for (final file in _dartFilesIn('$_sources/panels/xboard')) {
        for (final import in _importsOf(file)) {
          if (import.contains('v2board')) {
            offenders.add('${_relative(file.path)} -> $import');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });

  group('public surface', () {
    test('only the barrel exports src/', () {
      final barrel = File('lib/flslte_sdk.dart').readAsLinesSync();
      final exports = barrel
          .where((line) => line.trimLeft().startsWith('export '))
          .toList();
      expect(exports, isNotEmpty);
      for (final line in exports) {
        expect(line, contains('src/'));
      }
    });
  });
}

/// Resolves a relative import from [fromFile] into a normalised `lib/src/...`
/// path so the rule checks can match on a stable shape.
String _resolve(String fromFile, String import) {
  if (import.startsWith('package:')) {
    return import;
  }
  final fromDir = fromFile.split('/')..removeLast();
  final parts = <String>[...fromDir];
  for (final segment in import.split('/')) {
    if (segment == '.' || segment.isEmpty) {
      continue;
    }
    if (segment == '..') {
      if (parts.isNotEmpty) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(segment);
  }
  return parts.join('/');
}
