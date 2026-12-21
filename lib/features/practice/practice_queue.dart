/// The order practice cards are shown in: open cards the user has not put
/// off yet come first (in [open] order), then the ones put off with
/// "Ще повторю", in the order they were put off. Ids in [postponed] that are
/// no longer open (learned meanwhile) are skipped.
List<T> practiceQueue<T>(List<T> open, List<String> postponed, String Function(T) idOf) {
  final byId = {for (final card in open) idOf(card): card};
  final later = postponed.toSet();
  return [
    for (final card in open)
      if (!later.contains(idOf(card))) card,
    for (final id in postponed)
      if (byId[id] != null) byId[id] as T,
  ];
}
