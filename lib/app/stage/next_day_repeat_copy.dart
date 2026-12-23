import '../ui_copy.dart';

/// O2-079 copy. No "wrong", no "fail", no lost streak: a bar that is not there
/// yet or was not heard is said plainly and costs nothing.
abstract final class NextDayRepeatCopy {
  static const UiCopy title = (
    'One bar to play again',
    'Yeniden çalınacak tek ölçü',
  );
  static const UiCopy target = (
    'Target: bar {v0} at {v1}',
    'Hedef: {v0}. ölçü, {v1}',
  );
  static const UiCopy targetFree = (
    'Target: bar {v0}, at your own pace',
    'Hedef: {v0}. ölçü, kendi hızında',
  );
  static const UiCopy withHelp = ('With help', 'Yardımla');
  static const UiCopy withoutHelp = (
    'Without help, on a later day',
    'Sonraki bir gün, yardımsız',
  );
  static const UiCopy attempt = ('Try {v0}', '{v0}. deneme');
  static const UiCopy matched = ('Matched the line', 'Yazılanla örtüştü');
  static const UiCopy notYet = (
    'Practise it a little more; it comes back tomorrow',
    'Biraz daha çalış; yarın geri gelir',
  );
  static const UiCopy practising = ('Still practising', 'Çalışma sürüyor');
  static const UiCopy unclear = ('Unclear: no result', 'Belirsiz: sonuç yok');
  static const UiCopy onMyOwn = (
    'On your own: not measured',
    'Kendin çalıştın: ölçülmedi',
  );
  static const UiCopy notPlayed = ('Not played yet', 'Henüz çalınmadı');
  static const UiCopy comesBack = (
    'It comes back tomorrow, without the notes.',
    'Yarın, notalar olmadan geri gelir.',
  );
  static const UiCopy dueNow = (
    'Play it once from memory. The example opens after your try.',
    'Bir kez ezberden çal. Örnek, denemenden sonra açılır.',
  );
  static const UiCopy unclearHelp = (
    'I could not hear enough to tell. It does not count against you. Try again, check the setup or practise on your own.',
    'Karar verecek kadar duyamadım. Bu aleyhine sayılmaz. Tekrar dene, kurulumu kontrol et ya da kendin çalış.',
  );
  static const UiCopy playFromMemory = ('Play from memory', 'Ezberden çal');
  static const UiCopy practiseBar = ('Practise this bar', 'Bu ölçüyü çalış');
  static const UiCopy practisedAlone = (
    'I practised on my own',
    'Kendim çalıştım',
  );
  static const UiCopy logTitle = (
    'Bars played again without help',
    'Yardımsız yeniden çalınan ölçüler',
  );
  static const UiCopy logRow = ('{v0}, bar {v1}', '{v0}, {v1}. ölçü');

  static const List<UiCopy> all = [
    title,
    target,
    targetFree,
    withHelp,
    withoutHelp,
    attempt,
    matched,
    notYet,
    practising,
    unclear,
    onMyOwn,
    notPlayed,
    comesBack,
    dueNow,
    unclearHelp,
    playFromMemory,
    practiseBar,
    practisedAlone,
    logTitle,
    logRow,
  ];
}
