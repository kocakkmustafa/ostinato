// Made-up pieces and sources for the piece library tests.
import 'package:ostinato/app/pieces/piece.dart';

Map<String, dynamic> ownPiece({
  String id = 'guitar-1-made-up',
  String course = 'guitar',
  int level = 1,
}) => {
  'id': id,
  'course': course,
  'level': level,
  'kind': 'own',
  'title': 'Made Up Tune',
  'meter': '4/4',
  'tempo': 80,
  'notes': 'C4:w',
  'proof': {
    'composer': 'A made-up writer',
    'composerDied': 'not applicable',
    'date': '2027-01-02',
    'whyFree': 'made up for a test',
    'arrangement': 'Our own.',
    'sources': <String>[],
  },
};

Map<String, dynamic> oldPiece({
  Object composerDied = 1850,
  int? firstPrint,
  List<String> sources = const ['notes', 'dates'],
}) => {
  ...ownPiece(id: 'guitar-2-old', level: 2),
  'kind': 'public-domain',
  'title': 'Old Made Up Tune',
  'proof': {
    'composer': 'An old made-up writer',
    'composerDied': composerDied,
    'date': 'printed long ago',
    'whyFree': 'made up for a test',
    'arrangement': 'Our own.',
    'firstPrint': ?firstPrint,
    'sources': sources,
  },
};

const Map<String, PieceSource> madeUpSources = {
  'notes': PieceSource(
    id: 'notes',
    link: 'https://example.invalid/notes',
    shows: 'notes',
    about: {'Old Made Up Tune'},
  ),
  'dates': PieceSource(
    id: 'dates',
    link: 'https://example.invalid/dates',
    shows: 'dates',
    about: {'An old made-up writer'},
  ),
};
