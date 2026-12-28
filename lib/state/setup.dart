import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:nomnom_core/core.dart';

import 'nom.dart';

enum SetupStep {
  /// Before anything has happened.
  start,

  /// The browser is open on GitHub's sign-in page.
  browser,

  /// A code has to be typed on GitHub.
  code,

  /// Asking GitHub what is there.
  looking,

  /// NomNom has to be installed on the account.
  install,

  /// Installed, but there is no bookmarks repo.
  create,

  /// More than one bookmarks repo.
  choose,
  done,
}

/// Signing in, and finding or making the bookmarks repo.
class Setup extends ChangeNotifier {
  Setup(this.nom, {required this.open, this.useAppLink = false});

  final Nom nom;

  /// Opens a page in the system browser. False when there is none.
  final Future<bool> Function(Uri page) open;

  /// Phones and Mac get GitHub's answer as a `nomnom://auth` link. Linux and
  /// Windows listen on a port, only while signing in.
  final bool useAppLink;

  SetupStep step = SetupStep.start;
  String? problem;
  bool busy = false;
  DeviceCode? device;
  String login = '';
  int _id = 0;
  List<RepoInfo> found = const [], others = const [];

  Attempt? _attempt;
  Completer<Uri>? _link;
  void Function()? _stop;
  int _round = 0;

  Account get _account => nom.account;

  void _go(SetupStep next, {String? problem}) {
    step = next;
    this.problem = problem;
    busy = false;
    notifyListeners();
  }

  /// Gives this sign-in a link that arrived. True when it was meant for it.
  bool takeLink(Uri link) {
    final attempt = _attempt, waiting = _link;
    if (attempt == null || waiting == null || !attempt.isAnswer(link)) {
      return false;
    }
    if (!waiting.isCompleted) waiting.complete(link);
    return true;
  }

  Future<void> signIn() async {
    if (_account.signIn.needsCode) return signInWithCode();
    final round = ++_round;
    _stop?.call();
    final attempt = _attempt = _account.signIn.start(
      useAppLink ? SignIn.appLink : SignIn.loopback,
    );
    final Future<Uri> answer;
    if (useAppLink) {
      final link = _link = Completer<Uri>();
      answer = link.future;
      _stop = null;
    } else {
      try {
        final listening = await SignIn.listen();
        answer = listening.answer;
        _stop = listening.stop;
      } on SocketException {
        return signInWithCode(); // something else uses the port
      }
    }
    _go(SetupStep.browser);
    if (!await open(attempt.page)) return signInWithCode();
    try {
      final link = await answer;
      if (round != _round) return;
      _go(SetupStep.looking);
      await _account.keep(await _account.signIn.finish(attempt, link));
      await look();
    } on Exception catch (error) {
      if (round == _round) _go(SetupStep.start, problem: _words(error));
    }
  }

  void openAgain() {
    if (_attempt case final attempt?) open(attempt.page);
  }

  /// For a computer with no browser. Not offered first: GitHub warns that codes
  /// can be used to trick people.
  Future<void> signInWithCode() async {
    final round = ++_round;
    _stop?.call();
    _stop = null;
    try {
      final code = device = await _account.signIn.startDevice();
      if (round != _round) return;
      _go(SetupStep.code);
      final tokens = await _account.signIn.finishDevice(
        code,
        stopped: () => round != _round,
      );
      if (round != _round) return;
      _go(SetupStep.looking);
      await _account.keep(tokens);
      await look();
    } on Exception catch (error) {
      if (round == _round) _go(SetupStep.start, problem: _words(error));
    }
  }

  void cancel() {
    _round++;
    _stop?.call();
    _stop = null;
    _attempt = null;
    _go(SetupStep.start);
  }

  /// Looks for the bookmarks repo. This makes a second device quick.
  Future<void> look() async {
    final back = step == SetupStep.start ? SetupStep.install : step;
    busy = true;
    problem = null;
    notifyListeners();
    try {
      if (login.isEmpty) {
        final person = await _account.person();
        login = person.login;
        _id = person.id;
      }
      final repos = await _account.repos();
      found = repos.bookmarks;
      others = repos.others;
      if (found.length == 1) return await use(found.single);
      _go(
        found.length > 1
            ? SetupStep.choose
            : repos.installed
            ? SetupStep.create
            : SetupStep.install,
      );
    } on SignedOut {
      _go(SetupStep.start, problem: 'Please sign in again.');
    } on Exception catch (error) {
      _go(
        back == SetupStep.looking ? SetupStep.install : back,
        problem: _words(error),
      );
    }
  }

  /// GitHub's page for giving NomNom access.
  Uri get installPage => Uri.parse(
    'https://github.com/apps/nomnom-bookmarks/installations/new/permissions'
    '?suggested_target_id=$_id',
  );

  /// GitHub's own form, for when making the repo from here does not work.
  Uri get newRepoPage => Uri.https('github.com', '/new', {
    'owner': '@me',
    'name': 'bookmarks',
    'visibility': 'private',
    'template_owner': 'gregbell',
    'template_name': 'nomnom-template',
  });

  Future<void> create(String name) => _work(() async {
    await use(await _account.create(login, name: name));
  });

  /// Adds `nomnom.json` to a repo that has none. Its other files stay as they are.
  Future<void> adopt(RepoInfo repo) => _work(() async {
    await _account.addMarker(repo);
    await use(repo);
  });

  Future<void> use(RepoInfo repo) async {
    _go(SetupStep.done);
    await nom.useRepo(repo);
  }

  Future<void> _work(Future<void> Function() body) async {
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await body();
    } on Exception catch (error) {
      _go(step, problem: _words(error));
    }
  }

  static String _words(Exception error) => switch (error) {
    Offline() => 'GitHub could not be reached. Check your connection.',
    GitHubTrouble(status: 422) => 'You already have a repo with that name.',
    NoAccess() => 'GitHub did not allow that.',
    TooManyRequests() =>
      'GitHub asked NomNom to wait. Try again in a few minutes.',
    SignInProblem(:final reason) => '$reason.',
    KeyringProblem(:final reason) => '$reason. Unlock it and try again.',
    _ => 'Something went wrong at GitHub. Try again.',
  };

  @override
  void dispose() {
    _round++;
    _stop?.call();
    super.dispose();
  }
}
