// Renders the real app, one picture for every frame, for the launch video.
//   flutter test design/launch/capture_test.dart
// Pictures go to build/launch/clips/<clip>, with a list of which one to show
// when. Every link in here is made up.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nomnom/app.dart';
import 'package:nomnom/platform/summaries.dart';
import 'package:nomnom/share.dart';
import 'package:nomnom/state/nom.dart';
import 'package:nomnom_core/core.dart';

import '../../test/harness.dart';

const phone = Size(390, 844), computer = Size(1280, 800);

const _links = [
  (
    0,
    'A Field Guide to Night Trains',
    'nighttrains.example',
    'Where to sleep, what to pack and which window to pick.',
    ['trains', 'travel'],
  ),
  (
    0,
    'The Shape of Letters',
    'letterworks.example',
    'Why an o is never quite round.',
    ['design', 'type'],
  ),
  (
    0,
    'Birdsong for Beginners',
    'dawnchorus.example',
    'Ten songs to learn first, with recordings.',
    ['birds', 'howto', 'music'],
  ),
  (
    1,
    'One Pot, Five Dinners',
    'smallstove.example',
    'Cook once on Sunday and eat well until Friday.',
    ['recipes'],
  ),
  (
    1,
    'A Map of Every Lighthouse',
    'lamplight.example',
    'Each one drawn with its own pattern of flashes.',
    ['maps', 'sea'],
  ),
  (
    1,
    'Bike Repairs You Can Do in the Kitchen',
    'spokes.example',
    'No stand and no special tools.',
    ['bikes', 'howto'],
  ),
  (
    9,
    'The Quiet Web',
    'plainpages.example',
    'In praise of small sites that do one thing well.',
    ['essay', 'web'],
  ),
  (
    10,
    'Colors That Get Along',
    'pigment.example',
    'Pairs, trios, and why they work.',
    ['color', 'design'],
  ),
  (
    10,
    'How to Sharpen a Kitchen Knife',
    'smallstove.example/knife',
    'A wet stone, a steady angle and ten minutes.',
    ['howto', 'recipes'],
  ),
  (
    12,
    'Twelve Soups for Cold Weeks',
    'smallstove.example/soups',
    'One for every week until spring.',
    ['recipes'],
  ),
  (
    13,
    'Walking the Coast in Nine Days',
    'longpath.example',
    'With tide tables and places to sleep.',
    ['sea', 'travel', 'walking'],
  ),
  (
    40,
    'Letters from a Lighthouse Keeper',
    'lamplight.example/letters',
    'Forty years of weather, in short notes.',
    ['essay', 'history', 'sea'],
  ),
  (
    41,
    'Coffee Without a Machine',
    'firstcup.example',
    'A jar, a cloth and some patience.',
    ['coffee', 'howto', 'recipes'],
  ),
  (
    42,
    'A Short History of the Paperclip',
    'smallthings.example',
    'One piece of wire, bent three times.',
    ['design', 'history'],
  ),
  (
    43,
    'Drums on a Desk',
    'tapalong.example',
    'Four beats to learn with two hands.',
    ['howto', 'music'],
  ),
  (
    45,
    'Small Houses, Big Windows',
    'lightroom.example',
    'Twelve homes that borrow their space from outside.',
    ['design', 'houses'],
  ),
  (
    50,
    'Why We Keep Lists',
    'plainpages.example/lists',
    'On collecting things that we may never need.',
    ['essay'],
  ),
  (
    52,
    'Bread by Hand',
    'slowkitchen.example/bread',
    'No mixer. Four ingredients.',
    ['bread', 'recipes'],
  ),
  (
    60,
    'The Slowest Trains in the World',
    'nighttrains.example/slow',
    'Nine lines worth being late for.',
    ['trains', 'travel'],
  ),
  (
    61,
    'Posters from the Night Market',
    'letterworks.example/posters',
    'Hand-painted, and gone by morning.',
    ['design', 'type'],
  ),
  (
    62,
    'Maps Before Satellites',
    'oldatlas.example',
    'How to draw a coast from a boat.',
    ['history', 'maps'],
  ),
  (
    70,
    'A Pickle for Every Vegetable',
    'slowkitchen.example/pickles',
    'One brine and thirty jars.',
    ['howto', 'recipes'],
  ),
  (
    72,
    'Reading a River',
    'longpath.example/river',
    'What the surface says about the bottom.',
    ['essay', 'travel'],
  ),
  (
    75,
    'The Last Typewriter Shop',
    'letterworks.example/shop',
    'An afternoon among the ribbons.',
    ['essay', 'type'],
  ),
  (
    80,
    'Songs for Long Drives',
    'tapalong.example/drives',
    'Six hours, no repeats.',
    ['music', 'travel'],
  ),
  (
    82,
    'Ten Breads, One Dough',
    'slowkitchen.example/ten',
    'Change the shape and the oven, not the dough.',
    ['bread', 'recipes'],
  ),
];

final _library = [
  for (final (days, title, address, description, tags) in _links)
    link(
      title,
      url: 'https://$address',
      description: description,
      tags: tags,
      daysAgo: days,
    ),
];

const _starter = 'https://slowkitchen.example/starter';
const _page = Page(
  title: 'A Sourdough Starter in Seven Days',
  description: 'Flour, water and a little patience. What to look for each day.',
  text: 'Mix flour and water in a jar. Leave it on the counter. Tomorrow, throw half away and feed the rest. After a week it smells like yogurt and doubles in a few hours. That is all there is to it.',
);
const _summary =
    'Feed equal parts flour and water once a day and throw half away. By day seven it smells like yogurt, doubles in a few hours and is ready to bake with.';

final _saved = link(
  _page.title!,
  url: _starter,
  description: _page.description!,
  tags: ['howto', 'recipes'],
);

/// Turns the app into numbered pictures at 60 a second.
class Recorder {
  Recorder(this.app, this.name, {this.ratio = 2}) {
    if (_folder.existsSync()) _folder.deleteSync(recursive: true);
    _folder.createSync(recursive: true);
  }

  final TestApp app;
  final String name;
  final double ratio;
  final _frames = <int>[];
  final _marks = <String, int>{};
  final _spots = <String, Object>{};
  Uint8List? _last;
  int _pictures = 0;

  Directory get _folder => Directory('build/launch/clips/$name');

  Future<void> frame() async {
    final tester = app.tester;
    // Files and HTTP run on the real clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(microseconds: 16667));
    await tester.runAsync(() async {
      final view = tester.binding.renderViews.first;
      final image = await (view.debugLayer! as OffsetLayer).toImage(
        Offset.zero & view.size,
        pixelRatio: ratio,
      );
      final raw = (await image.toByteData())!.buffer.asUint8List();
      if (!_same(raw, _last)) {
        _last = raw;
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('${_folder.path}/${_pictures++}.png')
            .writeAsBytesSync(png.buffer.asUint8List());
      }
      image.dispose();
    });
    _frames.add(_pictures - 1);
  }

  static bool _same(Uint8List a, Uint8List? b) {
    if (b == null || a.length != b.length) return false;
    final x = a.buffer.asUint64List(0, a.length ~/ 8),
        y = b.buffer.asUint64List(0, b.length ~/ 8);
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }

  Future<void> hold(double seconds) async {
    for (var i = 0; i < (seconds * 60).round(); i++) {
      await frame();
    }
  }

  void mark(String name) => _marks[name] = _frames.length;

  void spot(String name, Finder what) {
    final box = app.tester.getRect(what.first);
    _spots[name] = [box.left, box.top, box.width, box.height];
  }

  /// Notes when and where, so the video can show the finger or the pointer.
  Future<void> tap(String name, Finder what) async {
    mark(name);
    spot(name, what);
    await app.tester.runAsync(() => app.tester.tap(what.first));
  }

  void done([Map<String, Object> more = const {}]) {
    final size = app.tester.view.physicalSize;
    File('${_folder.path}/clip.json').writeAsStringSync(
      jsonEncode({
        'width': size.width,
        'height': size.height,
        'frames': _frames,
        'marks': _marks,
        'spots': _spots,
        ...more,
      }),
    );
  }
}

void main() {
  setUpAll(() async {
    for (final font in ['Gabarito', 'Onest']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });

  void clip(String name, Future<void> Function(WidgetTester tester) film) =>
      testWidgets(name, (tester) async {
        debugDisableShadows = false;
        try {
          await film(tester);
        } finally {
          debugDisableShadows = true;
        }
      }, timeout: const Timeout(Duration(minutes: 20)));

  void onPhone(WidgetTester tester) => tester.view
    ..padding = const FakeViewPadding(top: 50, bottom: 30)
    ..viewPadding = const FakeViewPadding(top: 50, bottom: 30);

  // The sheet that Android shows over the page. What is around it is see-through.
  clip('share', (tester) async {
    onPhone(tester);
    final app = await TestApp.start(tester, links: _library);
    app.web.pages[_starter] = _page;
    await tester.pumpWidget(
      ShareApp(
        nom: app.nom,
        shared: Incoming.shared(_starter, subject: _page.title),
        leave: () async {},
      ),
    );
    final film = Recorder(app, 'share');
    await film.hold(1.2);
    await film.tap('recipes', says('Add recipes'));
    await film.hold(.7);
    await film.tap('howto', says('Add howto'));
    await film.hold(.7);
    await film.tap('save', find.text('Save link'));
    await film.hold(1.8);
    film.done();
  });

  clip('phone', (tester) async {
    onPhone(tester);
    final app = await TestApp.start(tester, links: [_saved, ..._library]);
    final film = Recorder(app, 'phone');
    await film.hold(.2);
    await film.tap('tags', find.text('Tags'));
    await film.hold(.1);
    film.mark('bubbles');
    final bubbles = {
      for (final tag in app.nom.allTags)
        tag.tag: () {
          final box = tester.getRect(says(RegExp('^${tag.tag}, ')).first);
          return [box.center.dx, box.center.dy, box.width / 2, tag.count];
        }(),
    };
    await film.hold(.6);
    await film.tap('pick1', says(RegExp('^recipes, ')));
    await film.hold(1.1);
    await film.tap('pick2', says(RegExp('^howto, ')));
    await film.hold(1.1);
    await film.tap('show', says(RegExp('^Show ')));
    await film.hold(1);
    film.done({'bubbles': bubbles});
  });

  clip('computer', (tester) async {
    final app = await TestApp.start(tester, size: computer, links: _library);
    app.web.pages[_starter] = _page;
    app.clipboard = _starter;
    final answer = Completer<String>();
    summaries = [
      Summary(
        id: 'claude',
        name: 'Claude Code',
        start: (_) => SummaryRun(answer.future, () {}),
      ),
    ];
    final film = Recorder(app, 'computer');
    await film.hold(.4);
    film.mark('down');
    for (var i = 0; i < 7; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await film.hold(14 / 60);
    }
    await film.tap('add', find.text('Save a link'));
    await film.hold(.8);
    await film.tap('summarize', find.text('Summarize'));
    await film.hold(1);
    film.mark('ready');
    answer.complete(_summary);
    await film.hold(1.2);
    film.done();
  });

  clip('dark', (tester) async {
    onPhone(tester);
    final app = await TestApp.start(tester, links: _library);
    final film = Recorder(app, 'dark');
    app.nom.setLook(Look.dark);
    await app.settle();
    await film.hold(1 / 60);
    film.done();
  });

  clip('dark-computer', (tester) async {
    final app = await TestApp.start(tester, size: computer, links: _library);
    final film = Recorder(app, 'dark-computer');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    app.nom.setLook(Look.dark);
    await app.settle();
    await film.hold(1 / 60);
    film.done();
  });
}
