// Plans tab (FE-10): a three-day calendar of my sessions and block-outs, a coach's training requests (FE-8), a session's details with cancel,
// withdraw and decline, and the coach's confirm screen (BOOK-21, FE-4). Personal times use the device's time zone.
import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/format.dart';
import '../../theme/tokens.dart';
import '../../widgets/alerts.dart';
import '../../widgets/controls.dart';
import '../../widgets/layout.dart';
import '../../widgets/loader.dart';
import '../../widgets/scaffold.dart';
import '../../widgets/svg_icon.dart';
import '../shared.dart';

ApiClient get _api => ApiClient.instance;
int? get _meId => AppState.instance.me?.id;

const _statusLabels = {
  'requested': 'Requested',
  'confirmed': 'Confirmed',
  'cancelled': 'Cancelled',
  'completed': 'Completed',
};

Widget statusPill(BuildContext context, String status) {
  final c = context.c;
  final (fg, bg) = switch (status) {
    'confirmed' => (c.tint, c.tintBg),
    'requested' => (c.label, c.fill2),
    _ => (c.label2, c.fill),
  };
  return TagPill(_statusLabels[status] ?? status, fg: fg, bg: bg);
}

/// "Padel · Court 1, Hoops" or "Training · Padel with Kim".
String sessionTitle(Map<String, dynamic> s) {
  final sport = '${asMap(s['sport'])['name']}';
  if (s['kind'] == 'training') {
    final coach = s['coach'] as Map<String, dynamic>?;
    return coach == null || coach['id'] == _meId
        ? 'Training · $sport with ${asMap(s['booked_by'])['full_name']}'
        : 'Training · $sport with ${coach['full_name']}';
  }
  final court = s['court'] as Map<String, dynamic>?;
  return court == null ? sport : '$sport · ${court['name']}, ${asMap(court['club'])['name']}';
}

bool _isRequestToMe(Map<String, dynamic> s) =>
    s['status'] == 'requested' && (s['coach'] as Map<String, dynamic>?)?['id'] == _meId;

class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  static const _days = 3;
  static const _minHourHeight = 32.0;
  DateTime _first = _today();
  final _loader = GlobalKey<ApiLoaderState<(List<dynamic>, List<dynamic>)>>();

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime _day(int n) => DateTime(_first.year, _first.month, _first.day + n);

  Future<(List<dynamic>, List<dynamic>)> _load() async {
    final r = await Future.wait([
      _api.getAll('/api/me/sessions/', query: {'from': iso(_first), 'to': iso(_day(_days))}),
      _api.getAll('/api/me/blockouts/'),
    ]);
    return (r[0], r[1]);
  }

  @override
  Widget build(BuildContext context) {
    final coach = AppState.instance.me?.isCoach == true;
    return PassScaffold(
      title: 'Plans',
      trailing: GlassCircleButton(
        semanticLabel: 'Add',
        onTap: () => _add(context),
        child: SvgIcon(PassIcons.plus,
            color: context.c.label, viewBox: const Size(14, 14), width: 16, height: 16, stroke: 2.2),
      ),
      // The screen doesn't scroll: the calendar fills it and only its hours scroll.
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const LargeTitleHeader(kicker: 'Plans', title: "What's coming up"),
        if (coach)
          ApiLoader<List<dynamic>>(
            key: ValueKey('requests-${AppState.instance.requestCount}'),
            load: () => _api.getAll('/api/me/sessions/', query: {'status': 'requested'}),
            builder: (context, data, _) {
              final mine = asMaps(data).where(_isRequestToMe).toList();
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                CapsHeader('Training requests · ${mine.length}'),
                if (mine.isEmpty)
                  const EmptyText('No requests waiting for you.')
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160), // about two rows; the rest scroll
                    child: SingleChildScrollView(
                        child: GroupedCard(inset: 0, children: [for (final s in mine) _row(context, s)])),
                  ),
                const SizedBox(height: PassSpace.ml),
              ]);
            },
          ),
        _pager(context),
        Expanded(
          child: ApiLoader<(List<dynamic>, List<dynamic>)>(
            key: _loader,
            version: _first,
            load: _load,
            builder: (context, data, _) => _calendar(context, asMaps(data.$1), asMaps(data.$2)),
          ),
        ),
        SizedBox(height: context.isDesktop ? PassSpace.xxxl : PassSpace.contentBottom),
      ]),
    );
  }

  /// "28 Nov – 30 Nov" with arrows that move three days at a time.
  Widget _pager(BuildContext context) {
    final c = context.c;
    Widget arrow(String icon, Size box, int step, String label) => Pressable(
          semanticLabel: label,
          onTap: () => setState(() => _first = _day(step)),
          child: SizedBox(
            width: PassSpace.glassButton,
            height: PassSpace.glassButton,
            child: Center(child: SvgIcon(icon, color: c.tint, viewBox: box, width: 11, height: 18, stroke: 2.5)),
          ),
        );
    final today = _today();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PassSpace.gutter - PassSpace.sm),
      child: Row(children: [
        const SizedBox(width: PassSpace.sm),
        Expanded(
          child: Text('${dayLabel(_first).substring(4)} – ${dayLabel(_day(_days - 1)).substring(4)}',
              style: PassText.headline.copyWith(color: c.label)),
        ),
        if (_first != today) PassLink('Today', onTap: () => setState(() => _first = today)),
        arrow(PassIcons.back, const Size(12, 20), -_days, 'Previous days'),
        arrow(PassIcons.chevronRight, const Size(8, 14), _days, 'Next days'),
      ]),
    );
  }

  Widget _calendar(BuildContext context, List<Map<String, dynamic>> sessions, List<Map<String, dynamic>> blockouts) {
    final c = context.c;
    final now = DateTime.now();
    final days = [for (var n = 0; n < _days; n++) _day(n)];
    final blocks = [
      for (final d in days)
        for (final (start, end, label, id) in blockoutsOn(blockouts, d)) _Block(start, end, label, _Kind.blocked, id: id),
      for (final s in sessions)
        if (s['status'] != 'cancelled')
          _Block(
            at('${s['starts_at']}'),
            at('${s['ends_at']}'),
            sessionTitle(s),
            at('${s['ends_at']}').isBefore(now) || s['status'] == 'completed'
                ? _Kind.done
                : s['status'] == 'requested'
                    ? _Kind.pending
                    : _Kind.upcoming,
            id: s['id'] as int,
          ),
    ];
    // 07:00–22:00, stretched to fit anything earlier or later.
    var from = 7, to = 22;
    for (final b in blocks) {
      if (b.start.hour < from) from = b.start.hour;
      final endHour = b.end.day != b.start.day ? 24 : b.end.hour + (b.end.minute > 0 ? 1 : 0);
      if (endHour > to) to = endHour;
    }
    final hours = to - from;
    double hourHeight = _minHourHeight; // set by the space there is: the day fits unless that makes it too small
    double y(DateTime day, DateTime t) =>
        (t.difference(day).inMinutes / 60 - from).clamp(0, hours.toDouble()) * hourHeight;

    Widget column(DateTime day) {
      final next = DateTime(day.year, day.month, day.day + 1);
      final mine = blocks.where((b) => b.start.isBefore(next) && b.end.isAfter(day)).toList()
        ..sort((a, b) => a.kind == _Kind.blocked ? -1 : b.kind == _Kind.blocked ? 1 : 0); // sessions over block-outs
      return Expanded(
        child: Container(
          height: hours * hourHeight,
          decoration: BoxDecoration(border: Border(left: BorderSide(color: c.sep, width: PassSpace.hairline))),
          child: Stack(clipBehavior: Clip.none, children: [
            // A tap on free time offers to fill that hour.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _add(context,
                    at: DateTime(day.year, day.month, day.day, from + (d.localPosition.dy / hourHeight).floor())),
              ),
            ),
            for (var h = 1; h < to - from; h++)
              Positioned(
                  top: h * hourHeight, left: 0, right: 0, child: Container(height: PassSpace.hairline, color: c.sep)),
            for (final b in mine)
              Positioned(
                top: y(day, b.start),
                height: (y(day, b.end) - y(day, b.start)).clamp(18, double.infinity),
                left: 2,
                right: 2,
                child: _blockView(context, b),
              ),
            if (day == _today())
              Positioned(
                  top: y(day, now),
                  left: 0,
                  right: 0,
                  child: IgnorePointer(child: Container(height: 2, color: c.tint))),
          ]),
        ),
      );
    }

    final today = _today();
    List<Widget> hourLabels() => [
      for (var h = from + 1; h < to; h++)
        Positioned(
          top: (h - from) * hourHeight - 7,
          right: PassSpace.s,
          child: Text('${h.toString().padLeft(2, '0')}:00', style: PassText.caption2.copyWith(color: c.label3)),
        ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: PassSpace.gutter),
          padding: const EdgeInsets.fromLTRB(0, PassSpace.ml, PassSpace.sm, PassSpace.ml),
          decoration: BoxDecoration(color: c.bgCard, borderRadius: BorderRadius.circular(PassRadii.card)),
          child: Column(children: [
            Row(children: [
              const SizedBox(width: 44),
              for (final d in days)
                Expanded(
                  child: Column(children: [
                    Text(d == today ? 'Today' : weekdays[d.weekday - 1].substring(0, 3),
                        style: PassText.caption2
                            .copyWith(fontWeight: PassText.semibold, color: d == today ? c.tint : c.label2)),
                    Text('${d.day}', style: PassText.title3.copyWith(color: d == today ? c.tint : c.label)),
                  ]),
                ),
            ]),
            const SizedBox(height: PassSpace.sm),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                hourHeight = (box.maxHeight / hours).clamp(_minHourHeight, double.infinity);
                // Swallow the scroll so the nav bar doesn't take it for the screen's and show its title.
                return NotificationListener<ScrollNotification>(
                  onNotification: (_) => true,
                  child: SingleChildScrollView(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                          width: 44,
                          height: hours * hourHeight,
                          child: Stack(clipBehavior: Clip.none, children: hourLabels())),
                      for (final d in days) column(d),
                    ]),
                  ),
                );
              }),
            ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.ml, PassSpace.gutter, 0),
        child: Wrap(spacing: PassSpace.card, runSpacing: PassSpace.s, children: [
          for (final k in _Kind.values)
            LegendDot(
                color: k == _Kind.pending ? PassColors.systemIndigo : _colors(context, k).$1,
                label: k.label,
                border: c.gray2),
        ]),
      ),
    ]);
  }

  /// (background, text): upcoming in the brand tint, pending in indigo, done filled gray, block-outs outlined.
  (Color, Color) _colors(BuildContext context, _Kind k) {
    final c = context.c;
    return switch (k) {
      _Kind.upcoming => (c.tint, PassColors.white),
      _Kind.pending => (PassColors.systemIndigo.withValues(alpha: .18), PassColors.systemIndigo),
      _Kind.done => (c.fill2, c.label2),
      _Kind.blocked => (c.bgCard, c.label2),
    };
  }

  Widget _blockView(BuildContext context, _Block b) {
    final (bg, fg) = _colors(context, b.kind);
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: PassSpace.xs, vertical: PassSpace.xxs),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(PassRadii.tag),
        border: b.kind == _Kind.pending
            ? const Border(left: BorderSide(color: PassColors.systemIndigo, width: 3))
            : b.kind == _Kind.blocked
                ? Border.all(color: context.c.gray2)
                : null,
      ),
      child: Text('${hm(b.start)} ${b.title}',
          overflow: TextOverflow.fade,
          style: PassText.caption2.copyWith(color: fg, fontWeight: PassText.medium)),
    );
    return Pressable(
        onTap: () => context.push(b.kind == _Kind.blocked ? '/sessions/blockouts/${b.id}' : '/sessions/${b.id}'),
        child: box);
  }

  /// The add menu: block out time (at the tapped hour, if any), book a court, or train with a coach.
  Future<void> _add(BuildContext context, {DateTime? at}) async {
    final c = context.c;
    Widget option(BuildContext ctx, String title, String route) => ListRow(
          label: title,
          trailing: const Chevron(),
          onTap: () {
            Navigator.of(ctx).pop();
            route.startsWith('/book') ? context.go(route) : context.push(route);
          },
        );
    await showPassSheet<void>(
      context,
      (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(PassSpace.sm, PassSpace.xs, PassSpace.sm, PassSpace.ml),
          child: Text(
              at == null ? 'Add to your plans' : '${relativeDay(DateTime(at.year, at.month, at.day), _today())} · ${hm(at)}',
              style: PassText.headline.copyWith(color: c.label)),
        ),
        option(ctx, 'Block out time',
            '/sessions/blockouts/new${at == null ? '' : '?start=${Uri.encodeQueryComponent(iso(at))}'}'),
        option(ctx, 'Book a court', '/book?mode=courts'),
        option(ctx, 'Train with a coach', '/book?mode=coaches'),
      ]),
    );
  }

  /// A training request to me, tinted.
  Widget _row(BuildContext context, Map<String, dynamic> s) {
    final c = context.c;
    final start = at('${s['starts_at']}'), end = at('${s['ends_at']}');
    return Pressable(
      onTap: () => context.push('/sessions/${s['id']}'),
      child: Container(
        color: c.tintBg,
        padding: const EdgeInsets.symmetric(horizontal: PassSpace.card, vertical: PassSpace.ml),
        child: Row(children: [
          // Design measurement: 62px day column.
          SizedBox(
            width: 62,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dayLabel(start).split(' ').take(2).join(' '),
                  style: PassText.callout.copyWith(fontWeight: PassText.semibold, color: c.tint)),
              Text(dayLabel(start).split(' ').last, style: PassText.footnote.copyWith(color: c.label2)),
            ]),
          ),
          const SizedBox(width: PassSpace.ml),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sessionTitle(s), style: PassText.callout.copyWith(color: c.label)),
              Text('${hm(start)}–${hm(end)}', style: PassText.footnote.copyWith(color: c.label2)),
            ]),
          ),
          const SizedBox(width: PassSpace.ml),
          statusPill(context, '${s['status']}'),
        ]),
      ),
    );
  }
}

enum _Kind {
  upcoming('Upcoming'),
  pending('Pending'),
  done('Done'),
  blocked('Blocked');

  const _Kind(this.label);
  final String label;
}

class _Block {
  _Block(this.start, this.end, this.title, this.kind, {required this.id});
  final DateTime start, end;
  final String title;
  final _Kind kind;
  final int id; // a session's, or a block-out's when kind is blocked
}

/// (start, end, label, id) of each block-out occurring on [day], mirroring `Blockout.occurs_on` on the server.
/// ponytail: wall times read in the device's zone; the server uses the profile's. Same for nearly everyone.
List<(DateTime, DateTime, String, int)> blockoutsOn(List<Map<String, dynamic>> blockouts, DateTime day) {
  DateTime time(String hms, DateTime d) {
    final p = hms.split(':');
    return DateTime(d.year, d.month, d.day, int.parse(p[0]), int.parse(p[1]));
  }

  final out = <(DateTime, DateTime, String, int)>[];
  for (final b in blockouts) {
    final first = DateTime.parse('${b['starts_on']}');
    final until = b['repeat_until'] == null ? null : DateTime.parse('${b['repeat_until']}');
    if (day.isBefore(first) || (until != null && day.isAfter(until))) continue;
    final occurs = switch (b['repeat']) {
      'daily' => true,
      'weekly' => (b['weekdays'] as List? ?? []).isEmpty
          ? day.weekday == first.weekday
          : (b['weekdays'] as List).contains(day.weekday - 1), // 0 = Monday
      'monthly' => day.day == first.day,
      _ => day == first,
    };
    if (!occurs) continue;
    final endTime = '${b['end_time']}';
    final end = endTime.startsWith('00:00') ? DateTime(day.year, day.month, day.day + 1) : time(endTime, day);
    final reason = '${b['reason'] ?? ''}';
    out.add((time('${b['start_time']}', day), end, reason.isEmpty ? 'Blocked' : reason, b['id'] as int));
  }
  return out;
}

const _rentalLabels = {'requested': 'waiting for the club', 'approved': 'approved', 'declined': 'declined'};

class SessionDetailScreen extends StatefulWidget {
  const SessionDetailScreen({super.key, required this.id});
  final int id;

  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<SessionDetailScreen> {
  final _loader = GlobalKey<ApiLoaderState<Map<String, dynamic>>>();
  bool _busy = false;

  Future<void> _act(String action, String title, String message, String button) async {
    final ok = await showPassAlert(context, title: title, message: message, actions: [
      const AlertAction('Keep'),
      AlertAction(button, kind: AlertKind.destructive, value: 'go'),
    ]);
    if (ok != 'go' || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.post('/api/sessions/${widget.id}/$action/');
      await _loader.currentState?.reload();
      await AppState.instance.refresh();
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ApiLoader<Map<String, dynamic>>(
        key: _loader,
        back: '/sessions',
        load: () async => asMap(await _api.get('/api/sessions/${widget.id}/')),
        builder: (context, s, _) {
          final status = '${s['status']}';
          final court = s['court'] as Map<String, dynamic>?;
          final coach = s['coach'] as Map<String, dynamic>?;
          final booker = asMap(s['booked_by']);
          final cur = s['currency'] as String?;
          final rentals = asMaps(s['rentals']);
          final training = s['kind'] == 'training';
          final iAmCoach = coach?['id'] == _meId;
          final iAmBooker = booker['id'] == _meId;
          final hasDiscount = (double.tryParse('${s['discount_amount']}') ?? 0) > 0;
          // A request never confirmed has no currency (BOOK-20), so nothing is owed.
          final confirmedOnce = (cur ?? '').isNotEmpty;
          return PassScaffold(
            title: sessionTitle(s),
            back: '/sessions',
            children: [
              LargeTitleHeader(
                kicker: training ? 'Training' : 'Play',
                title: '${asMap(s['sport'])['name']}',
                subtitle: timeRange(at('${s['starts_at']}'), at('${s['ends_at']}')),
                trailing: statusPill(context, status),
              ),
              const SizedBox(height: PassSpace.ml),
              if (status == 'requested')
                NoticeBanner(
                    kind: NoticeKind.tint,
                    margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.ml, PassSpace.gutter, PassSpace.ml),
                    text: iAmCoach
                        ? 'Proposed time. Confirm it or another one, or decline.'
                        : 'Proposed time. The coach confirms it or another one.'),
              GroupedCard(inset: 0, children: [
                ListRow(
                    label: 'Court',
                    value: court != null
                        ? '${court['name']}, ${asMap(court['club'])['name']}'
                        : confirmedOnce
                            ? 'Coach’s own venue'
                            : 'Not set'),
                ListRow(label: 'Booker', value: '${booker['full_name']}'),
                if (coach != null) ListRow(label: 'Coach', value: '${coach['full_name']}'),
              ]),
              if (confirmedOnce) ...[
                const CapsHeader('What it costs'),
                GroupedCard(inset: 0, children: [
                  if (court != null) ListRow(label: 'Court price', value: money('${s['price']}', cur)),
                  if (hasDiscount) ListRow(label: 'Discount', value: '−${money('${s['discount_amount']}', cur)}'),
                  for (final r in rentals)
                    ListRow(
                        label: '${asMap(r['equipment'])['name']} ×${r['quantity']}',
                        value: '${money('${r['price']}', cur)} · ${_rentalLabels[r['status']] ?? r['status']}'),
                  if (training) ListRow(label: 'Coach fee', value: money('${s['coach_fee']}', cur)),
                ]),
                if (rentals.isNotEmpty) const FootnoteText('Rentables count only once the club approves them.'),
              ],
              if (status == 'requested' && iAmCoach) ...[
                PassButton('Confirm',
                    margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxl, PassSpace.gutter, 0),
                    onPressed: () => context.push('/sessions/${widget.id}/confirm')),
                PassButton('Decline',
                    kind: PassButtonKind.fill,
                    busy: _busy,
                    margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.m, PassSpace.gutter, 0),
                    onPressed: () => _act('decline', 'Decline this request?', 'The player is told.', 'Decline')),
              ],
              if (status == 'requested' && iAmBooker)
                PassButton('Withdraw request',
                    kind: PassButtonKind.fill,
                    busy: _busy,
                    margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxl, PassSpace.gutter, 0),
                    onPressed: () => _act('withdraw', 'Withdraw this request?', 'The coach is told.', 'Withdraw')),
              if (status == 'confirmed' && (iAmBooker || iAmCoach))
                PassButton('Cancel session',
                    kind: PassButtonKind.fill,
                    busy: _busy,
                    margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxl, PassSpace.gutter, 0),
                    onPressed: () => _act('cancel', 'Cancel this session?', 'The court is freed and everyone is told.', 'Cancel session')),
            ],
          );
        },
      );
}

/// BOOK-21: the coach confirms at the proposed time or another, with a fee (FE-4) and optionally a court.
class ConfirmTrainingScreen extends StatefulWidget {
  const ConfirmTrainingScreen({super.key, required this.id});
  final int id;

  @override
  State<ConfirmTrainingScreen> createState() => _ConfirmTrainingScreenState();
}

class _ConfirmTrainingScreenState extends State<ConfirmTrainingScreen> {
  final _fee = TextEditingController();
  bool _feeEdited = false;
  DateTime? _start, _end;
  bool _onCourt = false;
  final _clubQuery = TextEditingController();
  String _q = '';
  Map<String, dynamic>? _club; // search result
  Map<String, dynamic>? _court; // court detail (CLUB-31)
  SlotRun? _run;
  bool _busy = false;
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    _fee.dispose();
    _clubQuery.dispose();
    super.dispose();
  }

  /// FE-4: coach rate × hours, until the coach types a fee of their own.
  void _setTimes(DateTime start, DateTime end) {
    _start = start;
    _end = end;
    final rate = AppState.instance.me?.coachRate;
    if (!_feeEdited && end.isAfter(start)) _fee.text = coachFee(rate ?? '0', end.difference(start).inMinutes, 'USD');
  }

  Future<void> _confirm() async {
    final withCourt = _onCourt && _court != null && _run != null;
    setState(() => _busy = true);
    try {
      await _api.post('/api/sessions/${widget.id}/confirm/', body: {
        'starts_at': withCourt ? _run!.startsAt : iso(_start!),
        'ends_at': withCourt ? _run!.endsAt : iso(_end!),
        'currency': withCourt ? asMap(_court!['club'])['currency'] : 'USD',
        'coach_fee': _fee.text.trim(),
        if (withCourt) 'court': asMap(_court!['court'])['id'],
      });
      await AppState.instance.refresh();
      if (!mounted) return;
      await showPassAlert(context,
          title: 'Confirmed',
          message: 'The player is told.',
          actions: const [AlertAction('OK', kind: AlertKind.primary)]);
      if (mounted) context.go('/sessions/${widget.id}');
    } on ApiException catch (e) {
      if (!mounted) return;
      await showErrorAlert(context, e,
          title: e.code == 'slot_taken' ? 'That court time was just taken' : 'Not confirmed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ApiLoader<Map<String, dynamic>>(
        back: '/sessions/${widget.id}',
        load: () async => asMap(await _api.get('/api/sessions/${widget.id}/')),
        builder: (context, s, _) {
          if (_start == null) _setTimes(at('${s['starts_at']}'), at('${s['ends_at']}'));
          final sport = asMap(s['sport']);
          final ready = _fee.text.trim().isNotEmpty &&
              (_onCourt ? _run != null : _end!.isAfter(_start!) && _start!.isAfter(DateTime.now()));
          return PassScaffold(
            title: 'Confirm',
            back: '/sessions/${widget.id}',
            children: [
              LargeTitleHeader(kicker: 'Training request', title: 'Confirm', subtitle: sessionTitle(s)),
              PassSegmented<bool>(
                  values: const [false, true],
                  labelOf: (v) => v ? 'On a court' : 'No court',
                  selected: _onCourt,
                  onChanged: (v) => setState(() => _onCourt = v)),
              if (!_onCourt) ...[
                const CapsHeader('Time'),
                GroupedCard(inset: 0, children: [
                  DateTimeRow(
                      label: 'Starts',
                      value: _start!,
                      onChanged: (v) => setState(() => _setTimes(v, v.add(_end!.difference(_start!))))),
                  DateTimeRow(label: 'Ends', value: _end!, onChanged: (v) => setState(() => _setTimes(_start!, v))),
                ]),
                const FootnoteText('Prefilled with the player’s proposal.'),
              ] else
                ..._courtPicker(context, sport),
              const CapsHeader('Coach fee'),
              GroupedCard(inset: 0, children: [
                FormFieldRow(
                    label: 'USD',
                    controller: _fee,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() => _feeEdited = true)),
              ]),
              FootnoteText('Your coach rate × the hours: '
                  '${money(AppState.instance.me?.coachRate ?? '0', 'USD')} / hour. Change it if you like.'),
              PassButton('Confirm training',
                  margin: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxl, PassSpace.gutter, 0),
                  enabled: ready,
                  busy: _busy,
                  onPressed: _confirm),
            ],
          );
        },
      );

  /// Pick a club, one of its courts offering the session's sport, then a run of free slots.
  List<Widget> _courtPicker(BuildContext context, Map<String, dynamic> sport) {
    if (_court != null) {
      final club = asMap(_court!['club']);
      final court = asMap(_court!['court']);
      return [
        CapsHeader('${court['name']}, ${club['name']} · ${club['timezone']} time'),
        PassLink('Change court',
            padding: const EdgeInsets.fromLTRB(PassSpace.gutter, 0, PassSpace.gutter, PassSpace.sm),
            onTap: () => setState(() {
                  _court = null;
                  _run = null;
                })),
        SlotRunPicker(
            courtId: court['id'] as int,
            clubZone: '${club['timezone']}',
            currency: '${club['currency']}',
            openWeekdays: {for (final r in asMaps(_court!['rates'])) r['weekday'] as int},
            onChanged: (run) => setState(() {
                  _run = run;
                  if (run != null) _setTimes(at(run.startsAt), at(run.endsAt));
                })),
      ];
    }
    if (_club != null) {
      return [
        CapsHeader('Courts at ${_club!['name']}'),
        PassLink('Change club',
            padding: const EdgeInsets.fromLTRB(PassSpace.gutter, 0, PassSpace.gutter, PassSpace.sm),
            onTap: () => setState(() => _club = null)),
        ApiLoader<List<dynamic>>(
          key: ValueKey('courts-${_club!['id']}'),
          load: () => _api.getAll('/api/clubs/${_club!['id']}/courts/'),
          builder: (context, data, _) {
            final courts = asMaps(data)
                .where((c) => c['is_active'] == true && (c['sports'] as List).contains(sport['id']))
                .toList();
            if (courts.isEmpty) return EmptyText('No court here offers ${sport['name']}.');
            return GroupedCard(inset: 0, children: [
              for (final c in courts)
                ListRow(
                    label: '${c['name']}',
                    trailing: const Chevron(),
                    onTap: () async {
                      try {
                        final d = asMap(await _api.get('/api/courts/${c['id']}/'));
                        setState(() => _court = d);
                      } on ApiException catch (e) {
                        if (context.mounted) await showErrorAlert(context, e);
                      }
                    }),
            ]);
          },
        ),
      ];
    }
    return [
      const CapsHeader('Club'),
      PassInput(
          controller: _clubQuery,
          placeholder: 'Search clubs by name',
          textInputAction: TextInputAction.search,
          onChanged: (v) {
            _typing?.cancel();
            _typing = Timer(const Duration(milliseconds: 300), () {
              if (mounted) setState(() => _q = v.trim());
            });
          },
          onSubmitted: (v) => setState(() => _q = v.trim())),
      const SizedBox(height: PassSpace.ml),
      ApiLoader<List<dynamic>>(
        version: _q,
        load: () => _api.getAll('/api/clubs/', query: {'sport': '${sport['id']}', if (_q.isNotEmpty) 'q': _q}),
        builder: (context, data, _) {
          final clubs = asMaps(data);
          if (clubs.isEmpty) return EmptyText('No clubs with ${sport['name']} found.');
          return GroupedCard(inset: 0, children: [
            for (final cl in clubs)
              ListRow(label: '${cl['name']}', trailing: const Chevron(), onTap: () => setState(() => _club = cl)),
          ]);
        },
      ),
    ];
  }
}
