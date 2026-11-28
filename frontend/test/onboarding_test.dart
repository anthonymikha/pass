import 'package:flutter_test/flutter_test.dart';
import 'package:pass_app/features/auth/onboarding_screen.dart';

import 'helpers.dart';

void main() {
  test('age counts whole years, birthday included', () {
    final born = DateTime(2000, 6, 15);
    expect(ageOn(born, DateTime(2026, 6, 14)), 25);
    expect(ageOn(born, DateTime(2026, 6, 15)), 26);
  });

  testWidgets('a new account answers the onboarding questions and they are saved in one go', (tester) async {
    final me = {...meJson(), 'onboarded': false};
    final api = FakeApi({
      'GET /api/sports/': (_) => [{'id': 1, 'name': 'Padel'}, {'id': 2, 'name': 'Tennis'}],
      'PATCH /api/me/': (s) => {...me, ...(s.body as Map).cast<String, Object?>()},
    });
    await startApp(tester, api, '/friends', me: me);

    expect(find.text('Nice to meet you, Pat! When were you born?'), findsOneWidget);
    await tapText(tester, 'Skip');
    await tapText(tester, 'Female'); // moves on by itself
    await settle(tester);
    expect(find.text('How tall are you?'), findsOneWidget);
    await tapText(tester, 'Continue'); // takes the height shown
    await tapText(tester, 'Padel');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Regular');
    await tapText(tester, "Let's go");

    expect(api.calls('PATCH', '/api/me/').single.body, {
      'sex': 'female', 'height_cm': '170', 'sports': [1], 'activity_level': 'regular', 'onboarded': true,
    });
    expect(find.text('How active are you?'), findsNothing); // the router left onboarding
  });
}
