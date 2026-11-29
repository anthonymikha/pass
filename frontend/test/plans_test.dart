import 'package:flutter_test/flutter_test.dart';
import 'package:pass_app/features/sessions/sessions_screens.dart';

Map<String, dynamic> _b(String on, String repeat, {String? until, String end = '12:00:00'}) =>
    {'starts_on': on, 'start_time': '10:00:00', 'end_time': end, 'repeat': repeat, 'repeat_until': until, 'reason': ''};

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

    final (start, end, label) = blockoutsOn([_b('2026-11-30', 'none', end: '00:00:00')], mon).single;
    expect((start, end, label), (DateTime(2026, 11, 30, 10), DateTime(2026, 12, 1), 'Blocked')); // 00:00 = end of day
  });
}
