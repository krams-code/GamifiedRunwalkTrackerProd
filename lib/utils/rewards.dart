/// Distance-based rewards shared by solo activities and duels. Time and speed
/// still determine eligibility, but do not multiply earnings. Mirrored in rules.
abstract final class RunRewards {
  /// Persisted distance precision: whole meters. Use integers at reward
  /// boundaries instead of flooring an imprecise binary kilometer product.
  static int recordedMeters(double km) => (km * 1000).round();
  static String distanceLabel(double km) =>
      (recordedMeters(km) / 1000).toStringAsFixed(3);
  static const int economyVersion = 3;
  static const double xpPerKm = 100;
  static const double coinsPerKm = 10;
  static const int challengeXp = 25;
  static const int ghostWinXp = 25;
  static const int maxEventXp = 75;
  static const int dailyCoinCap = 12000;
  static const List<(int, int)> streakRewards = [
    (3, 10),
    (7, 20),
    (14, 30),
    (30, 50),
  ];

  /// GPS speed display cap; a solo segment above maxKmh + 5 is ignored.
  static const double maxKmh = 25;

  /// Highest mode multiplier in the game (rules use it as a ceiling).
  static const double maxMult = 1;

  /// Shortest run that counts (saved, rewards, streak day, badges).
  static const double minCountKm = 0.2;

  /// Current eligibility heuristic, not a universal human running limit.
  static const double maxAvgRunKmh = 16;

  /// Coins inside each Pace Keeper loot chest (paid with the run).
  static const int lootChestCoins = 0;

  /// Average speed while moving (km/h), 0 when there is too little data.
  static double movingKmh(double km, int activeSeconds) =>
      activeSeconds < 30 ? 0 : km / (activeSeconds / 3600);

  static int xp({
    required double km,
    required int activeSeconds,
    required double mult,
    int bonusXp = 0,
  }) {
    // Keep legacy named arguments so old queued runs can be recomputed.
    return (recordedMeters(km) * xpPerKm / 1000).round() +
        bonusXp.clamp(0, maxEventXp);
  }

  static int coins({required double km, required double mult}) =>
      (recordedMeters(km) * coinsPerKm / 1000).floor();
}
