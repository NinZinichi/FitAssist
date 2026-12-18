/// Dates in the Philippines (Asia/Manila).
///
/// The Philippines is always 8 hours ahead of world time (UTC) and never
/// changes its clocks, so no time-zone package is needed.
/// All dates here are plain calendar days (time 00:00, marked UTC so the
/// phone's own time zone can never shift them).
abstract final class PhDate {
  static const offset = Duration(hours: 8);

  /// Users must be at least this old (SPEC section 1).
  static const minimumAge = 18;

  /// Today's date in the Philippines. [now] is for tests (a pretend clock).
  static DateTime today([DateTime? now]) {
    final manila = (now ?? DateTime.now()).toUtc().add(offset);
    return DateTime.utc(manila.year, manila.month, manila.day);
  }

  /// A plain calendar day.
  static DateTime day(int year, int month, int day) =>
      DateTime.utc(year, month, day);

  /// Full years from [birthdate] to [on] (SPEC 6b: age = full years from
  /// birthdate on the Philippine date). Same answer as the database's
  /// `age()`: someone born on Feb 29 turns a year older on Mar 1 in
  /// non-leap years.
  static int ageOn(DateTime birthdate, DateTime on) {
    var years = on.year - birthdate.year;
    final birthdayNotYet =
        on.month < birthdate.month ||
        (on.month == birthdate.month && on.day < birthdate.day);
    if (birthdayNotYet) years--;
    return years;
  }

  /// The latest birthdate that is 18+ on [today]. Same rule as the database
  /// check (`today - interval '18 years'`): the day is moved back to the
  /// month's last day when needed (Feb 29 -> Feb 28).
  static DateTime latestAdultBirthdate(DateTime today) {
    final year = today.year - minimumAge;
    final lastDay = DateTime.utc(year, today.month + 1, 0).day;
    final dayOfMonth = today.day > lastDay ? lastDay : today.day;
    return DateTime.utc(year, today.month, dayOfMonth);
  }

  /// True when someone born on [birthdate] is 18 or older on [today].
  static bool isAdult(DateTime birthdate, DateTime today) =>
      !birthdate.isAfter(latestAdultBirthdate(today));

  /// The database refuses birthdates before this.
  static final earliestBirthdate = DateTime.utc(1900, 1, 1);

  /// 2000-01-31 (the way the database stores a date).
  static String toDb(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime fromDb(String s) {
    final p = DateTime.parse(s);
    return DateTime.utc(p.year, p.month, p.day);
  }
}
