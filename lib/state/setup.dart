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

  /// Asking GitHub what is there. With a [Setup.problem], that did not work.
  looking,

  /// NomNom has to be installed on the account.
  install,

  /// Installed, but there is no bookmarks repo.
  create,

  /// There are bookmarks repos, and NomNom may not pick one by itself.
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

  /// Whether links on this device will be added to the repo that gets picked.
  bool adds = false;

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

  /// Takes a `nomnom://auth` link. Any web page can open one, so only the answer
  /// to this sign-in counts.
  void takeLink(Uri link) {
    final attempt = _attempt, waiting = _link;
    if (attempt != null && waiting != null) {
      if (attempt.isAnswer(link) && !waiting.isCompleted) {
        waiting.complete(link);
      }
    } else if (step == SetupStep.start) {
      // Phones close apps in the back, and the sign-in was only in memory.
      _go(step, problem: 'That sign-in was interrupted. Please start again.');
    }
  }

  /// Stops what is going on, and forgets who was signed in: the next person can
  /// be somebody else. Returns the number of the new round.
  int _startOver() {
    _stop?.call();
    _stop = _attempt = _link = device = null;
    login = '';
    _id = 0;
    found = others = const [];
    adds = false;
    return ++_round;
  }

  /// Forgets the sign-in, and puts the links away until that account is back.
  Future<void> signOut() async {
    try {
      await nom.signOut();
    } on KeyringProblem catch (error) {
      return nom.say(_words(error));
    }
    cancel();
  }

  Future<void> signIn() async {
    if (_account.signIn.needsCode) return signInWithCode();
    final round = _startOver();
    final attempt = _attempt = _account.signIn.start(
      useAppLink ? SignIn.appLink : SignIn.loopback,
    );
    final Future<Uri> answer;
    if (useAppLink) {
      final link = _link = Completer<Uri>();
      answer = link.future;
    } else {
      try {
        final listening = await SignIn.listen(attempt);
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
      final tokens = await _account.signIn.finish(attempt, link);
      if (round != _round) return;
      await _account.keep(tokens);
      await look();
    } catch (error) {
      if (round == _round) _go(SetupStep.start, problem: _words(error));
    }
  }

  void openAgain() {
    if (_attempt case final attempt?) open(attempt.page);
  }

  /// For a computer with no browser. Not offered first: GitHub warns that codes
  /// can be used to trick people.
  Future<void> signInWithCode() async {
    final round = _startOver();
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
    } catch (error) {
      if (round == _round) _go(SetupStep.start, problem: _words(error));
    }
  }

  void cancel() {
    _startOver();
    _go(SetupStep.start);
  }

  /// Looks for the bookmarks repo. This makes a second device quick.
  Future<void> look() async {
    final round = _round;
    final asked = const {
      SetupStep.install,
      SetupStep.create,
      SetupStep.choose,
    }.contains(step);
    if (!asked) step = SetupStep.looking;
    busy = true;
    problem = null;
    notifyListeners();
    try {
      if (login.isEmpty) {
        final person = await _account.person();
        if (round != _round) return;
        login = person.login;
        _id = person.id;
      }
      final repos = await _account.repos();
      final here = await nom.folder.known(_who);
      if (round != _round) return;
      found = repos.bookmarks;
      others = repos.others;
      adds = here.adds;
      final repo = _sure(here.repo, addsLoose: here.loose);
      if (repo != null) return await use(repo);
      _go(
        found.isNotEmpty
            ? SetupStep.choose
            : repos.installed
            ? SetupStep.create
            : SetupStep.install,
      );
    } on SignedOut {
      if (round == _round) {
        _go(SetupStep.start, problem: 'Please sign in again.');
      }
    } catch (error) {
      if (round == _round) {
        _go(asked ? step : SetupStep.looking, problem: _words(error));
      }
    }
  }

  Person get _who => (login: login, id: _id);

  /// The repo to use without asking: the one this account used [before] on this
  /// device, or else the only one. Links that were saved with nobody signed in go
  /// there too, so for those it has to be this person's own and private. Somebody
  /// else can give this person access to a repo of theirs.
  RepoInfo? _sure(String? before, {required bool addsLoose}) {
    final repo = before != null
        ? found.where((repo) => repo.name == before).firstOrNull
        : found.length == 1
        ? found.single
        : null;
    if (repo == null || before != null && !addsLoose) return repo;
    final own = repo.name.toLowerCase().startsWith('${login.toLowerCase()}/');
    return repo.private && own ? repo : null;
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

  /// None of the [found] repos will do.
  void makeNew() => _go(SetupStep.create);

  /// Uses one of the [found] repos. Only ever after a tap.
  Future<void> choose(RepoInfo repo) => _work(() => use(repo));

  Future<void> use(RepoInfo repo) async {
    _go(SetupStep.done);
    await nom.useRepo(_who, repo);
  }

  Future<void> _work(Future<void> Function() body) async {
    final round = _round, from = step;
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await body();
    } catch (error) {
      if (round == _round) _go(from, problem: _words(error));
    }
  }

  static String _words(Object error) => switch (error) {
    Offline() => 'GitHub could not be reached. Check your connection.',
    GitHubTrouble(status: 422) => 'You already have a repo with that name.',
    NoAccess() => 'GitHub did not allow that.',
    TooManyRequests() =>
      'GitHub asked NomNom to wait. Try again in a few minutes.',
    SignInProblem(:final reason) => '$reason.',
    KeyringProblem(:final reason) => '$reason. Unlock it and try again.',
    FileSystemException() =>
      'NomNom could not write to this device. Is it full?',
    _ => 'Something went wrong at GitHub. Try again.',
  };

  @override
  void dispose() {
    _startOver();
    super.dispose();
  }
}
