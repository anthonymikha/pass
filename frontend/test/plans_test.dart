import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:pass_app/features/sessions/sessions_screens.dart';

import 'helpers.dart';

Map<String, dynamic> _b(String on, String repeat, {String? until, String end = '12:00:00'}) =>
    {'starts_on': on, 'start_time': '10:00:00', 'end_time': end, 'repeat': repeat, 'repeat_until': until, 'reason': '', 'id': 1};

void main() {
  test('block-outs occur on the days the server says they do', () {
    final mon = DateTime(2026, 11, 30), tue = DateTime(2026, 12, 1), nextMon = DateTime(2026, 12, 7);
    bool on(Map<String, dynamic> b, DateTime d) => blockoutsOn([b], d).isNotEmpty;

    expect(on(_b('2026-11-30', 'none'), mon), isTrue);
    expect(on(_b('2026-11-30', 'none'), tue), isFalse);
    expect(on(_b('2026-11-30', 'daily', until: '2026-12-01'), tue), isTrue);
    expect(on(_b('2026-11-30', 'daily', until: '2026-12-01'), nextMon), isFalse);
    expect(on(_b('2026-12-01', 'daily'), mon), isFalse); // before the first date
    expect(on(_b('2026-11-30', 'weekly'), nextMon), isTrue);
    expect(on(_b('2026-11-30', 'weekly'), tue), isFalse);
    expect(on(_b('2026-11-01', 'monthly'), tue), isTrue);
    final workDays = {..._b('2026-11-30', 'weekly'), 'weekdays': [0, 1, 2, 3, 4]};
    expect([for (var d = 0; d < 7; d++) on(workDays, DateTime(2026, 11, 30 + d))],
        [true, true, true, true, true, false, false]); // Monday to Friday, no weekend

    final (start, end, label, _) = blockoutsOn([_b('2026-11-30', 'none', end: '00:00:00')], mon).single;
    expect((start, end, label), (DateTime(2026, 11, 30, 10), DateTime(2026, 12, 1), 'Blocked')); // 00:00 = end of day
  });

  testWidgets('the add menu blocks out the next hour; a tap on the block-out deletes it', (tester) async {
    final blockouts = <Map<String, Object?>>[];
    final api = FakeApi({
      'GET /api/me/sessions/': (_) => page([]),
      'GET /api/me/blockouts/': (_) => page(blockouts),
      'POST /api/me/blockouts/': (s) {
        blockouts.add({...(s.body as Map).cast<String, Object?>(), 'id': 5});
        return (201, blockouts.last);
      },
      'GET /api/me/blockouts/5/': (_) => blockouts.single,
      'DELETE /api/me/blockouts/5/': (_) {
        blockouts.clear();
        return (204, null);
      },
    });
    await startApp(tester, api, '/sessions', me: meJson(), size: const Size(390, 900));

    await tapLabel(tester, 'Add');
    expect(find.text('Book a court'), findsOneWidget);
    expect(find.text('Train with a coach'), findsOneWidget);
    await tapText(tester, 'Block out time');
    await enter(tester, 'Work, travel… (optional)', 'Gym');
    await tapText(tester, 'Block out');

    final body = api.calls('POST', '/api/me/blockouts/').single.body as Map;
    expect(body['repeat'], 'none');
    expect(body['reason'], 'Gym');
    int hour(Object? hms) => int.parse('$hms'.split(':')[0]);
    expect((hour(body['end_time']) - hour(body['start_time'])) % 24, 1); // an hour

    // Back on the calendar (the next hour is today or tomorrow, both in view): tap it to change or delete it.
    final onCalendar = find.textContaining('Gym');
    await tester.ensureVisible(onCalendar);
    await tester.tap(onCalendar);
    await settle(tester);
    await tapText(tester, 'Delete block-out');
    await tapText(tester, 'Delete');
    expect(api.calls('DELETE', '/api/me/blockouts/5/'), hasLength(1));
  });
}
