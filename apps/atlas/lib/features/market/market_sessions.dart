enum MarketSession {
  mainland('A股', '沪深300', '1.000300', 'sh000300'),
  hongKong('港股', '恒生指数', '100.HSI', 'hkHSI'),
  nasdaq('纳斯达克', '纳斯达克综指', '100.NDX', 'us.IXIC');

  const MarketSession(
    this.label,
    this.benchmark,
    this.indexId,
    this.tencentIndex,
  );

  final String label, benchmark, indexId, tencentIndex;

  static MarketSession? fromLabel(Object? label) =>
      values.where((market) => market.label == label).firstOrNull;

  bool hasClosed(DateTime day, DateTime collectedAt) {
    if (day.weekday > DateTime.friday) return false;
    // Wait for the normal close plus feed settlement. Early closes can wait until this cutoff.
    final (hour, minute) = switch (this) {
      mainland => (7, 5),
      hongKong => (8, 15),
      nasdaq => (_isNewYorkSummerDate(day) ? 20 : 21, 10),
    };
    final cutoff = DateTime.utc(day.year, day.month, day.day, hour, minute);
    return !collectedAt.isBefore(cutoff);
  }

  static bool _isNewYorkSummerDate(DateTime day) {
    DateTime firstSunday(int month) {
      final first = DateTime.utc(day.year, month);
      return first.add(Duration(days: (7 - first.weekday) % 7));
    }

    // Session dates are weekdays, so the Sunday clock-transition hour is immaterial.
    final march = firstSunday(3).add(const Duration(days: 7));
    return !day.isBefore(march) && day.isBefore(firstSunday(11));
  }
}
