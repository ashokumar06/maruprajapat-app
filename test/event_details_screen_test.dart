import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/config/theme_config.dart';
import 'package:maru_prajapat/models/event_model.dart';
import 'package:maru_prajapat/views/home/event_details_screen.dart';

void main() {
  test('event status changes at local midnight', () {
    final reference = DateTime(2026, 12, 8, 18);
    final midnight = DateTime(2026, 12, 8);

    bool isPast(DateTime start) =>
        EventModel(id: 1, title: 'Event', startDate: start).isPastOn(reference);

    expect(isPast(midnight.subtract(const Duration(milliseconds: 1))), isTrue);
    expect(isPast(midnight.toUtc()), isFalse);
    expect(isPast(DateTime(2026, 12, 9)), isFalse);
  });

  testWidgets('details shows today as upcoming and yesterday as past', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    Future<void> showEvent(DateTime start) async {
      await tester.pumpWidget(
        MaterialApp(
          home: EventDetailsScreen(
            event: EventModel(id: 1, title: 'Event', startDate: start),
          ),
        ),
      );
    }

    await showEvent(today);
    expect(
      tester.widget<Text>(find.text('आगामी')).style?.color,
      Colors.green.shade700,
    );

    await showEvent(DateTime(now.year, now.month, now.day - 1));
    expect(
      tester.widget<Text>(find.text('बीता')).style?.color,
      ThemeConfig.textSecondary,
    );
  });
}
