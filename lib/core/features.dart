/// Parts of FitAssist that can be switched off without deleting them.
abstract final class Features {
  /// The admin's dishes: the Web Admin's Dishes pages, "Add to Dishes", and
  /// dishes in the phone's food search. Off since the AI coach makes the meal
  /// ideas (Allen, 2026-12-23). true brings them back; nothing was deleted.
  /// Not final only so tests can check both.
  static bool dishes = false;
}
