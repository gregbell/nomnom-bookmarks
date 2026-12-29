import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:nomnom_core/core.dart';

import 'samples.dart';

/// How things stand between this device and GitHub.
enum SyncState {
  /// No repo chosen yet.
  off,
  idle,
  syncing,
  offline,
  failed,
  signedOut,
  noAccess,

  /// The repo was written by a newer version of the app.
  newer,

  /// The system keyring is locked.
  locked,
}

/// A short message, with a way back when there is one.
typedef Toast = ({String text, Future<void> Function()? undo});

/// Everything the screens show, and everything they can do.
class Nom extends ChangeNotifier {
  Nom({
    required this.folder,
    required this.account,
    PageFetcher? fetcher,
    this.inbox,
    this.watchFolder = false,
    this.syncAtStart = true,
    this.syncDelay = const Duration(seconds: 3),
    DateTime Function()? clock,
  }) : fetcher = fetcher ?? PageFetcher(),
       _clock = clock ?? DateTime.now;

  final Folder folder;
  final Account account;
  final PageFetcher fetcher;

  /// iPhone: where the share sheet leaves links.
  final Inbox? inbox;
  final Duration syncDelay;
  final DateTime Function() _clock;

  /// Whether another program, the `nomnom` command, can change the links.
  final bool watchFolder;

  final bool syncAtStart;

  bool ready = false;
  Library _saved = Library();
  List<Link> _samples = const [];
  Map<String, dynamic> _settings = {};

  DateTime get now => _clock();

  Future<void> start() async {
    _settings = await folder.settings();
    await _emptyInbox();
    _saved = await folder.load();
    if (lookingAround) _samples = sampleLinks(now);
    ready = true;
    _recount();
    _offerTags();
    if (watchFolder) {
      _watching = folder.changes.listen((_) {
        _reload?.cancel();
        _reload = Timer(const Duration(milliseconds: 200), () async {
          final before = _saved.links;
          await _refresh();
          // The command or a browser saved something, and may not be able to sync.
          if (!mapEquals(before, _saved.links)) syncSoon();
        });
      });
    }
    if (syncAtStart) unawaited(syncNow());
  }

  /// Back in front. A link may have been saved from another app meanwhile.
  Future<void> resume() async {
    await _emptyInbox();
    await _refresh();
    await syncNow();
  }

  Future<void> _emptyInbox() async {
    try {
      final untitled = await inbox?.collect(folder) ?? const [];
      if (untitled.isEmpty) return;
      await _changeUntitled(
        (ids) => ids.addAll({for (final id in untitled) id: 0}),
      );
    } on FileSystemException {
      // They are still in the inbox. Next time, then.
    }
  }

  List<String>? _offered;

  /// The share sheet cannot see the links, so it is told which tags there are.
  void _offerTags() {
    final tags = [
      for (final t in countTags(_saved.links.values).take(100)) t.tag,
    ];
    if (inbox == null || listEquals(tags, _offered)) return;
    try {
      inbox!.offer(_offered = tags);
    } on FileSystemException {
      _offered = null; // only suggestions
    }
  }

  StreamSubscription<void>? _watching;
  Timer? _reload, _syncTimer, _toastTimer;
  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    _watching?.cancel();
    for (final timer in [_reload, _syncTimer, _toastTimer]) {
      timer?.cancel();
    }
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_gone) super.notifyListeners();
  }

  // Settings

  Future<void> _set(String key, Object? value) async {
    _settings[key] = value;
    notifyListeners();
    await folder.changeSettings(
      (s) => value == null ? s.remove(key) : s[key] = value,
    );
  }

  Look get look => Look.values.asNameMap()[_settings['look']] ?? Look.system;
  Future<void> setLook(Look look) => _set('look', look.name);

  String? get repo => _settings['repo'] as String?;
  String? get repoPage => repo == null ? null : 'https://github.com/$repo';
  bool get lookingAround => repo == null && _settings['looking_around'] == true;

  /// Nobody has chosen between signing in and looking around yet.
  bool get welcome => repo == null && !lookingAround;

  /// The id of the summarizer to use, `off`, or null for the first one found.
  String? get summarizer => _settings['summarizer'] as String?;
  Future<void> setSummarizer(String id) => _set('summarizer', id);
  String get ownCommand => _settings['own_command'] as String? ?? '';
  Future<void> setOwnCommand(String line) => _set('own_command', line.trim());

  /// Told once that Claude Code sends the page's text to its maker.
  bool get toldAboutSending => _settings['told_about_sending'] == true;
  Future<void> setToldAboutSending() => _set('told_about_sending', true);

  Future<void> lookAround() async {
    _samples = sampleLinks(now);
    _recount();
    await _set('looking_around', true);
  }

  /// Whose links these are. Null when nobody has signed in.
  String? get login => _settings['login'] as String?;

  /// Shows the links of [who], which are in the repo [info]. Another account has
  /// links of its own: what was on the screen before stays with whoever it was.
  Future<void> useRepo(Person who, RepoInfo info) async {
    final before = login;
    await folder.use(who, repo: info.name, branch: info.branch);
    await folder.changeSettings((s) => s.remove('looking_around'));
    final other = await _reopen();
    // The browser may have been signed in as somebody else.
    if (other &&
        before != null &&
        before.toLowerCase() != who.login.toLowerCase()) {
      _toast('Now showing ${who.login}’s links. $before’s are kept for later');
    }
    await syncNow();
  }

  /// Forgets the sign-in, and puts the links away until that account is back.
  Future<void> signOut() async {
    await account.signOut();
    await folder.leave();
    await _reopen();
  }

  /// Goes up when other links are shown. A sync from before then may still end,
  /// and has nothing to say about these.
  int _turn = 0;

  /// Reads the settings again and starts over. Returns whether the links are
  /// those of another account now.
  Future<bool> _reopen() async {
    final settings = await folder.settings();
    // No pause between here and the refresh, or something older could end up on
    // the screen.
    final other = settings['account'] != _settings['account'];
    _settings = settings;
    _turn++;
    _syncTimer?.cancel();
    _again = false;
    _failures = 0;
    _samples = const [];
    sync = SyncState.off;
    lastSync = null;
    problem = null;
    if (other) {
      _saved = Library();
      picked = {};
      query = '';
      hideToast();
    }
    _recount();
    await _refresh();
    return other;
  }

  // Links

  Set<String> picked = {};
  String query = '';

  /// Every link, newest first.
  List<Link> all = const [];

  /// The ones that fit the chosen tags and the search.
  List<Link> shown = const [];
  List<TagCount> allTags = const [];

  /// How many of the shown links have each tag.
  Map<String, int> shownTags = const {};

  /// A new device, still getting the links from GitHub, or about to.
  bool get fetchingFirst =>
      repo != null &&
      all.isEmpty &&
      lastSync == null &&
      const {SyncState.off, SyncState.syncing, SyncState.idle}.contains(sync);

  int get damagedCount => _saved.damagedCount;

  Link? byId(String id) =>
      _saved.links[id] ?? _samples.where((l) => l.id == id).firstOrNull;
  Link? byAddress(String url) => _saved.find(url);

  /// One of the links for looking around. Not told by its id: a repo could have
  /// a link with the same one, and edits to it must be saved.
  bool isSample(Link link) => _samples.any((l) => l.id == link.id);

  Future<void>? _loading;

  /// Shows what is on disk now. A sync and an edit can end in any order, so what
  /// either of them returns may already be old: a deleted link would come back.
  Future<void> _refresh() {
    late final Future<void> mine;
    Future<void> load() async {
      final links = await folder.load();
      // A newer one is on its way.
      if (!identical(_loading, mine)) return _loading;
      _saved = links;
      _recount();
      _offerTags();
    }

    return _loading = mine = load();
  }

  void _recount() {
    all = _samples.isEmpty
        ? _saved.newestFirst
        : ([..._saved.links.values, ..._samples]
            ..sort((a, b) => b.sortKey.compareTo(a.sortKey)));
    allTags = countTags(all);
    picked = picked.where((tag) => allTags.any((t) => t.tag == tag)).toSet();
    _refilter();
  }

  void _refilter() {
    shown = findLinks(all, tags: picked, query: query);
    shownTags = {for (final t in countTags(shown)) t.tag: t.count};
    notifyListeners();
  }

  void toggleTag(String tag) {
    picked = picked.contains(tag)
        ? ({...picked}..remove(tag))
        : {...picked, tag};
    hideToast();
    _refilter();
  }

  void showOnlyTag(String tag) {
    picked = {tag};
    query = '';
    _refilter();
  }

  void clearFilters() {
    picked = {};
    query = '';
    _refilter();
  }

  void search(String text) {
    query = text;
    _refilter();
  }

  /// Saves a link from the sheet. [seen] is the link as the sheet showed it at
  /// first. When the page has not been read, its title is looked up later.
  Future<void> save({
    Link? seen,
    required String url,
    required String title,
    required String description,
    required DescriptionFrom from,
    required List<String> tags,
    bool pageRead = true,
  }) async {
    if (seen != null && isSample(seen)) {
      _samples = [
        for (final link in _samples)
          link.id == seen.id
              ? link.copyWith(
                  url: url,
                  title: title,
                  description: description,
                  tags: tags,
                )
              : link,
      ];
      _recount();
      _toast('Changes saved');
      return;
    }
    final before = _saved.links[seen?.id] ?? _saved.find(url);
    final link = await folder.save(
      seen: seen,
      url: url,
      title: title,
      description: description,
      from: from,
      tags: tags,
    );
    if (before == null) {
      picked = {};
      query = '';
    }
    await _refresh();
    _toast(
      before == null ? 'Nom nom. Link saved' : 'Changes saved',
      undo: () => _putBack(link.id, before),
    );
    if (!pageRead && link.title == link.host) {
      await _changeUntitled((ids) => ids[link.id] = 0);
      unawaited(_findTitles());
    }
    syncSoon();
  }

  Future<void> delete(Link link) async {
    if (isSample(link)) {
      final before = _samples;
      _samples = [..._samples]..remove(link);
      _recount();
      _toast(
        'Link deleted',
        undo: () async {
          _samples = before;
          _recount();
        },
      );
      return;
    }
    await folder.edit((links) => links.remove(link.id));
    await _refresh();
    _toast('Link deleted', undo: () => _putBack(link.id, link));
    syncSoon();
  }

  Future<void> _putBack(String id, Link? before) async {
    await folder.edit((links) {
      if (before == null) return links.remove(id);
      final now = links.links[id];
      // Newer than the change it takes back, so it also wins elsewhere.
      return links.put([
        now == null
            ? before
            : before.copyWith(updated: laterThan(now.updated, now.updated)),
      ]);
    });
    await _refresh();
    syncSoon();
  }

  // Messages

  Toast? toast;

  void _toast(String text, {Future<void> Function()? undo}) {
    toast = (text: text, undo: undo);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 6), hideToast);
    notifyListeners();
  }

  void say(String text) => _toast(text);

  void hideToast() {
    if (toast == null) return;
    _toastTimer?.cancel();
    toast = null;
    notifyListeners();
  }

  Future<void> undo() async {
    final undo = toast?.undo;
    hideToast();
    await undo?.call();
  }

  // Titles for links saved without a connection

  /// Their ids, and how often reading the page was started and never ended.
  /// The Android share screen adds to the same list from its own process, so
  /// always work with what is on disk.
  static Map<String, int> _untitledIn(Map<String, dynamic> settings) =>
      switch (settings['untitled']) {
        final List<dynamic> ids => {for (final id in ids) '$id': 0},
        final Map<String, dynamic> ids => {
          for (final MapEntry(:key, :value) in ids.entries)
            key: value is int ? value : 0,
        },
        _ => {},
      };

  Future<void> _changeUntitled(void Function(Map<String, int> ids) change) =>
      folder.changeSettings((settings) {
        final ids = _untitledIn(settings);
        change(ids);
        settings['untitled'] = ids;
      });

  bool _finding = false;

  Future<void> _findTitles() async {
    if (_finding) return;
    _finding = true;
    final turn = _turn;
    var found = false;
    try {
      final waiting = _untitledIn(await folder.settings());
      if (waiting.isEmpty) return;
      final links = (await folder.load()).links;
      for (final MapEntry(key: id, value: cutOff) in waiting.entries) {
        if (turn != _turn) return;
        final link = links[id];
        // A page that takes the app down must not do so at every start.
        if (link != null && link.title == link.host && cutOff < 3) {
          await _changeUntitled((ids) => ids[id] = cutOff + 1);
          try {
            await folder.fillIn(id, await fetcher.fetch(link.url));
            await _refresh();
            found = true;
          } on PageProblem {
            // Try again for a week: the device may have been offline.
            if (now.difference(link.added).inDays < 7) {
              await _changeUntitled((ids) => ids[id] = cutOff);
              continue;
            }
          }
        }
        await _changeUntitled((ids) => ids.remove(id));
      }
    } finally {
      _finding = false;
      if (found) syncSoon();
    }
  }

  // Sync

  SyncState sync = SyncState.off;
  DateTime? lastSync;
  String? problem;
  int _failures = 0;
  bool _again = false;

  /// A few seconds from now, so that quick edits travel together.
  void syncSoon() => _syncIn(syncDelay);

  void _syncIn(Duration wait) {
    _syncTimer?.cancel();
    if (!_gone) _syncTimer = Timer(wait, syncNow);
  }

  Future<void> syncNow() async {
    _syncTimer?.cancel();
    if (repo == null) return;
    if (sync == SyncState.syncing) {
      _again = true;
      return;
    }
    final turn = _turn;
    sync = SyncState.syncing;
    problem = null;
    notifyListeners();
    Duration? retry;
    try {
      final links = await _syncRepo();
      await _refresh();
      if (turn != _turn) return;
      // Null means the nomnom command is syncing at this moment.
      if (links == null) retry = const Duration(seconds: 3);
      _failures = 0;
      sync = SyncState.idle;
      if (links != null) lastSync = now;
      unawaited(_findTitles());
    } catch (error) {
      // Everything, also what nobody thought of. Left at "syncing", it would never
      // sync again.
      try {
        await _refresh();
      } on Exception {
        // Keep showing what was there.
      }
      if (turn != _turn) return;
      problem = '$error';
      final (state, wait) = switch (error) {
        Offline() => (SyncState.offline, _backOff()),
        SignedOut() => (SyncState.signedOut, null),
        NoAccess() => (SyncState.noAccess, null),
        NewerFormat() => (SyncState.newer, null),
        KeyringProblem() => (SyncState.locked, null),
        TooManyRequests(:final until) => (
          SyncState.failed,
          until.difference(now) + const Duration(seconds: 1),
        ),
        _ => (SyncState.failed, _backOff()),
      };
      sync = state;
      retry = wait;
    }
    if (_again) retry ??= syncDelay;
    _again = false;
    if (retry != null) _syncIn(retry);
    notifyListeners();
  }

  Future<Library?> _syncRepo() async {
    for (var moved = false; ; moved = true) {
      try {
        return await syncChosen(account);
      } on GitHubProblem catch (problem) {
        final gone =
            problem is NoAccess ||
            problem is GitHubTrouble && problem.status ~/ 100 == 3;
        if (moved || !gone || !await _follow()) rethrow;
      }
    }
  }

  /// Goes along when the repo or its branch got another name on GitHub. Not when
  /// it went to another owner: whose repo it is has to be the person's choice.
  Future<bool> _follow() async {
    final before = repo;
    if (before == null) return false;
    final now = await account.find(before);
    if (repo != before) return false; // signed out in the meantime
    if (now.name == before && now.branch == (_settings['branch'] ?? 'main')) {
      return false;
    }
    if (now.name.split('/').first != before.split('/').first) {
      throw NoAccess(before);
    }
    final names = {'repo': now.name, 'branch': now.branch};
    var followed = false;
    await folder.changeSettings((s) {
      // Another account may be in use by now.
      if (followed = s['repo'] == before) s.addAll(names);
    });
    if (followed && repo == before) _settings.addAll(names);
    return followed;
  }

  Duration _backOff() => Duration(seconds: 15 << (_failures++).clamp(0, 5));

  // Import

  /// Reads a bookmarks file, on another thread because it can be large.
  Future<Import> readFile(List<int> bytes) {
    final saved = _saved;
    return Isolate.run(() => readExport(bytes, saved));
  }

  Future<void> addAll(List<Link> links) async {
    await folder.edit(
      (now) => now.put(links.where((l) => now.find(l.url) == null)),
    );
    await _refresh();
    syncSoon();
  }

  /// Whether strangers can read the repo. Null when nobody can say.
  Future<bool?> repoIsPublic() async {
    final name = repo;
    return name == null ? null : account.isPublic(name);
  }
}

/// System, light or dark. Its own type so that this file needs no Material.
enum Look { system, light, dark }

/// Hands [Nom] to the screens below.
class NomScope extends InheritedNotifier<Nom> {
  const NomScope({
    super.key,
    required Nom super.notifier,
    required super.child,
  });

  static Nom of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NomScope>()!.notifier!;

  /// For taps: reads without rebuilding later.
  static Nom read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<NomScope>()!.notifier!;
}
