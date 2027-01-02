/// The sentences of the piece library that no other screen has. DRAFTS, not
/// approved (`NOT_APPROVED.md`).
library;

import '../ui_copy.dart';

abstract final class PieceCopy {
  static const UiCopy title = ('Pieces', 'Parçalar');
  static const UiCopy ownPiece = ('Our own piece', 'Kendi parçamız');
  static const UiCopy oldWork = (
    'Old work, free to use',
    'Eski eser, kullanımı serbest',
  );
  static const UiCopy traditional = ('Traditional tune', 'Halk ezgisi');
  static const UiCopy loadFailed = (
    'The pieces could not be loaded.',
    'Parçalar yüklenemedi.',
  );

  static const List<UiCopy> all = [
    title,
    ownPiece,
    oldWork,
    traditional,
    loadFailed,
  ];
}
