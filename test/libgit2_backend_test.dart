import 'dart:io';

import 'package:easygit/git/git_repository.dart';
import 'package:easygit/git/libgit2_backend.dart';
import 'package:easygit/git/models.dart';
import 'package:easygit/state/accounts_store.dart';
import 'package:easygit/state/repo_controller.dart';
import 'package:easygit/ui/lfs/lfs_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> git(String dir, List<String> args) async {
  final r = await Process.run('git', args, workingDirectory: dir);
  if (r.exitCode != 0) fail('git ${args.join(' ')}: ${r.stderr}');
}

const _lfsOid =
    '1ae911889e9b8cb5de05085100dfb8e51ac41089d6e1c2460b37fc0f214502cd';
const _lfsPointer = 'version https://git-lfs.github.com/spec/v1\n'
    'oid sha256:$_lfsOid\n'
    'size 3000000\n';

Future<(Directory, Libgit2Backend)> _pointerRepository() async {
  final tmp = await Directory.systemTemp.createTemp('easygit_libgit2_lfs');
  final dir = tmp.path.replaceAll('\\', '/');
  await git(dir, ['init', '-b', 'main']);
  await git(dir, ['config', 'user.email', 'test@example.com']);
  await git(dir, ['config', 'user.name', 'Test']);
  await Directory('$dir/models').create();
  await File('$dir/models/.gitattributes')
      .writeAsString('*.pt filter=lfs diff=lfs merge=lfs -text\n');
  await File('$dir/models/model.pt').writeAsString(_lfsPointer);
  await git(dir, ['-c', 'filter.lfs.clean=cat', 'add', '.']);
  await git(dir, ['commit', '-m', 'add pointer']);
  return (tmp, await Libgit2Backend.open(dir));
}

void main() {
  test('libgit2 backend matches the CLI backend for status, refs and log',
      () async {
    final tmp = await Directory.systemTemp.createTemp('easygit_backend');
    addTearDown(() => tmp.delete(recursive: true));
    await git(tmp.path, ['init', '-b', 'master']);
    await git(tmp.path, ['config', 'user.email', 'test@example.com']);
    await git(tmp.path, ['config', 'user.name', 'Test']);
    await File('${tmp.path}/a.txt').writeAsString('one\n');
    await git(tmp.path, ['add', '.']);
    await git(tmp.path, ['commit', '-m', 'first']);
    await File('${tmp.path}/a.txt').writeAsString('one\ntwo\n');
    await git(tmp.path, ['commit', '-am', 'second']);
    await File('${tmp.path}/a.txt').writeAsString('one\ntwo\nthree\n');
    await File('${tmp.path}/new.txt').writeAsString('new\n');

    final cli = await GitRepository.open(tmp.path);
    final native = await Libgit2Backend.open(tmp.path);

    final cliStatus = await cli.status();
    final nativeStatus = await native.status();
    expect(nativeStatus.branch, cliStatus.branch);
    expect(nativeStatus.headHash, cliStatus.headHash);
    expect(nativeStatus.changes.map((c) => c.path).toList(),
        cliStatus.changes.map((c) => c.path).toList());
    expect(nativeStatus.changes.map((c) => c.kind).toList(),
        cliStatus.changes.map((c) => c.kind).toList());

    final cliLog = await cli.log();
    final nativeLog = await native.log();
    expect(nativeLog.map((c) => c.hash).toList(),
        cliLog.map((c) => c.hash).toList());
    expect(nativeLog.map((c) => c.subject).toList(),
        cliLog.map((c) => c.subject).toList());
    expect(nativeLog.first.refs.any((r) => r.name == 'master'), isTrue);

    final cliRefs = await cli.refs();
    final nativeRefs = await native.refs();
    expect(nativeRefs.map((r) => r.fullName).toSet(),
        cliRefs.map((r) => r.fullName).toSet());

    expect(await native.fileAt('HEAD', 'a.txt'), 'one\ntwo\n');
    expect(await native.readWorkingFile('new.txt'), 'new\n');
    expect(native.name, cli.name);
  });

  test('libgit2 backend fetches and pushes against a local remote', () async {
    final tmp = await Directory.systemTemp.createTemp('easygit_remote');
    addTearDown(() => tmp.delete(recursive: true));
    final bare = '${tmp.path}/bare.git';
    await git(tmp.path, ['init', '--bare', bare]);

    final seed = '${tmp.path}/seed';
    await git(tmp.path, ['clone', bare, seed]);
    await git(seed, ['config', 'user.email', 'test@example.com']);
    await git(seed, ['config', 'user.name', 'Test']);
    await File('$seed/a.txt').writeAsString('one\n');
    await git(seed, ['add', '.']);
    await git(seed, ['commit', '-m', 'first']);
    await git(seed, ['push', '-u', 'origin', 'HEAD:master']);

    final other = '${tmp.path}/other';
    await git(tmp.path, ['clone', bare, other]);
    final backend = await Libgit2Backend.open(other);
    await backend.fetch();
    expect((await backend.log(branch: 'origin/master')).map((c) => c.subject),
        contains('first'));

    await File('$seed/a.txt').writeAsString('one\ntwo\n');
    await git(seed, ['commit', '-am', 'second']);
    await git(seed, ['push', '-u', 'origin', 'HEAD:master']);
    await backend.fetch();
    expect(
        (await backend.log(branch: 'origin/master')).first.subject, 'second');

    await git(other, ['config', 'user.email', 'test@example.com']);
    await git(other, ['config', 'user.name', 'Test']);
    await File('$other/b.txt').writeAsString('b\n');
    await git(other, ['add', '.']);
    await git(other, ['commit', '-m', 'from libgit2']);
    await backend.push();
    final bareLog = await Process.run('git', ['log', '--format=%s', '-1'],
        workingDirectory: bare);
    expect(bareLog.stdout.toString().trim(), 'from libgit2');
  });

  test('libgit2 backend commits only the selected files', () async {
    final tmp = await Directory.systemTemp.createTemp('easygit_commit');
    addTearDown(() => tmp.delete(recursive: true));
    await git(tmp.path, ['init', '-b', 'master']);
    await git(tmp.path, ['config', 'user.email', 'test@example.com']);
    await git(tmp.path, ['config', 'user.name', 'Test']);
    await File('${tmp.path}/a.txt').writeAsString('one\n');
    await git(tmp.path, ['add', '.']);
    await git(tmp.path, ['commit', '-m', 'first']);
    await File('${tmp.path}/a.txt').writeAsString('one\ntwo\n');
    await File('${tmp.path}/b.txt').writeAsString('b\n');

    final backend = await Libgit2Backend.open(tmp.path);
    final status = await backend.status();
    final a = status.changes.firstWhere((c) => c.path == 'a.txt');
    await backend.commit('change a', [a]);

    final log = await backend.log();
    expect(log.first.subject, 'change a');
    expect(log.first.author, 'Test');

    final after = await backend.status();
    expect(after.changes.map((c) => c.path), ['b.txt']);
    final head = await Process.run(
        'git', ['show', '--stat', '--format=', 'HEAD'],
        workingDirectory: tmp.path);
    expect(head.stdout.toString(), contains('a.txt'));
    expect(head.stdout.toString(), isNot(contains('b.txt')));
  });

  test('libgit2 backend inspects LFS pointers, attributes and local objects',
      () async {
    final (tmp, backend) = await _pointerRepository();
    addTearDown(() => tmp.delete(recursive: true).catchError((_) => tmp));

    expect(await backend.fileAt('HEAD', 'models/model.pt'), _lfsPointer);
    expect(await backend.lfsImplementation(), contains('libgit2'));
    expect(backend.supportsLfsTransfers, isFalse);
    expect(await backend.lfsHooksInstalled(), isTrue);
    expect(
      await backend.lfsTrackedPaths(['models/model.pt', 'models/other.bin']),
      {'models/model.pt'},
    );

    var file = (await backend.lfsFiles()).single;
    expect(file.path, 'models/model.pt');
    expect(file.size, 3000000);
    expect(file.oid, _lfsOid);
    expect(file.checkedOut, isFalse);
    expect(file.downloaded, isFalse);

    final env = await backend.lfsEnv();
    final object = File(env.objectPath(_lfsOid)!);
    await object.create(recursive: true);
    await object.writeAsString('cached object');
    file = (await backend.lfsFiles()).single;
    expect(file.downloaded, isTrue);
    expect(file.checkedOut, isFalse);

    await File('${backend.root}/models/model.pt')
        .writeAsString('real model content');
    file = (await backend.lfsFiles()).single;
    expect(file.checkedOut, isTrue);
  });

  testWidgets('libgit2 LFS view shows pointers without transfer actions',
      (tester) async {
    late Directory tmp;
    late RepoController ctrl;
    await tester.runAsync(() async {
      final repository = await _pointerRepository();
      tmp = repository.$1;
      ctrl = RepoController(repository.$2, AccountsStore());
      await ctrl.refreshSummary();
    });
    addTearDown(() async {
      ctrl.dispose();
      await tmp.delete(recursive: true).catchError((_) => tmp);
    });

    expect(ctrl.lfs.installed, isTrue);
    expect(ctrl.lfs.usesLfs, isTrue);
    expect(ctrl.lfs.canTransfer, isFalse);
    expect(ctrl.lfs.files['models/model.pt']!.checkedOut, isFalse);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: LfsView(ctrl: ctrl)),
    ));
    await tester.pump();
    expect(find.text('Download All'), findsNothing);
    await tester.tap(find.text('models'));
    await tester.pump();
    expect(find.text('model.pt'), findsOneWidget);
    expect(find.text('Not downloaded'), findsOneWidget);
    expect(find.byTooltip('Download model.pt'), findsNothing);
    expect(find.byTooltip('Upload model.pt'), findsNothing);
    expect(find.byTooltip('Clear local data: model.pt'), findsNothing);

    await tester.runAsync(() async {
      ctrl.openWorkingDiff(const FileChange(
        path: 'models/model.pt',
        kind: ChangeKind.modified,
      ));
      final diff = await ctrl.changesDiff!.content;
      expect(diff.lfs!.right!.pointer!.oid, _lfsOid);
      expect(diff.lfs!.right!.download, isNull);
    });
  });
}
