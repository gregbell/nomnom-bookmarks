import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/summaries.dart';
import '../state/nom.dart';
import '../theme/theme.dart';
import 'icons.dart';
import 'import_sheet.dart';
import 'open.dart';
import 'status_line.dart';
import 'welcome.dart';
import 'widgets.dart';

const appVersion = '0.1.0';

const bookmarklet =
    "javascript:location.href='nomnom://save?url='+encodeURIComponent(location.href)"
    "+'&title='+encodeURIComponent(document.title)";

/// How to add the button. The Chrome Web Store, once it is there.
final buttonPage = Uri.parse(
  'https://github.com/gregbell/nomnom-bookmarks#the-button-for-chrome',
);

Future<void> showSettings(BuildContext context) => showNomSheet<void>(
  context,
  name: 'Settings',
  builder: (_) => const _Settings(),
);

class _Settings extends StatelessWidget {
  const _Settings();

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    return SheetBody(
      header: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Settings',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      children: [
        const SizedBox(height: 8),
        _GitHub(nom),
        SettingsRow(
          title: 'Import links',
          note: 'From Delicious, Pinboard or a browser',
          action: PillButton('Choose file', onTap: () => pickImport(context)),
        ),
        _Summaries(nom),
        SettingsRow(
          title: 'Dark mode',
          below: Choice(
            options: const {
              Look.system: 'System',
              Look.light: 'Light',
              Look.dark: 'Dark',
            },
            value: nom.look,
            onChanged: nom.setLook,
          ),
        ),
        if (isComputer)
          SettingsRow(
            title: 'Save from your browser',
            note:
                'With the NomNom button for Chrome and browsers like it. In any other, '
                'make a bookmark with our address and click it on a page',
            below: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PillButton('Get the button', onTap: () => openPage(buttonPage)),
                PillButton(
                  'Copy address',
                  onTap: () async {
                    await Clipboard.setData(
                      const ClipboardData(text: bookmarklet),
                    );
                    nom.say('Address copied');
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ),
        if (nom.damagedCount > 0)
          SettingsRow(
            title: nom.damagedCount == 1
                ? '1 line could not be read'
                : '${nom.damagedCount} lines could not be read',
            note: 'NomNom keeps them as they are in your repo. You can fix them there.',
          ),
        SettingsRow(
          title: 'About NomNom',
          note: 'Version $appVersion. Free and open source',
          last: true,
          action: PillButton(
            'Licenses',
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'NomNom Bookmarks',
              applicationVersion: appVersion,
              applicationIcon: const Padding(
                padding: EdgeInsets.all(16),
                child: NomLogo(size: 64),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One line of settings: words on the left, something to tap on the right.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.note,
    this.action,
    this.below,
    this.last = false,
  });

  final String title;
  final String? note;
  final Widget? action, below;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    // Large text needs the whole width.
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 14,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                    if (note != null)
                      Text(note!, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              if (!large) ?action,
            ],
          ),
          if (large && action != null)
            Align(alignment: Alignment.centerLeft, child: action),
          ?below,
        ],
      ),
    );
  }
}

class _GitHub extends StatelessWidget {
  const _GitHub(this.nom);
  final Nom nom;

  @override
  Widget build(BuildContext context) {
    final repo = nom.repo;
    if (repo == null) {
      return SettingsRow(
        title: 'GitHub',
        note: 'Not set up. Your links are only on this device.',
        action: PillButton('Set up', onTap: () => showSetup(context)),
      );
    }
    final (words, fix, act) = statusWords(context, nom);
    return SettingsRow(
      title: 'GitHub',
      note: '$repo\n${words ?? syncedWords(nom)}',
      action: RoundButton(
        NomIcons.open,
        label: 'Open the repo on GitHub',
        isLink: true,
        iconSize: 21,
        onTap: () => openPage(Uri.parse(nom.repoPage!)),
      ),
      below: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (fix != null)
            PillButton(fix, onTap: act)
          else
            PillButton(
              'Sync now',
              onTap: nom.sync == SyncState.syncing ? null : nom.syncNow,
            ),
          PillButton('Sign out', onTap: () => _askSignOut(context, nom)),
        ],
      ),
    );
  }

  static Future<void> _askSignOut(BuildContext context, Nom nom) async {
    final yes = await showNomSheet<bool>(
      context,
      name: 'Sign out?',
      builder: (context) => SheetBody(
        header: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Sign out?',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        footer: MainButton(
          'Sign out',
          onTap: () => Navigator.of(context).pop(true),
        ),
        children: [
          const SizedBox(height: 12),
          Text(
            'Your links are put away until you sign in again. Nothing is lost: they stay in your repo '
            'and on this device. Another GitHub account gets its own links.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
    if ((yes ?? false) && context.mounted) {
      final setup = SetupScope.read(context);
      Navigator.of(context).pop();
      await setup.signOut();
    }
  }
}

String syncedWords(Nom nom) {
  if (nom.sync == SyncState.syncing) return 'Syncing…';
  final last = nom.lastSync;
  if (last == null) return 'Not synced yet';
  final minutes = nom.now.difference(last).inMinutes;
  return switch (minutes) {
    < 1 => 'Synced just now',
    1 => 'Synced a minute ago',
    < 60 => 'Synced $minutes minutes ago',
    < 120 => 'Synced an hour ago',
    _ => 'Synced ${minutes ~/ 60} hours ago',
  };
}

class _Summaries extends StatefulWidget {
  const _Summaries(this.nom);
  final Nom nom;
  @override
  State<_Summaries> createState() => _SummariesState();
}

class _SummariesState extends State<_Summaries> {
  late final _own = TextEditingController(text: widget.nom.ownCommand);

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nom = widget.nom;
    if (!isComputer) {
      if (summaries.isEmpty) return const SizedBox.shrink();
      return SettingsRow(
        title: 'Summaries',
        note: 'Made on this phone, only when you ask',
        action: NomSwitch(
          on: nom.summarizer != 'off',
          label: 'Summaries',
          onChanged: (on) => nom.setSummarizer(on ? summaries.first.id : 'off'),
        ),
      );
    }
    final c = NomColors.of(context);
    final id = nom.summarizer ?? summaries.firstOrNull?.id ?? 'off';
    final tool = summaries.where((s) => s.id == id).firstOrNull;
    final sends = tool?.sendsAway ?? false;
    return SettingsRow(
      title: 'Summaries',
      note: switch (id) {
        'off' when summaries.isEmpty =>
          'Install Ollama or Claude Code, or use your own command',
        'off' => 'Off',
        'own' =>
          'Your command gets the page text on its input and prints the summary',
        _ when sends =>
          'Only when you ask. ${tool!.name} sends the page text to its maker',
        _ => 'Only when you ask. The page text stays on this computer',
      },
      below: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Choice(
            options: {
              for (final summary in summaries) summary.id: summary.name,
              'own': 'Your own',
              'off': 'Off',
            },
            value: id,
            onChanged: nom.setSummarizer,
          ),
          if (id == 'own')
            Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
              decoration: BoxDecoration(
                color: c.well,
                borderRadius: BorderRadius.circular(24),
              ),
              child: BareField(
                controller: _own,
                label: 'Your command',
                hint: 'llm --model small',
                keyboard: TextInputType.url,
                onChanged: nom.setOwnCommand,
              ),
            ),
        ],
      ),
    );
  }
}
