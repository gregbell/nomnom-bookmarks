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
          await _show(await folder.load());
        });
      });
    }
    if (syncAtStart) unawaited(syncNow());
  }

  /// Back in front. A link may have been saved from another app meanwhile.
  Future<void> resume() async {
    await _emptyInbox();
    await _show(await folder.load());
    await syncNow();
  }

  Future<void> _emptyInbox() async {
    try {
      final untitled = await inbox?.collect(folder) ?? const [];
      if (untitled.isEmpty) return;
      await _set('untitled', {..._untitled, ...untitled}.toList());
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

  Future<void> useRepo(RepoInfo info) async {
    _samples = const [];
    await _set('branch', info.branch);
    await _set('repo', info.name);
    await _set('looking_around', null);
    _recount();
    await syncNow();
  }

  /// Forgets the sign-in and the repo. The links stay on this device, and join
  /// whatever is in the next repo.
  Future<void> signOut() async {
    _syncTimer?.cancel();
    await account.signOut();
    await _set('repo', null);
    await _set('branch', null);
    sync = SyncState.off;
    lastSync = null;
    notifyListeners();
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
      (sync == SyncState.off || sync == SyncState.syncing);

  int get damagedCount => _saved.damagedCount;

  Link? byId(String id) =>
      _saved.links[id] ?? _samples.where((l) => l.id == id).firstOrNull;
  Link? byAddress(String url) => _saved.find(url);

  Future<void> _show(Library library) async {
    _saved = library;
    _recount();
    _offerTags();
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

  /// Saves a link from the sheet. When the page has not been read, its title is
  /// looked up later.
  Future<void> save({
    String? id,
    required String url,
    required String title,
    required String description,
    required DescriptionFrom from,
    required List<String> tags,
    bool pageRead = true,
  }) async {
    if (id != null && id.startsWith('sample-')) {
      _samples = [
        for (final link in _samples)
          link.id == id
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
    final before = _saved.links[id] ?? _saved.find(url);
    final link = await folder.save(
      id: id,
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
    await _show(await folder.load());
    _toast(
      before == null ? 'Nom nom. Link saved' : 'Changes saved',
      undo: () => _putBack(link.id, before),
    );
    if (!pageRead && link.title == link.host) {
      final waiting = [..._untitled, link.id];
      await _set('untitled', waiting);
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
    await _show(await folder.edit((links) => links.remove(link.id)));
    _toast('Link deleted', undo: () => _putBack(link.id, link));
    syncSoon();
  }

  Future<void> _putBack(String id, Link? before) async {
    await _show(
      await folder.edit((links) {
        if (before == null) return links.remove(id);
        final now = links.links[id];
        // Newer than the change it takes back, so it also wins elsewhere.
        return links.put([
          now == null
              ? before
              : before.copyWith(
                  updated: now.updated.add(const Duration(seconds: 1)),
                ),
        ]);
      }),
    );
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

  List<String> get _untitled =>
      (_settings['untitled'] as List? ?? const []).cast<String>();
  bool _finding = false;

  Future<void> _findTitles() async {
    if (_finding) return;
    _finding = true;
    var found = false;
    try {
      for (final id in _untitled) {
        final link = _saved.links[id];
        if (link != null && link.title == link.host) {
          try {
            await _show(await folder.fillIn(id, await fetcher.fetch(link.url)));
            found = true;
          } on PageProblem {
            // Try again for a week: the device may have been offline.
            if (now.difference(link.added).inDays < 7) continue;
          }
        }
        await _set('untitled', [..._untitled]..remove(id));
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
    sync = SyncState.syncing;
    problem = null;
    notifyListeners();
    Duration? retry;
    try {
      final target = (await chosenRepo(folder, account.github))!;
      final links = await Syncer(folder, target).sync();
      // Null means the nomnom command is syncing at this moment.
      if (links == null) retry = const Duration(seconds: 3);
      _failures = 0;
      await _show(links ?? await folder.load());
      sync = SyncState.idle;
      if (links != null) lastSync = now;
      unawaited(_findTitles());
    } on Exception catch (error) {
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
      await _show(await folder.load());
    }
    if (_again) retry ??= syncDelay;
    _again = false;
    if (retry != null) _syncIn(retry);
    notifyListeners();
  }

  Duration _backOff() => Duration(seconds: 15 << (_failures++).clamp(0, 5));

  // Import

  /// Reads a bookmarks file, on another thread because it can be large.
  Future<Import> readFile(List<int> bytes) {
    final saved = _saved;
    return Isolate.run(() => readExport(bytes, saved));
  }

  Future<void> addAll(List<Link> links) async {
    await _show(
      await folder.edit(
        (now) => now.put(links.where((l) => now.find(l.url) == null)),
      ),
    );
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
