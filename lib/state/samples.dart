import 'package:nomnom_core/core.dart';

/// Links for "Look around first". They exist only in memory: never written to
/// disk, never synced.
List<Link> sampleLinks(DateTime now) => [
  for (final (i, (days, title, url, description, tags)) in _samples.indexed)
    Link(
      id: '$_mark$i',
      url: url,
      title: title,
      description: description,
      tags: tags,
      added: now.subtract(Duration(days: days, minutes: i)),
    ),
];

const _mark = 'sample-';
bool isSample(Link link) => link.id.startsWith(_mark);

const _samples = [
  (
    0,
    'How Complex Systems Fail',
    'https://how.complexsystems.fail/',
    'Richard Cook lists eighteen reasons complex systems break, and why people keep them running anyway.',
    ['essay', 'reliability', 'safety'],
  ),
  (
    0,
    'Local-first software',
    'https://www.inkandswitch.com/local-first/',
    'The case for apps that keep your data on your own device and sync when they can.',
    ['sync', 'localfirst', 'essay'],
  ),
  (
    0,
    'JSON Lines',
    'https://jsonlines.org/',
    'One JSON value per line. Easy to append, easy to search.',
    ['reference', 'json', 'format'],
  ),
  (
    1,
    'The Zen of Erlang',
    'https://ferd.ca/the-zen-of-erlang.html',
    'Why letting a process crash can be the careful choice.',
    ['erlang', 'reliability', 'talk'],
  ),
  (
    1,
    'Crafting Interpreters',
    'https://craftinginterpreters.com/',
    'Build the same small language twice, first in Java and then in C.',
    ['book', 'compilers'],
  ),
  (
    9,
    'The Raft Consensus Algorithm',
    'https://raft.github.io/',
    'A consensus algorithm designed to be understood, with a visual walkthrough.',
    ['distributed', 'sync', 'reference'],
  ),
  (
    10,
    'The Architecture of Open Source Applications',
    'https://aosabook.org/',
    'Maintainers explain how their own software is put together.',
    ['architecture', 'book', 'reference'],
  ),
  (
    12,
    'Structure and Interpretation of Computer Programs',
    'https://sarabander.github.io/sicp/',
    'The full text, set for reading on a screen.',
    ['lisp', 'book', 'compilers'],
  ),
  (
    40,
    'The Twelve-Factor App',
    'https://12factor.net/',
    'Twelve habits for services that are easy to deploy and move.',
    ['architecture', 'reference'],
  ),
  (
    42,
    'Teach Yourself Programming in Ten Years',
    'https://norvig.com/21-days.html',
    'Peter Norvig on why the short books are wrong.',
    ['essay', 'learning'],
  ),
  (
    45,
    'Choose Boring Technology',
    'https://boringtechnology.club/',
    'Spend novelty where it counts and pick well-understood tools for the rest.',
    ['architecture', 'essay', 'reliability'],
  ),
];
