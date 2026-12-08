import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:corazon_clean/class_period_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final previousPeriod = DateTime.utc(2025, 1, 1);
  final newPeriod = DateTime.utc(2025, 8, 1);

  test('history view excludes previous periods and keeps same-period records',
      () {
    expect(
      isHistoryInPeriod(
        {'tanggal': Timestamp.fromDate(previousPeriod)},
        startsAt: newPeriod,
      ),
      isFalse,
    );
    expect(
      isHistoryInPeriod(
        {'tanggal': Timestamp.fromDate(newPeriod)},
        startsAt: newPeriod,
      ),
      isTrue,
    );
  });

  test('period history archival keeps data within the archived class bounds',
      () {
    final archiveEnd = DateTime.utc(2026, 1, 1);

    expect(
      isHistoryInPeriod(
        {'tanggal': Timestamp.fromDate(previousPeriod)},
        startsAt: newPeriod,
        endsAt: archiveEnd,
      ),
      isFalse,
    );
    expect(
      isHistoryInPeriod(
        {'tanggal': Timestamp.fromDate(newPeriod)},
        startsAt: newPeriod,
        endsAt: archiveEnd,
      ),
      isTrue,
    );
    expect(
      isHistoryInPeriod(
        {'tanggal': Timestamp.fromDate(archiveEnd)},
        startsAt: newPeriod,
        endsAt: archiveEnd,
      ),
      isFalse,
    );
  });

  test('legacy records remain visible when period boundaries are unavailable',
      () {
    expect(isHistoryInPeriod({'nilai': 80}), isTrue);
  });

  test('undated records do not leak into a known active period', () {
    expect(
      isHistoryInPeriod({'nilai': 80}, startsAt: newPeriod),
      isFalse,
    );
    expect(
      isHistoryInPeriod(
        {'nilai': 80},
        startsAt: newPeriod,
        includeUndated: true,
      ),
      isTrue,
    );
  });
}
