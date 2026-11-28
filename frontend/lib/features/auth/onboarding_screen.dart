// After sign-up, one question per screen: birthday, gender, height, sports, how active. Every step can be skipped;
// the answers go to the server in one PATCH /api/me/ at the end, with `onboarded: true`.
import 'package:flutter/cupertino.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/alerts.dart';
import '../../widgets/controls.dart';
import 'step_frame.dart';

/// Whole years between [born] and [today].
int ageOn(DateTime born, DateTime today) =>
    today.year -
    born.year -
    (today.month < born.month || (today.month == born.month && today.day < born.day) ? 1 : 0);

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _count = 5;
  static const _minHeight = 100, _maxHeight = 230;
  static const _activity = [
    ('light', 'Easy going', 'Once a week or less'),
    ('regular', 'Regular', '2 to 3 times a week'),
    ('active', 'Very active', '4 or more times a week'),
    ('athlete', 'Athlete', 'I train every day or compete'),
  ];

  int _step = 0;
  bool _forward = true;
  bool _busy = false;

  DateTime? _born;
  String? _sex;
  int? _height;
  final Set<int> _sports = {};
  String? _level;
  List<Map<String, dynamic>>? _allSports;

  final _today = DateTime.now();
  late final _heightScroll = FixedExtentScrollController(initialItem: 170 - _minHeight);

  @override
  void initState() {
    super.initState();
    _loadSports();
  }

  @override
  void dispose() {
    _heightScroll.dispose();
    super.dispose();
  }

  Future<void> _loadSports() async {
    try {
      final data = await ApiClient.instance.get('/api/sports/') as List<dynamic>;
      if (mounted) setState(() => _allSports = data.cast<Map<String, dynamic>>());
    } on ApiException {
      if (mounted) setState(() => _allSports = const []); // the step shows nothing to pick; Skip still works
    }
  }

  String get _first => (AppState.instance.me?.fullName ?? '').trim().split(RegExp(r'\s+')).first;

  bool get _answered => switch (_step) {
        0 => _born != null,
        1 => _sex != null,
        2 => true, // the picker always shows a height; Continue takes it
        3 => _sports.isNotEmpty,
        _ => _level != null,
      };

  void _go(int step) => setState(() {
        _forward = step > _step;
        _step = step;
      });

  Future<void> _next() async {
    if (_busy) return;
    if (_step == 2) _height ??= 170;
    if (_step < _count - 1) return _go(_step + 1);
    setState(() => _busy = true);
    try {
      await AppState.instance.updateMe({
        if (_born != null)
          'date_of_birth':
              '${_born!.year.toString().padLeft(4, '0')}-${_born!.month.toString().padLeft(2, '0')}-${_born!.day.toString().padLeft(2, '0')}',
        if (_sex != null) 'sex': _sex,
        if (_height != null) 'height_cm': '$_height',
        if (_sports.isNotEmpty) 'sports': _sports.toList(),
        if (_level != null) 'activity_level': _level,
        'onboarded': true,
      });
      // The router leaves onboarding once `onboarded` is true.
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e, title: "Couldn't save");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Moves on without an answer to this step (clears one given before).
  void _skip() {
    switch (_step) {
      case 0: _born = null;
      case 1: _sex = null;
      case 2: _height = null;
      case 3: _sports.clear();
      default: _level = null;
    }
    if (_step == 2) return _go(3); // _next would take the shown height
    _next();
  }

  /// A one-tap answer: show the choice, then move on by itself.
  void _pick(VoidCallback set) {
    setState(set);
    final step = _step;
    Future.delayed(const Duration(milliseconds: 280), () {
      if (mounted && _step == step) _next();
    });
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, child) = switch (_step) {
      0 => ('Nice to meet you, $_first! When were you born?', 'Coaches use your age to set the right load.', _birthday()),
      1 => ('What is your gender?', 'Used for your training and recovery numbers.', _gender()),
      2 => ('How tall are you?', 'Scroll to your height.', _heightPicker()),
      3 => ('What do you play?', 'Pick all that apply. We use it to suggest courts, coaches and friends.', _sportsGrid()),
      _ => ('How active are you?', 'On a normal week, counting every sport.', _activityList()),
    };
    return StepFrame(
      step: _step,
      count: _count,
      forward: _forward,
      title: title,
      subtitle: subtitle,
      button: _step == _count - 1 ? "Let's go" : 'Continue',
      enabled: _answered,
      busy: _busy,
      onBack: _step == 0 ? null : () => _go(_step - 1),
      onSkip: _skip,
      onNext: _next,
      child: child,
    );
  }

  Widget _birthday() {
    final c = context.c;
    final initial = _born ?? DateTime(_today.year - 25, _today.month, 1);
    return Column(children: [
      AnimatedSwitcher(
        duration: PassMotion.fast,
        child: Text(
          _born == null ? 'Scroll to your birthday' : "You're ${ageOn(_born!, _today)}",
          key: ValueKey(_born == null ? -1 : ageOn(_born!, _today)),
          style: (_born == null ? PassText.title3 : PassText.stat).copyWith(color: _born == null ? c.label3 : c.tint),
        ),
      ),
      const SizedBox(height: PassSpace.xxl),
      Container(
        height: 216,
        decoration: BoxDecoration(color: c.bgCard, borderRadius: BorderRadius.circular(PassRadii.card)),
        clipBehavior: Clip.antiAlias,
        child: CupertinoTheme(
          data: CupertinoThemeData(
              textTheme: CupertinoTextThemeData(dateTimePickerTextStyle: PassText.title3.copyWith(color: c.label))),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            dateOrder: DatePickerDateOrder.dmy,
            initialDateTime: initial,
            minimumYear: _today.year - 100,
            maximumDate: _today,
            itemExtent: 40,
            onDateTimeChanged: (d) => setState(() => _born = DateTime(d.year, d.month, d.day)),
          ),
        ),
      ),
    ]);
  }

  Widget _gender() => Column(children: [
        for (final (value, label) in const [('female', 'Female'), ('male', 'Male')])
          ChoiceCard(title: label, selected: _sex == value, onTap: () => _pick(() => _sex = value)),
      ]);

  Widget _heightPicker() {
    final c = context.c;
    final cm = _height ?? 170;
    final inches = (cm / 2.54).round();
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic, children: [
        Text('$cm', style: PassText.stat.copyWith(fontSize: 56, color: _height == null ? c.label3 : c.tint)),
        const SizedBox(width: PassSpace.xs),
        Text('cm', style: PassText.statUnit.copyWith(color: c.label2)),
      ]),
      const SizedBox(height: PassSpace.xs),
      Text('${inches ~/ 12}′ ${inches % 12}″', style: PassText.subhead.copyWith(color: c.label2)),
      const SizedBox(height: PassSpace.xxl),
      Container(
        height: 216,
        decoration: BoxDecoration(color: c.bgCard, borderRadius: BorderRadius.circular(PassRadii.card)),
        clipBehavior: Clip.antiAlias,
        child: CupertinoPicker(
          scrollController: _heightScroll,
          itemExtent: 40,
          selectionOverlay: const CupertinoPickerDefaultSelectionOverlay(),
          onSelectedItemChanged: (i) => setState(() => _height = _minHeight + i),
          children: [
            for (var h = _minHeight; h <= _maxHeight; h++)
              Center(child: Text('$h cm', style: PassText.title3.copyWith(color: c.label))),
          ],
        ),
      ),
    ]);
  }

  Widget _sportsGrid() {
    final c = context.c;
    final all = _allSports;
    if (all == null) return const Center(child: CupertinoActivityIndicator());
    return Wrap(spacing: PassSpace.m, runSpacing: PassSpace.m, children: [
      for (final s in all)
        Builder(builder: (context) {
          final id = s['id'] as int;
          final on = _sports.contains(id);
          return Pressable(
            onTap: () => setState(() => on ? _sports.remove(id) : _sports.add(id)),
            child: AnimatedContainer(
              duration: PassMotion.fast,
              padding: const EdgeInsets.symmetric(horizontal: PassSpace.lg, vertical: PassSpace.ml),
              decoration: BoxDecoration(
                color: on ? c.tint : c.bgCard,
                borderRadius: BorderRadius.circular(PassRadii.pill),
              ),
              child: Text(s['name'] as String,
                  style: PassText.headline.copyWith(color: on ? PassColors.white : c.label)),
            ),
          );
        }),
    ]);
  }

  Widget _activityList() => Column(children: [
        for (final (value, label, detail) in _activity)
          ChoiceCard(title: label, detail: detail, selected: _level == value, onTap: () => setState(() => _level = value)),
      ]);
}
