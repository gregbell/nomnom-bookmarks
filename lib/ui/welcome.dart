import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../state/nom.dart';
import '../state/setup.dart';
import '../theme/theme.dart';
import 'icons.dart';
import 'open.dart';
import 'widgets.dart';

/// Holds the sign-in that is under way, so a `nomnom://auth` link can find it.
class SetupScope extends InheritedNotifier<Setup> {
  const SetupScope({
    super.key,
    required Setup super.notifier,
    required super.child,
  });
  static Setup of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SetupScope>()!.notifier!;
}

/// Signing in later, from the status line or Settings.
Future<void> showSetup(BuildContext context) => showNomSheet<void>(
  context,
  name: 'Set up NomNom',
  builder: (_) => const _SetupSheet(),
);

class _SetupSheet extends StatefulWidget {
  const _SetupSheet();
  @override
  State<_SetupSheet> createState() => _SetupSheetState();
}

class _SetupSheetState extends State<_SetupSheet> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final setup = SetupScope.of(context);
    if (!_started) {
      _started = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => setup.signIn());
    } else if (setup.step == SetupStep.done) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    header: const Padding(
      padding: EdgeInsets.only(top: 2),
      child: NomLogo(size: 52),
    ),
    children: const [SizedBox(height: 18), SetupSteps(), SizedBox(height: 4)],
  );
}

/// The first screen, and every step until the links show up.
class Welcome extends StatelessWidget {
  const Welcome({super.key});

  @override
  Widget build(BuildContext context) {
    final setup = SetupScope.of(context);
    final wide = columnsOf(context) != Columns.one;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _Circles()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Align(
                    alignment: wide ? Alignment.center : Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 220, 24, 20),
                        child: setup.step == SetupStep.start
                            ? const _Hello()
                            : const SetupSteps(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hello extends StatelessWidget {
  const _Hello();

  @override
  Widget build(BuildContext context) {
    final setup = SetupScope.of(context);
    final text = Theme.of(context).textTheme;
    final c = NomColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Save the good links',
            style: text.displaySmall!.copyWith(
              fontSize: 46,
              height: 1,
              letterSpacing: -1.4,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'NomNom keeps them in a GitHub repo that you own. No NomNom account, and nothing on our servers.',
          style: text.bodyLarge!.copyWith(
            fontSize: 18,
            height: 1.42,
            color: c.quiet,
          ),
        ),
        if (setup.problem != null) _Problem(setup.problem!),
        const SizedBox(height: 28),
        MainButton('Continue with GitHub', onTap: setup.signIn),
        const SizedBox(height: 6),
        Tap(
          onTap: NomScope.read(context).lookAround,
          minHeight: 50,
          radius: 25,
          child: Text(
            'Look around first',
            style: text.bodyLarge!.copyWith(
              fontWeight: FontWeight.w500,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: NomColors.of(context).well,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
    ),
  );
}

/// What to do now, one step at a time.
class SetupSteps extends StatefulWidget {
  const SetupSteps({super.key});
  @override
  State<SetupSteps> createState() => _SetupStepsState();
}

class _SetupStepsState extends State<SetupSteps> {
  final _name = TextEditingController(text: 'bookmarks');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final setup = SetupScope.of(context);
    final text = Theme.of(context).textTheme;
    final (title, words, content) = _step(setup, text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            title,
            style: text.headlineMedium!.copyWith(fontSize: 32),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          words,
          style: text.bodyLarge!.copyWith(color: NomColors.of(context).quiet),
        ),
        if (setup.problem != null) _Problem(setup.problem!),
        const SizedBox(height: 22),
        ...content,
      ],
    );
  }

  Widget _second(String text, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Tap(
      onTap: onTap,
      minHeight: 48,
      radius: 24,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium!
            .copyWith(fontWeight: FontWeight.w500, height: 1.35),
      ),
    ),
  );

  (String, String, List<Widget>) _step(Setup setup, TextTheme text) {
    const waiting = Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Align(alignment: Alignment.centerLeft, child: Spinner(size: 28)),
    );
    switch (setup.step) {
      case SetupStep.start:
        return (
          'Sign in to GitHub',
          'Your browser opens GitHub, and brings you back here.',
          [MainButton('Continue with GitHub', onTap: setup.signIn)],
        );
      case SetupStep.browser:
        return (
          'Finish in your browser',
          'Sign in on GitHub’s page. NomNom carries on by itself when you are done.',
          [
            waiting,
            const SizedBox(height: 10),
            MainButton('Open the page again', onTap: setup.openAgain),
            _second('Cancel', setup.cancel),
          ],
        );
      case SetupStep.code:
        final device = setup.device!;
        return (
          'Type this code on GitHub',
          'Open ${device.page.host}${device.page.path} on any device, sign in, and type the code. '
              'Never type a code that someone else sent you.',
          [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: NomColors.of(context).well,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      device.code,
                      style: text.headlineMedium!.copyWith(letterSpacing: 2),
                    ),
                  ),
                  RoundButton(
                    NomIcons.copy,
                    label: 'Copy the code',
                    color: NomColors.of(context).sheet,
                    onTap: () =>
                        Clipboard.setData(ClipboardData(text: device.code)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            MainButton('Open GitHub', onTap: () => openPage(device.page)),
            _second('Cancel', setup.cancel),
          ],
        );
      case SetupStep.looking || SetupStep.done:
        return ('Looking for your links', 'This takes a moment.', [waiting]);
      case SetupStep.install:
        return (
          'Give NomNom one repo',
          'On GitHub’s page, choose “Only select repositories”. Pick your bookmarks repo if you '
              'have one. If not, pick any repo, and NomNom offers to make one next.',
          [
            MainButton('Open GitHub', onTap: () => openPage(setup.installPage)),
            const SizedBox(height: 10),
            _Check(setup),
          ],
        );
      case SetupStep.create:
        return (
          'Make your bookmarks repo',
          'A new private repo in your GitHub account, ${setup.login}. Only you can see it.',
          [
            Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
              decoration: BoxDecoration(
                color: NomColors.of(context).well,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                children: [
                  Text(
                    '${setup.login}/',
                    style: text.bodyLarge!.copyWith(
                      color: NomColors.of(context).quiet,
                    ),
                  ),
                  Expanded(
                    child: BareField(
                      controller: _name,
                      label: 'Name of the repo',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            MainButton(
              'Create private repo',
              busy: setup.busy,
              onTap: setup.busy
                  ? null
                  : () => setup.create(
                      _name.text.trim().replaceAll(
                        RegExp(r'[^A-Za-z0-9._-]+'),
                        '-',
                      ),
                    ),
            ),
            if (setup.problem != null)
              _second(
                'Use GitHub’s own form instead',
                () => openPage(setup.newRepoPage),
              ),
            const SizedBox(height: 6),
            _Check(setup),
            if (setup.others.isNotEmpty) ..._existing(setup, text),
          ],
        );
      case SetupStep.choose:
        return (
          'Which one has your links?',
          'NomNom found more than one bookmarks repo.',
          [
            for (final repo in setup.found)
              _RepoRow(repo, onTap: () => setup.use(repo)),
          ],
        );
    }
  }

  /// Repos the person already gave to NomNom, that it has not set up.
  List<Widget> _existing(Setup setup, TextTheme text) => [
    const SizedBox(height: 18),
    Text('Or use one you have', style: text.titleLarge),
    const SizedBox(height: 4),
    Text(
      'NomNom adds one small file, nomnom.json, and a bookmarks folder. Your other files stay as they are.',
      style: text.bodySmall,
    ),
    const SizedBox(height: 10),
    for (final repo in setup.others.take(20))
      _RepoRow(repo, onTap: setup.busy ? null : () => setup.adopt(repo)),
  ];
}

class _Check extends StatelessWidget {
  const _Check(this.setup);
  final Setup setup;
  @override
  Widget build(BuildContext context) => Center(
    child: PillButton(
      setup.busy ? 'Checking…' : 'Check again',
      onTap: setup.busy ? null : setup.look,
    ),
  );
}

class _RepoRow extends StatelessWidget {
  const _RepoRow(this.repo, {required this.onTap});
  final RepoInfo repo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Tap(
      onTap: onTap,
      color: NomColors.of(context).well,
      radius: 24,
      minHeight: 60,
      align: null,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  repo.name,
                  style: Theme.of(context).textTheme.bodyMedium!
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  repo.private ? 'Private' : 'Public: anyone can read it',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const NomIcon(NomIcons.next, size: 22),
        ],
      ),
    ),
  );
}

/// The colored circles and the logo, placed as drawn on a 390 wide phone.
class _Circles extends StatelessWidget {
  const _Circles();

  static const _all = [
    (-34.0, -8.0, 208.0, Color(0xFF8FCBFF)),
    (178.0, -42.0, 168.0, Color(0xFFFF9088)),
    (296.0, 106.0, 144.0, Color(0xFFC3E261)),
    (-52.0, 230.0, 132.0, Color(0xFFB9A5FF)),
    (282.0, 284.0, 112.0, Color(0xFF7EDDB8)),
    (58.0, 372.0, 60.0, Color(0xFFFFB3DC)),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Smaller on a short screen, so the words keep their room.
      final scale = (box.maxHeight / 844).clamp(.55, 1.0);
      final wide = box.maxWidth > 760;
      return ExcludeSemantics(
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: wide
                  ? (box.maxWidth - 390 * scale) / 2
                  : (box.maxWidth - 390) / 2,
              top: 0,
              width: 390,
              height: 460,
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.topCenter,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final (x, y, size, color) in _all)
                      Positioned(
                        left: x,
                        top: y,
                        child: Container(
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    const Positioned(
                      left: 119,
                      top: 196,
                      child: NomLogo(size: 152),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
