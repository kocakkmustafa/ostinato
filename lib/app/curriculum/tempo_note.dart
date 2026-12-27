/// [text] with the note its tempo counts: a line whose tempo counts [dotted]
/// quarters (`V1Lesson.countsDottedQuarters`) says `♩.=50`, not `♩=50`. The
/// one place for this, on every page. Plain Dart, no Flutter.
String tempoNote(String text, {required bool dotted}) =>
    dotted ? text.replaceAll('♩=', '♩.=') : text;
