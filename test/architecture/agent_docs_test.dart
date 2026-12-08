import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menjaga instruksi agent tetap ringkas dan rujukannya valid.
String _read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

int _size(String path) => utf8.encode(_read(path)).length;

String _slash(FileSystemEntity e) => e.path.replaceAll(r'\', '/');

List<String> _markdown(String dir) => Directory(dir).existsSync()
    ? Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .map(_slash)
        .where((p) => p.endsWith('.md'))
        .toList()
    : [];

/// Baris `name:` dan `description:` dari frontmatter.
List<String> _frontmatter(String path) => _read(path)
    .split('\n---')
    .first
    .split('\n')
    .where((l) => l.startsWith('name:') || l.startsWith('description:'))
    .toList();

void main() {
  test('ukuran dokumen agent dibatasi', () {
    final tooBig = <String>[
      if (_size('AGENTS.md') > 4500) 'AGENTS.md',
      for (final p in _markdown('docs/agents'))
        if (_size(p) > 8 * 1024) p,
      for (final p in _markdown('docs/superpowers/plans'))
        if (_size(p) > 15 * 1024) p,
    ];
    expect(tooBig, isEmpty);
  });

  test('path yang dirujuk dokumen agent ada', () {
    final ref = RegExp(
      r'`((?:lib|test|docs|tool|supabase|\.agents|\.claude|\.githooks|\.github)/[\w./-]*)`',
    );
    final missing = <String>[
      for (final doc in [
        'AGENTS.md',
        ..._markdown('docs/agents'),
        ..._markdown('.agents'),
        ..._markdown('.claude/agents'),
        ..._markdown('.claude/skills'),
      ])
        for (final m in ref.allMatches(_read(doc)))
          if (FileSystemEntity.typeSync(m[1]!) ==
              FileSystemEntityType.notFound)
            '$doc -> ${m[1]}',
    ];
    expect(missing, isEmpty);
  });

  test('skill .claude menunjuk skill .agents yang sama', () {
    Set<String> names(String dir) => Directory(dir)
        .listSync()
        .whereType<Directory>()
        .map((d) => _slash(d).split('/').last)
        .toSet();
    final skills = names('.agents/skills');
    expect(names('.claude/skills'), skills);
    for (final s in skills) {
      final source = '.agents/skills/$s/SKILL.md';
      final stub = '.claude/skills/$s/SKILL.md';
      expect(_frontmatter(source), hasLength(2), reason: source);
      expect(_frontmatter(stub), _frontmatter(source), reason: stub);
      expect(_read(stub), contains(source));
    }
  });
}
