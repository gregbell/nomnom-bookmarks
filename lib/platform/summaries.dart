import 'dart:io';

import 'package:nomnom_core/core.dart';

import '../state/nom.dart';

/// Something on this device that can shorten a page's text.
class Summary {
  const Summary({
    required this.id,
    required this.name,
    required this.start,
    this.sendsAway = false,
  });

  final String id;
  final String name;
  final bool sendsAway;
  final SummaryRun Function(String text) start;

  Summary.program(Summarizer tool)
    : this(
        id: tool.id,
        name: tool.name,
        sendsAway: tool.sendsAway,
        start: (text) => summarize(tool, text),
      );
}

/// What was found on this device when the app started.
List<Summary> summaries = const [];

Future<void> findSummaries() async {
  if (Platform.isAndroid || Platform.isIOS) return; // see milestones 4 and 5
  summaries = [
    for (final tool in await findSummarizers()) Summary.program(tool),
  ];
}

/// The one to use, or null when there is none or it is switched off.
Summary? chosenSummary(Nom nom) {
  switch (nom.summarizer) {
    case 'off':
      return null;
    case 'own':
      final own = ownSummarizer(nom.ownCommand);
      return own == null ? null : Summary.program(own);
    case final id:
      return summaries.where((s) => s.id == id).firstOrNull ??
          (id == null ? summaries.firstOrNull : null);
  }
}
