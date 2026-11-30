import 'dart:io';

import 'package:easygit/git/git_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Future<String> _git(String dir, List<String> args) async {
  final result = await Process.run('git', args, workingDirectory: dir);
  if (result.exitCode != 0) {
    throw StateError('git ${args.join(' ')}: ${result.stderr}');
  }
  return (result.stdout as String).trim();
}

Future<String> _sourceRepository(Directory tmp) async {
  final source = '${tmp.path}/source'.replaceAll('\\', '/');
  await Directory('$source/docs').create(recursive: true);
  await Directory('$source/src/app').create(recursive: true);
  await Directory('$source/src/other').create(recursive: true);
  await File('$source/README.md').writeAsString('root\n');
  await File('$source/docs/guide.md').writeAsString('guide\n');
  await File('$source/src/app/main.dart').writeAsString('void main() {}\n');
  await File('$source/src/other/omitted.txt').writeAsString('omitted\n');
  await _git(source, ['init', '-b', 'main']);
  await _git(source, ['config', 'user.email', 'partial@example.com']);
  await _git(source, ['config', 'user.name', 'Partial Clone Test']);
  await _git(source, ['add', '.']);
  await _git(source, ['commit', '-m', 'source']);
  return source;
}

void main() {
  test('sparse clone checks out root files and selected folders only',
      () async {
    final tmp = await Directory.systemTemp.createTemp('easygit_sparse_clone');
    addTearDown(() => tmp.delete(recursive: true).catchError((_) => tmp));
    final source = await _sourceRepository(tmp);
    final clone = '${tmp.path}/clone'.replaceAll('\\', '/');

    await GitRepository.clone(
      Uri.file(source).toString(),
      tmp.path,
      'clone',
      sparseFolders: [r'docs', r'src\app'],
    );

    expect(await File('$clone/README.md').exists(), isTrue);
    expect(await File('$clone/docs/guide.md').exists(), isTrue);
    expect(await File('$clone/src/app/main.dart').exists(), isTrue);
    expect(await File('$clone/src/other/omitted.txt').exists(), isFalse);
    expect(await _git(clone, ['config', '--get', 'remote.origin.promisor']),
        'true');
    expect(
      await _git(
          clone, ['config', '--get', 'remote.origin.partialclonefilter']),
      'blob:none',
    );
    expect(await _git(clone, ['sparse-checkout', 'list']), 'docs\nsrc/app');
  });

  test('partial clone without sparse folders checks out the current tree',
      () async {
    final tmp = await Directory.systemTemp.createTemp('easygit_partial_clone');
    addTearDown(() => tmp.delete(recursive: true).catchError((_) => tmp));
    final source = await _sourceRepository(tmp);
    final clone = '${tmp.path}/clone'.replaceAll('\\', '/');

    await GitRepository.clone(
      Uri.file(source).toString(),
      tmp.path,
      'clone',
      partialClone: true,
    );

    expect(await File('$clone/README.md').exists(), isTrue);
    expect(await File('$clone/docs/guide.md').exists(), isTrue);
    expect(await File('$clone/src/app/main.dart').exists(), isTrue);
    expect(await File('$clone/src/other/omitted.txt').exists(), isTrue);
    expect(await _git(clone, ['config', '--get', 'remote.origin.promisor']),
        'true');
    expect(
      await _git(
          clone, ['config', '--get', 'remote.origin.partialclonefilter']),
      'blob:none',
    );
  });
}
