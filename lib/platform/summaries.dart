import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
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
  if (Platform.isAndroid) return; // see docs/notes/milestone-4.md
  if (Platform.isIOS) {
    if (await _phone.invokeMethod<bool>('available') ?? false) {
      summaries = const [phoneSummary];
    }
    return;
  }
  summaries = [
    for (final tool in await findSummarizers()) Summary.program(tool),
  ];
}

/// Apple's model, which runs on the phone itself. See `ios/Runner/Summaries.swift`.
const phoneSummary = Summary(
  id: 'apple',
  name: 'Apple Intelligence',
  start: _askPhone,
);

const _phone = MethodChannel('nomnom/summary');

SummaryRun _askPhone(String text) {
  final stopped = Completer<String>();
  void stop() {
    if (stopped.isCompleted) return;
    stopped.completeError(const SummaryProblem('Cancelled'));
    unawaited(_phone.invokeMethod<void>('cancel'));
  }

  Future<String> run() async {
    // The model takes about 4,000 tokens, and how much text that is depends on
    // the language. So when it refuses, try once more with less.
    for (final most in const [9000, 2500]) {
      if (stopped.isCompleted) break;
      try {
        final answer = await _phone.invokeMethod<String>('summarize', {
          'instructions': summaryPrompt,
          'text': text.length > most ? text.substring(0, most) : text,
        });
        if (answer != null && answer.trim().isNotEmpty) return answer.trim();
      } on PlatformException {
        if (text.length <= 2500) break;
      }
    }
    throw const SummaryProblem('This page could not be summarized');
  }

  return SummaryRun(
    Future.any([run(), stopped.future]).timeout(
      const Duration(seconds: 60),
      onTimeout: () {
        stop();
        throw const SummaryProblem('That took too long');
      },
    ),
    stop,
  );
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
