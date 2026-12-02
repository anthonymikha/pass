// Plans: add, change or delete a block-out, a time the user can't play (TEAM-15, ACC-4). Wall times in the device's zone.
import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../theme/tokens.dart';
import '../../widgets/alerts.dart';
import '../../widgets/controls.dart';
import '../../widgets/layout.dart';
import '../../widgets/loader.dart';
import '../../widgets/scaffold.dart';
import '../shared.dart';

ApiClient get _api => ApiClient.instance;

const _repeatLabels = ['Never', 'Every day', 'Work days', 'Every week', 'Every month'];
const _workDays = {0, 1, 2, 3, 4}; // Monday to Friday, as the API counts them (0 = Monday)

/// New when [id] is null, starting at [start] (a tapped hour) or the next hour.
class BlockoutScreen extends StatelessWidget {
  const BlockoutScreen({super.key, this.id, this.start});
  final int? id;
  final DateTime? start;

  @override
  Widget build(BuildContext context) => id == null
      ? _BlockoutForm(start: start ?? nextHour())
      : ApiLoader<Map<String, dynamic>>(
          back: '/sessions',
          load: () async => asMap(await _api.get('/api/me/blockouts/$id/')),
          builder: (context, b, _) => _BlockoutForm(existing: b, start: nextHour()),
        );
}

class _BlockoutForm extends StatefulWidget {
  const _BlockoutForm({this.existing, required this.start});
  final Map<String, dynamic>? existing;
  final DateTime start;

  @override
  State<_BlockoutForm> createState() => _BlockoutFormState();
}

class _BlockoutFormState extends State<_BlockoutForm> {
  late DateTime _start, _end;
  String _repeat = 'none';
  Set<int> _weekdays = {}; // weekly only

  int get _startDay => _start.weekday - 1;

  /// Work days is weekly on Monday to Friday; Every week is weekly on any other set of days.
  String get _repeatLabel => switch (_repeat) {
        'daily' => 'Every day',
        'weekly' => _weekdays.length == 5 && _weekdays.containsAll(_workDays) ? 'Work days' : 'Every week',
        'monthly' => 'Every month',
        _ => 'Never',
      };

  void _pickRepeat(String label) => setState(() {
        _repeat = switch (label) {
          'Every day' => 'daily',
          'Work days' || 'Every week' => 'weekly',
          'Every month' => 'monthly',
          _ => 'none',
        };
        _weekdays = label == 'Work days' ? {..._workDays} : {_startDay};
      });
  DateTime? _until;
  final _reason = TextEditingController();
  bool _busy = false;

  Map<String, dynamic>? get _b => widget.existing;

  @override
  void initState() {
    super.initState();
    final b = _b;
    if (b == null) {
      _start = widget.start;
      _end = _start.add(const Duration(hours: 1));
      return;
    }
    final day = DateTime.parse('${b['starts_on']}');
    DateTime time(String hms) {
      final p = hms.split(':');
      return DateTime(day.year, day.month, day.day, int.parse(p[0]), int.parse(p[1]));
    }

    _start = time('${b['start_time']}');
    _end = time('${b['end_time']}');
    _repeat = '${b['repeat']}';
    final days = (b['weekdays'] as List? ?? []).cast<int>();
    _weekdays = days.isEmpty ? {_startDay} : days.toSet();
    _until = b['repeat_until'] == null ? null : DateTime.parse('${b['repeat_until']}');
    _reason.text = '${b['reason'] ?? ''}';
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Ends after it starts, or at 00:00: the end of the day (GEN-11).
  bool get _valid => (_end.hour == 0 && _end.minute == 0) || _end.isAfter(_start);

  Future<void> _save() async {
    setState(() => _busy = true);
    final body = {
      'starts_on': ymd(_start),
      'start_time': hm(_start),
      'end_time': hm(_end),
      'repeat': _repeat,
      'repeat_until': _repeat == 'none' || _until == null ? null : ymd(_until!),
      'weekdays': _repeat == 'weekly' ? (_weekdays.toList()..sort()) : <int>[],
      'reason': _reason.text.trim(),
    };
    try {
      if (_b == null) {
        await _api.post('/api/me/blockouts/', body: body);
      } else {
        await _api.patch('/api/me/blockouts/${_b!['id']}/', body: body);
      }
      if (mounted) context.canPop() ? context.pop() : context.go('/sessions');
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e, title: 'Not saved');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final repeats = _repeat != 'none';
    final ok = await showPassAlert(context,
        title: 'Delete this block-out?',
        message: repeats ? 'Every time it repeats is freed.' : null,
        actions: const [AlertAction('Keep'), AlertAction('Delete', kind: AlertKind.destructive, value: 'go')]);
    if (ok != 'go' || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.delete('/api/me/blockouts/${_b!['id']}/');
      if (mounted) context.canPop() ? context.pop() : context.go('/sessions');
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Monday to Sunday: tap to add or take off a day; the last one stays.
  Widget _dayButtons(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(PassSpace.card, PassSpace.xs, PassSpace.card, PassSpace.ml),
      child: Row(children: [
        for (var d = 0; d < 7; d++)
          Expanded(
            child: Pressable(
              semanticLabel: '${weekdays[d]}${_weekdays.contains(d) ? ', on' : ''}',
              onTap: () => setState(() {
                if (!_weekdays.remove(d)) _weekdays.add(d);
                if (_weekdays.isEmpty) _weekdays.add(d);
              }),
              child: Center(
                child: AnimatedContainer(
                  duration: PassMotion.fast,
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration:
                      BoxDecoration(color: _weekdays.contains(d) ? c.tint : c.fill, shape: BoxShape.circle),
                  child: Text(weekdays[d].substring(0, 1),
                      style: PassText.subhead.copyWith(
                          fontWeight: PassText.semibold,
                          color: _weekdays.contains(d) ? PassColors.white : c.label)),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final repeats = _repeat != 'none';
    return PassScaffold(
      title: _b == null ? 'Block out time' : 'Block-out',
      back: '/sessions',
      children: [
        LargeTitleHeader(
            kicker: 'Plans',
            title: _b == null ? 'Block out time' : 'Block-out',
            subtitle: 'Friends see you as busy then.'),
        const SizedBox(height: PassSpace.ml),
        GroupedCard(inset: 0, children: [
          DateTimeRow(
              label: 'Starts',
              value: _start,
              // The end follows: same length, same day.
              onChanged: (v) => setState(() {
                    final length = _end.difference(_start);
                    if (_weekdays.length == 1 && _weekdays.contains(_startDay)) _weekdays = {v.weekday - 1};
                    _start = v;
                    final end = v.add(length.isNegative ? const Duration(hours: 1) : length);
                    _end = DateTime(v.year, v.month, v.day, end.hour, end.minute);
                  })),
          DateTimeRow(
              label: 'Ends',
              value: _end,
              timeOnly: true,
              onChanged: (v) =>
                  setState(() => _end = DateTime(_start.year, _start.month, _start.day, v.hour, v.minute))),
        ]),
        if (!_valid)
          FootnoteText('Ends before it starts. Pick a later time, or 00:00 for the end of the day.',
              color: PassColors.destructive),
        const SizedBox(height: PassSpace.ml),
        GroupedCard(inset: 0, children: [
          PickerRow(label: 'Repeat', options: _repeatLabels, value: _repeatLabel, onChanged: _pickRepeat),
          if (_repeat == 'weekly') _dayButtons(context),
          if (repeats)
            ListRow(
              label: 'Until',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (_until != null) ...[
                  DateCapsule(dayLabel(_until!), semanticLabel: 'Until date', onTap: () async {
                    final d = await pickDate(context, value: _until!, first: _start);
                    if (d != null) setState(() => _until = d);
                  }),
                  const SizedBox(width: PassSpace.sm),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(right: PassSpace.sm),
                    child: Text('Forever', style: PassText.body.copyWith(color: c.label2)),
                  ),
                PassSwitch(
                    value: _until != null,
                    onChanged: (on) => setState(() =>
                        _until = on ? DateTime(_start.year, _start.month + 1, _start.day) : null)),
              ]),
            ),
          FormFieldRow(label: 'Note', controller: _reason, placeholder: 'Work, travel… (optional)'),
        ]),
        PassButton(_b == null ? 'Block out' : 'Save',
            margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxl, PassSpace.gutter, 0),
            enabled: _valid,
            busy: _busy,
            onPressed: _save),
        if (_b != null)
          PassButton('Delete block-out',
              kind: PassButtonKind.fill,
              busy: _busy,
              margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.m, PassSpace.gutter, 0),
              onPressed: _delete),
      ],
    );
  }
}
