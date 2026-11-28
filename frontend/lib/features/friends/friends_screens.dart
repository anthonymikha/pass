// Friends tab, the app's home since the social pivot (2026-11-28), after Bump: who is free and when, what friends are
// playing this week, bump a friend (a one-tap "want to play?" in your direct chat), friend requests, and chats.
// Times use the device's time zone. Free times: AVL-26 (both of you free); friends' plans: FRD-1.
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

ApiClient get _api => ApiClient.instance;
const _green = PassColors.systemGreen;

// ---- free time ----

typedef Window = (DateTime, DateTime);

/// The playable parts (07:00–23:00, device time) of free intervals from the API, at least an hour long.
List<Window> playable(List<dynamic> intervals) {
  final out = <Window>[];
  for (final i in intervals.cast<Map<String, dynamic>>()) {
    final s = at(i['starts_at'] as String), e = at(i['ends_at'] as String);
    for (var day = DateTime(s.year, s.month, s.day); day.isBefore(e); day = DateTime(day.year, day.month, day.day + 1)) {
      final open = DateTime(day.year, day.month, day.day, 7), close = DateTime(day.year, day.month, day.day, 23);
      final a = s.isAfter(open) ? s : open, b = e.isBefore(close) ? e : close;
      if (b.difference(a).inMinutes >= 60) out.add((a, b));
    }
  }
  return out;
}

/// When you are both free in the next 7 days (AVL-26).
Future<List<Window>> freeTogether(int friendId) async {
  final now = DateTime.now();
  final data = await _api.get('/api/friends/$friendId/availability/',
      query: {'from': iso(now), 'to': iso(now.add(const Duration(days: 7))), 'min_minutes': '60'});
  return playable(data as List);
}

String _when(DateTime t) {
  final today = DateTime.now();
  final day = DateTime(t.year, t.month, t.day);
  if (day == DateTime(today.year, today.month, today.day)) return 'today';
  if (day == DateTime(today.year, today.month, today.day + 1)) return 'tomorrow';
  return weekdays[t.weekday - 1].substring(0, 3);
}

/// "Free now · till 20:20", "Free today 18:00", "Free Tue 09:00", or "Busy this week".
String freeLabel(List<Window>? w) {
  if (w == null) return ' ';
  if (w.isEmpty) return 'Busy this week';
  final (a, b) = w.first;
  if (!a.isAfter(DateTime.now())) return 'Free now · till ${hm(b)}';
  return 'Free ${_when(a)} ${hm(a)}';
}

bool freeNow(List<Window>? w) => w != null && w.isNotEmpty && !w.first.$1.isAfter(DateTime.now());

String _first(String name) => name.trim().split(' ').first;

// ---- bump ----

/// Bump: a one-tap message in your direct chat with a friend (CHAT-2 opens it if needed).
Future<int> openDirect(int userId) async =>
    ((await _api.post('/api/chats/direct/', body: {'user': userId})) as Map<String, dynamic>)['id'] as int;

Future<void> bump(int userId, String text) async {
  final chat = await openDirect(userId);
  await _api.post('/api/chats/$chat/messages/', body: {'body': text});
}

/// Bolt pill that sends a bump, springs, and reads "Bumped" once sent.
class BumpButton extends StatefulWidget {
  const BumpButton({super.key, required this.userId, required this.text, this.label = 'Bump', this.big = false});
  final int userId;
  final String text, label;
  final bool big;

  @override
  State<BumpButton> createState() => _BumpButtonState();
}

class _BumpButtonState extends State<BumpButton> {
  bool _busy = false, _done = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      await bump(widget.userId, widget.text);
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e, title: 'Not sent');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final h = widget.big ? 50.0 : 34.0;
    return Pressable(
      onTap: _busy || _done ? null : _go,
      semanticLabel: _done ? 'Bumped' : widget.label,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(_done),
        tween: Tween(begin: _done ? .7 : 1, end: 1),
        duration: PassMotion.bouncy.duration,
        curve: PassMotion.bouncy,
        builder: (context, s, child) => Transform.scale(scale: s, child: child),
        child: AnimatedContainer(
          duration: PassMotion.normal,
          height: h,
          padding: EdgeInsets.symmetric(horizontal: widget.big ? PassSpace.xl : PassSpace.ml),
          decoration: BoxDecoration(
            gradient: _done ? null : const LinearGradient(colors: [Color(0xFFFF5A36), Color(0xFFFF2D6F)]),
            color: _done ? c.fill : null,
            borderRadius: BorderRadius.circular(PassRadii.pill),
            boxShadow: _done ? null : const [BoxShadow(color: Color(0x40FF3B50), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (_busy)
              const CupertinoActivityIndicator(color: PassColors.white, radius: 8)
            else ...[
              _done
                  ? SvgIcon(PassIcons.check, color: c.label2, viewBox: const Size(18, 14), width: 13, height: 10, stroke: 2.6)
                  : SvgIcon(PassIcons.bolt, color: PassColors.white, width: widget.big ? 20 : 16, height: widget.big ? 20 : 16),
              const SizedBox(width: PassSpace.xs + 1),
              Text(_done ? 'Bumped' : widget.label,
                  style: (widget.big ? PassText.headline : PassText.subhead)
                      .copyWith(fontWeight: FontWeight.w700, color: _done ? c.label2 : PassColors.white)),
            ],
          ]),
        ),
      ),
    );
  }
}

// ---- Friends (home) ----

class FriendsScreen extends StatelessWidget {
  const FriendsScreen({super.key});

  static Future<Map<String, dynamic>> _load() async {
    final r = await Future.wait([
      _api.getAll('/api/friends/'),
      _api.getAll('/api/friends/incoming/'),
      _api.get('/api/friends/plans/'),
      _api.getAll('/api/chats/'),
    ]);
    return {'friends': r[0], 'incoming': r[1], 'plans': r[2], 'chats': r[3]};
  }

  @override
  Widget build(BuildContext context) => ApiLoader<Map<String, dynamic>>(
        load: _load,
        builder: (context, d, reload) => _FriendsBody(data: d, reload: reload),
      );
}

class _FriendsBody extends StatefulWidget {
  const _FriendsBody({required this.data, required this.reload});
  final Map<String, dynamic> data;
  final Future<void> Function() reload;

  @override
  State<_FriendsBody> createState() => _FriendsBodyState();
}

class _FriendsBodyState extends State<_FriendsBody> {
  final Map<int, List<Window>> _windows = {};
  bool _showAllPlans = false;

  List<Map<String, dynamic>> get _friends => (widget.data['friends'] as List).cast<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    _loadFree();
  }

  @override
  void didUpdateWidget(covariant _FriendsBody old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _loadFree();
  }

  // ponytail: one availability call per friend (first 40); a batch endpoint when friend lists get long
  void _loadFree() {
    for (final f in _friends.take(40)) {
      final id = f['id'] as int;
      freeTogether(id).then((w) {
        if (mounted) setState(() => _windows[id] = w);
      }, onError: (_) {});
    }
  }

  Future<void> _answer(Map<String, dynamic> p, bool accept) async {
    try {
      accept
          ? await _api.post('/api/friends/${p['id']}/accept/')
          : await _api.delete('/api/friends/${p['id']}/');
      await widget.reload();
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final friends = _friends;
    final incoming = (widget.data['incoming'] as List).cast<Map<String, dynamic>>();
    final plans = (widget.data['plans'] as List).cast<Map<String, dynamic>>();
    final unread = (widget.data['chats'] as List).fold<int>(0, (n, ch) => n + ((ch as Map)['unread_count'] as int? ?? 0));
    final now = DateTime.now();

    // Free soonest first: free now, then today, then later; unknown or busy at the end.
    final byFree = [...friends]..sort((a, b) {
        final wa = _windows[a['id']], wb = _windows[b['id']];
        final ta = wa == null || wa.isEmpty ? null : wa.first.$1, tb = wb == null || wb.isEmpty ? null : wb.first.$1;
        if (ta == null || tb == null) return ta == null ? (tb == null ? 0 : 1) : -1;
        return ta.compareTo(tb);
      });
    final freeSoon = byFree
        .where((f) => _windows[f['id']]?.isNotEmpty == true && _windows[f['id']]!.first.$1.difference(now).inHours < 24)
        .toList();
    final nowCount = friends.where((f) => freeNow(_windows[f['id']])).length;
    final shownPlans = _showAllPlans ? plans : plans.take(4).toList();

    return PassScaffold(
      title: 'Friends',
      onRefresh: widget.reload,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        _NavIcon(
          icon: PassIcons.chat,
          label: 'Chats',
          badge: unread,
          onTap: () => context.push('/friends/chats').then((_) => widget.reload()),
        ),
        const SizedBox(width: PassSpace.sm),
        _NavIcon(
          icon: PassIcons.personAdd,
          label: 'Add friends',
          onTap: () => context.push('/friends/add').then((_) => widget.reload()),
        ),
      ]),
      children: [
        LargeTitleHeader(
          kicker: weekdays[now.weekday - 1],
          title: "Who's free?",
          subtitle: friends.isEmpty
              ? null
              : nowCount > 0
                  ? '$nowCount ${nowCount == 1 ? 'friend is' : 'friends are'} free right now'
                  : '${friends.length} friends',
        ),
        if (friends.isEmpty && incoming.isEmpty) _EmptyFriends(onAdd: () => context.push('/friends/add')),
        if (freeSoon.isNotEmpty) ...[
          const SizedBox(height: PassSpace.lg),
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: PassSpace.gutter),
              itemCount: freeSoon.length,
              separatorBuilder: (_, _) => const SizedBox(width: PassSpace.ml),
              itemBuilder: (context, i) => _FreeBubble(friend: freeSoon[i], free: _windows[freeSoon[i]['id']]!),
            ),
          ),
        ],
        if (incoming.isNotEmpty) ...[
          const SectionHeader('Requests'),
          GroupedCard(inset: 0, children: [
            for (final p in incoming)
              _PersonRow(
                person: p,
                subtitle: 'Wants to be friends',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  _CircleIcon(
                      icon: PassIcons.close, label: 'Decline', onTap: () => _answer(p, false), fg: c.label2, bg: c.fill),
                  const SizedBox(width: PassSpace.sm),
                  _CircleIcon(
                      icon: PassIcons.check, label: 'Accept', onTap: () => _answer(p, true), fg: PassColors.white, bg: c.tint),
                ]),
              ),
          ]),
        ],
        if (plans.isNotEmpty) ...[
          SectionHeader('Playing this week',
              trailing: plans.length > 4
                  ? PassLink(_showAllPlans ? 'Less' : 'All ${plans.length}',
                      style: PassText.subhead, onTap: () => setState(() => _showAllPlans = !_showAllPlans))
                  : null),
          for (final p in shownPlans) _PlanCard(plan: p),
        ],
        if (friends.isNotEmpty) ...[
          SectionHeader('Your friends', trailing: Text('${friends.length}', style: PassText.subhead.copyWith(color: c.label2))),
          GroupedCard(inset: 0, children: [
            for (final f in byFree)
              _PersonRow(
                person: f,
                subtitle: freeLabel(_windows[f['id']]),
                subtitleColor: freeNow(_windows[f['id']]) ? _green : null,
                dot: freeNow(_windows[f['id']]) ? _green : null,
                onTap: () => context.push('/friends/${f['id']}', extra: f),
                trailing: BumpButton(userId: f['id'] as int, text: 'Bump! Want to play?'),
              ),
          ]),
        ],
      ],
    );
  }
}

class _NavIcon extends StatelessWidget {
  const _NavIcon({required this.icon, required this.label, required this.onTap, this.badge = 0});
  final String icon, label;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Stack(clipBehavior: Clip.none, children: [
      GlassCircleButton(semanticLabel: label, onTap: onTap, child: SvgIcon(icon, color: c.label, width: 22, height: 22)),
      if (badge > 0)
        Positioned(
          top: -3,
          right: -3,
          child: Container(
            constraints: const BoxConstraints(minWidth: 20),
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c.tint, borderRadius: BorderRadius.circular(PassRadii.pill), border: Border.all(color: c.bgGrouped, width: 2)),
            child: Text('$badge', style: PassText.caption2.copyWith(color: PassColors.white, fontWeight: PassText.bold)),
          ),
        ),
    ]);
  }
}

/// A friend free in the next 24 hours: big face with a glowing ring, first name, when.
class _FreeBubble extends StatelessWidget {
  const _FreeBubble({required this.friend, required this.free});
  final Map<String, dynamic> friend;
  final List<Window> free;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = freeNow(free);
    final name = friend['full_name'] as String? ?? '';
    final (a, b) = free.first;
    return Pressable(
      onTap: () => context.push('/friends/${friend['id']}', extra: friend),
      semanticLabel: '$name, ${freeLabel(free)}',
      child: SizedBox(
        width: 84,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: now ? const LinearGradient(colors: [Color(0xFF34C759), Color(0xFF30D5C8)]) : null,
              color: now ? null : c.fill2,
            ),
            child: Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.bgGrouped),
              child: FaceAvatar(name: name, size: 66),
            ),
          ),
          const SizedBox(height: PassSpace.s),
          Text(_first(name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: PassText.footnote.copyWith(fontWeight: PassText.semibold, color: c.label)),
          Text(now ? 'till ${hm(b)}' : '${_when(a)} ${hm(a)}',
              maxLines: 1,
              style: PassText.caption2.copyWith(color: now ? _green : c.label2, fontWeight: PassText.medium)),
        ]),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow(
      {required this.person, required this.subtitle, this.trailing, this.onTap, this.dot, this.subtitleColor});
  final Map<String, dynamic> person;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? dot, subtitleColor;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final name = person['full_name'] as String? ?? '';
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: PassSpace.card, vertical: PassSpace.m),
      child: Row(children: [
        FaceAvatar(name: name, size: 46, dot: dot),
        const SizedBox(width: PassSpace.ml),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: PassText.headline.copyWith(color: c.label)),
              ),
              if (person['is_coach'] == true) ...[
                const SizedBox(width: PassSpace.s),
                SmallChip('Coach', fg: PassColors.systemIndigo, bg: PassColors.systemIndigo.withValues(alpha: .12)),
              ],
            ]),
            const SizedBox(height: 1),
            Text(subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PassText.footnote.copyWith(color: subtitleColor ?? c.label2, fontWeight: PassText.medium)),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: PassSpace.sm), trailing!],
      ]),
    );
    return onTap == null ? row : Pressable(onTap: onTap, child: row);
  }
}

/// 36px round icon button (accept / decline a friend request).
class _CircleIcon extends StatelessWidget {
  const _CircleIcon({required this.icon, required this.label, required this.onTap, required this.fg, required this.bg});
  final String icon, label;
  final VoidCallback onTap;
  final Color fg, bg;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: icon == PassIcons.check
              ? SvgIcon(icon, color: fg, viewBox: const Size(18, 14), width: 16, height: 12, stroke: 2.6)
              : SvgIcon(icon, color: fg, viewBox: const Size(14, 14), width: 12, height: 12, stroke: 2.4),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, {required this.onTap, this.filled = false});
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: PassSpace.l),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: filled ? c.tint : c.fill, borderRadius: BorderRadius.circular(PassRadii.pill)),
        child: Text(label,
            style: PassText.subhead.copyWith(fontWeight: FontWeight.w700, color: filled ? PassColors.white : c.label)),
      ),
    );
  }
}

/// Sport colours for plan cards.
(Color, Color) sportColors(String sport) => switch (sport.toLowerCase()) {
      'tennis' => (const Color(0xFF7ED957), const Color(0xFF12B5A5)),
      'padel' => (const Color(0xFF3FC8E4), const Color(0xFF4E7BF2)),
      'pickleball' => (const Color(0xFFFFCB3D), const Color(0xFFFF8A00)),
      'squash' => (const Color(0xFFB36BE0), const Color(0xFF5B5BF0)),
      'badminton' => (const Color(0xFF30D5C8), const Color(0xFF0A84FF)),
      'basketball' => (const Color(0xFFFF8A5B), const Color(0xFFEC3013)),
      'volleyball' => (const Color(0xFFFFD60A), const Color(0xFFFF9F0A)),
      _ => (const Color(0xFF4CC26B), const Color(0xFF248A3D)),
    };

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});
  final Map<String, dynamic> plan;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final sport = plan['sport'] as String? ?? '';
    final friends = (plan['friends'] as List).cast<Map<String, dynamic>>();
    final start = at(plan['starts_at'] as String), end = at(plan['ends_at'] as String);
    final names = friends.map((f) => _first(f['full_name'] as String? ?? '')).toList();
    final who = names.length <= 2 ? names.join(' & ') : '${names.take(2).join(', ')} +${names.length - 2}';
    final club = (plan['club'] as Map?)?['name'] as String?;
    final (g1, g2) = sportColors(sport);
    final withMe = plan['with_me'] == true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(PassSpace.gutter, 0, PassSpace.gutter, PassSpace.ml),
      child: Container(
        decoration: BoxDecoration(color: c.bgCard, borderRadius: BorderRadius.circular(PassRadii.card)),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
            // A soft glow of the sport's colour in the corner.
            Positioned(
              right: -40,
              top: -40,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [g2.withValues(alpha: .28), g1.withValues(alpha: 0)]),
                ),
              ),
            ),
            Padding(
                padding: const EdgeInsets.all(PassSpace.card),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    FaceStack(people: friends, size: 26),
                    const SizedBox(width: PassSpace.sm),
                    Expanded(
                      child: Text(who,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PassText.subhead.copyWith(fontWeight: PassText.semibold, color: c.label)),
                    ),
                    const SizedBox(width: PassSpace.sm),
                    withMe
                        ? Pressable(
                            onTap: () => context.go('/sessions/${plan['id']}'),
                            child: SmallChip("You're in", fg: _green, bg: _green.withValues(alpha: .14)),
                          )
                        : BumpButton(
                            userId: friends.first['id'] as int,
                            label: 'Ask to join',
                            text: 'Saw you\'re playing ${sport.toLowerCase()} ${_when(start)} at ${hm(start)}'
                                '${club == null ? '' : ' at $club'}. Room for one more?',
                          ),
                  ]),
                  const SizedBox(height: PassSpace.ml),
                  Row(children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [g1, g2])),
                    ),
                    const SizedBox(width: PassSpace.sm),
                    Text(sport, style: PassText.title2.copyWith(color: c.label, letterSpacing: -.4, height: 1.1)),
                  ]),
                  const SizedBox(height: 3),
                  Text(
                      '${_when(start)[0].toUpperCase()}${_when(start).substring(1)} ${hm(start)}–${hm(end)}'
                      '${club == null ? '' : ' · $club'}',
                      style: PassText.footnote.copyWith(color: c.label2)),
                ]),
            ),
          ]),
      ),
    );
  }
}

class _EmptyFriends extends StatelessWidget {
  const _EmptyFriends({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxxl, PassSpace.gutter, 0),
      child: Column(children: [
        SizedBox(
          height: 96,
          width: 180,
          child: Stack(children: [
            for (final (i, x) in [(0, 0.0), (1, 52.0), (2, 104.0)])
              Positioned(left: x, top: i == 1 ? 0 : 18, child: FaceAvatar(name: ['Amira Bell', 'Paul Sato', 'Yara Omar'][i], size: 72, ring: 3)),
          ]),
        ),
        const SizedBox(height: PassSpace.lg),
        Text('Better with friends', style: PassText.title2.copyWith(color: c.label)),
        const SizedBox(height: PassSpace.xs),
        Text('Add the people you play with to see when you are both free, and what they are playing.',
            textAlign: TextAlign.center, style: PassText.subhead.copyWith(color: c.label2)),
        PassButton('Add friends', onPressed: onAdd, margin: const EdgeInsets.only(top: PassSpace.lg)),
      ]),
    );
  }
}

// ---- A friend ----

class FriendScreen extends StatelessWidget {
  const FriendScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context) => ApiLoader<(Map<String, dynamic>, List<Window>)>(
        back: '/friends',
        load: () async {
          final r = await Future.wait([_api.get('/api/users/$id/'), freeTogether(id)]);
          return (r[0] as Map<String, dynamic>, r[1] as List<Window>);
        },
        builder: (context, d, reload) => _FriendBody(person: d.$1, free: d.$2),
      );
}

class _FriendBody extends StatelessWidget {
  const _FriendBody({required this.person, required this.free});
  final Map<String, dynamic> person;
  final List<Window> free;

  Future<void> _unfriend(BuildContext context) async {
    final name = person['full_name'] as String? ?? '';
    final ok = await showPassAlert(context,
        title: 'Remove $name?',
        message: 'You will stop seeing each other\'s free time and plans.',
        actions: const [AlertAction('Cancel'), AlertAction('Remove', kind: AlertKind.destructive)]);
    if (ok != 'Remove' || !context.mounted) return;
    try {
      await _api.delete('/api/friends/${person['id']}/');
      if (context.mounted) context.canPop() ? context.pop() : context.go('/friends');
    } on ApiException catch (e) {
      if (context.mounted) await showErrorAlert(context, e);
    }
  }

  Future<void> _message(BuildContext context) async {
    try {
      final chat = await openDirect(person['id'] as int);
      if (context.mounted) context.push('/friends/chats/$chat');
    } on ApiException catch (e) {
      if (context.mounted) await showErrorAlert(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final id = person['id'] as int;
    final name = person['full_name'] as String? ?? '';
    final byDay = <DateTime, List<Window>>{};
    for (final w in free) {
      byDay.putIfAbsent(DateTime(w.$1.year, w.$1.month, w.$1.day), () => []).add(w);
    }
    final today = DateTime.now();
    final g = faceGradient(nameSeed(name));
    return PassScaffold(
      title: name,
      back: '/friends',
      children: [
        // Hero: their gradient, washed out behind the face.
        Container(
          margin: const EdgeInsets.fromLTRB(PassSpace.gutter, 0, PassSpace.gutter, 0),
          padding: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxl, PassSpace.gutter, PassSpace.xl),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PassRadii.hero),
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [for (final x in g.colors) x.withValues(alpha: c.brightness == Brightness.dark ? .32 : .2)]),
          ),
          child: Column(children: [
            FaceAvatar(name: name, size: 104, ring: 4, dot: freeNow(free) ? _green : null),
            const SizedBox(height: PassSpace.ml),
            Text(name, textAlign: TextAlign.center, style: PassText.title1.copyWith(color: c.label)),
            const SizedBox(height: PassSpace.xs),
            Text(person['is_coach'] == true ? 'Coach · ${freeLabel(free)}' : freeLabel(free),
                style: PassText.subhead.copyWith(color: freeNow(free) ? _green : c.label2, fontWeight: PassText.medium)),
            const SizedBox(height: PassSpace.lg),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              BumpButton(userId: id, text: 'Bump! Want to play?', big: true),
              const SizedBox(width: PassSpace.sm),
              _RoundAction(icon: PassIcons.chat, label: 'Message', onTap: () => _message(context)),
              const SizedBox(width: PassSpace.sm),
              _RoundAction(icon: PassIcons.play, label: 'Book', onTap: () => context.go('/book')),
            ]),
          ]),
        ),
        SectionHeader('You\'re both free'),
        if (byDay.isEmpty)
          const FootnoteText('No time you are both free in the next 7 days. Send a bump anyway.',
              padding: EdgeInsets.fromLTRB(PassSpace.gutter, 0, PassSpace.gutter, 0))
        else
          GroupedCard(inset: 0, children: [
            for (final e in byDay.entries)
              Padding(
                padding: const EdgeInsets.fromLTRB(PassSpace.card, PassSpace.ml, PassSpace.card, PassSpace.ml),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 64,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.key == DateTime(today.year, today.month, today.day) ? 'Today' : weekdays[e.key.weekday - 1].substring(0, 3),
                          style: PassText.headline.copyWith(color: c.label)),
                      Text('${e.key.day} ${dayLabel(e.key).split(' ').last}', style: PassText.caption.copyWith(color: c.label2)),
                    ]),
                  ),
                  Expanded(
                    child: Wrap(spacing: PassSpace.s, runSpacing: PassSpace.s, children: [
                      for (final (a, b) in e.value)
                        Pressable(
                          onTap: () => context.go('/book'),
                          semanticLabel: 'Book ${hm(a)} to ${hm(b)}',
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: PassSpace.ml, vertical: 7),
                            decoration: BoxDecoration(
                                color: _green.withValues(alpha: .13), borderRadius: BorderRadius.circular(PassRadii.pill)),
                            child: Text('${hm(a)}–${hm(b)}',
                                style: PassText.subhead.copyWith(color: c.brightness == Brightness.dark ? _green : const Color(0xFF1E8E3E), fontWeight: PassText.semibold)),
                          ),
                        ),
                    ]),
                  ),
                ]),
              ),
          ]),
        const FootnoteText('Times you are both free between 07:00 and 23:00. Tap one to find a court.'),
        const SizedBox(height: PassSpace.xxxl),
        Center(
          child: PassLink('Remove friend',
              color: PassColors.destructive, style: PassText.subhead, padding: const EdgeInsets.all(PassSpace.l), onTap: () => _unfriend(context)),
        ),
      ],
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.onTap});
  final String icon, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        width: 50,
        height: 50,
        child: Glass(child: Center(child: SvgIcon(icon, color: c.label, width: 22, height: 22, evenOdd: true))),
      ),
    );
  }
}

// ---- Add friends ----

class AddFriendsScreen extends StatefulWidget {
  const AddFriendsScreen({super.key});

  @override
  State<AddFriendsScreen> createState() => _AddFriendsScreenState();
}

class _AddFriendsScreenState extends State<AddFriendsScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = const [];
  List<Map<String, dynamic>> _sent = const [];
  Set<int> _friends = const {};
  final Set<int> _asked = {};

  @override
  void initState() {
    super.initState();
    _loadSent();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _loadSent() async {
    final r = await Future.wait([_api.getAll('/api/friends/outgoing/'), _api.getAll('/api/friends/')]);
    if (!mounted) return;
    setState(() {
      _sent = r[0].cast<Map<String, dynamic>>();
      _friends = {for (final f in r[1]) (f as Map)['id'] as int};
    });
  }

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (q.trim().length < 2) return setState(() => _results = const []);
      final r = await _api.getAll('/api/users/', query: {'q': q.trim()});
      if (mounted && _q.text == q) setState(() => _results = r.cast<Map<String, dynamic>>());
    });
  }

  Future<void> _add(int id) async {
    try {
      await _api.post('/api/friends/', body: {'user': id});
      setState(() => _asked.add(id));
      await _loadSent();
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e, title: 'Not sent');
    }
  }

  Future<void> _cancel(int id) async {
    try {
      await _api.delete('/api/friends/$id/');
      setState(() => _asked.remove(id));
      await _loadSent();
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final me = AppState.instance.me?.id;
    final sentIds = {for (final s in _sent) s['id'] as int, ..._asked};
    return PassScaffold(
      title: 'Add friends',
      back: '/friends',
      children: [
        const LargeTitleHeader(title: 'Add friends', subtitle: 'Find the people you play with.'),
        const SizedBox(height: PassSpace.l),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PassSpace.gutter),
          child: CupertinoTextField(
            controller: _q,
            placeholder: 'Search by name',
            onChanged: _search,
            autofocus: true,
            prefix: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: SvgIcon(PassIcons.search, color: c.label2, width: 18, height: 18, stroke: 2.2),
            ),
            padding: const EdgeInsets.fromLTRB(PassSpace.sm, 11, 14, 11),
            decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(PassRadii.chip)),
            style: PassText.body.copyWith(color: c.label),
            placeholderStyle: PassText.body.copyWith(color: c.label3),
            cursorColor: c.tint,
          ),
        ),
        if (_results.isNotEmpty) ...[
          const CapsHeader('People'),
          GroupedCard(inset: 0, children: [
            for (final p in _results.where((p) => p['id'] != me))
              _PersonRow(
                person: p,
                subtitle: p['is_coach'] == true ? 'Coach' : 'Player',
                trailing: _friends.contains(p['id'])
                    ? SmallChip('Friends', fg: _green, bg: _green.withValues(alpha: .14))
                    : sentIds.contains(p['id'])
                        ? _Pill('Requested', onTap: () => _cancel(p['id'] as int))
                        : _Pill('Add', filled: true, onTap: () => _add(p['id'] as int)),
              ),
          ]),
        ] else if (_q.text.trim().length >= 2)
          const FootnoteText('No one found by that name.'),
        if (_sent.isNotEmpty) ...[
          const CapsHeader('Requests you sent'),
          GroupedCard(inset: 0, children: [
            for (final p in _sent)
              _PersonRow(person: p, subtitle: 'Waiting', trailing: _Pill('Cancel', onTap: () => _cancel(p['id'] as int))),
          ]),
        ],
      ],
    );
  }
}

// ---- Chats ----

String _ago(String isoTime) {
  final t = at(isoTime), now = DateTime.now();
  final d = now.difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24 && t.day == now.day) return hm(t);
  if (d.inDays < 7) return weekdays[t.weekday - 1].substring(0, 3);
  return '${t.day}/${t.month}';
}

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) => ApiLoader<List<dynamic>>(
        back: '/friends',
        load: () => _api.getAll('/api/chats/'),
        builder: (context, chats, reload) {
          final c = context.c;
          // With messages first, newest first; then the rest.
          final list = chats.cast<Map<String, dynamic>>().toList()
            ..sort((a, b) {
              final ta = (a['last_message'] as Map?)?['created_at'] as String?;
              final tb = (b['last_message'] as Map?)?['created_at'] as String?;
              if (ta == null || tb == null) return ta == null ? (tb == null ? 0 : 1) : -1;
              return tb.compareTo(ta);
            });
          return PassScaffold(
            title: 'Chats',
            back: '/friends',
            onRefresh: reload,
            children: [
              const LargeTitleHeader(title: 'Chats'),
              const SizedBox(height: PassSpace.l),
              if (list.isEmpty) const EmptyText('No chats yet. Bump a friend to start one.'),
              if (list.isNotEmpty)
                GroupedCard(inset: 0, children: [
                  for (final ch in list)
                    Pressable(
                      onTap: () => context.push('/friends/chats/${ch['id']}').then((_) => reload()),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: PassSpace.card, vertical: PassSpace.m),
                        child: Row(children: [
                          _ChatFace(chat: ch),
                          const SizedBox(width: PassSpace.ml),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(
                                  child: Text(ch['title'] as String? ?? '',
                                      maxLines: 1, overflow: TextOverflow.ellipsis, style: PassText.headline.copyWith(color: c.label)),
                                ),
                                if (ch['last_message'] case final Map<String, dynamic> m)
                                  Text(_ago(m['created_at'] as String), style: PassText.footnote.copyWith(color: c.label2)),
                              ]),
                              const SizedBox(height: 2),
                              Row(children: [
                                Expanded(
                                  child: Text(_preview(ch),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: PassText.subhead.copyWith(
                                          color: (ch['unread_count'] as int? ?? 0) > 0 ? c.label : c.label2,
                                          fontWeight: (ch['unread_count'] as int? ?? 0) > 0 ? PassText.semibold : PassText.regular)),
                                ),
                                if ((ch['unread_count'] as int? ?? 0) > 0) ...[
                                  const SizedBox(width: PassSpace.sm),
                                  Container(width: 10, height: 10, decoration: BoxDecoration(color: c.tint, shape: BoxShape.circle)),
                                ],
                              ]),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                ]),
            ],
          );
        },
      );

  static String _preview(Map<String, dynamic> ch) {
    final m = ch['last_message'] as Map<String, dynamic>?;
    if (m == null) return ch['type'] == 'group' ? 'Group chat · say hi' : 'No messages yet';
    final mine = (m['sender'] as Map?)?['id'] == AppState.instance.me?.id;
    final body = (m['body'] as String? ?? '').isEmpty ? 'Shared a session' : m['body'] as String;
    return mine ? 'You: $body' : body;
  }
}

class _ChatFace extends StatelessWidget {
  const _ChatFace({required this.chat});
  final Map<String, dynamic> chat;

  @override
  Widget build(BuildContext context) {
    final title = chat['title'] as String? ?? '';
    if (chat['type'] == 'direct') return FaceAvatar(name: title, size: 50);
    return Container(
      width: 50,
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(gradient: faceGradient(chat['id'] as int), borderRadius: BorderRadius.circular(16)),
      child: SvgIcon(chat['type'] == 'group' ? PassIcons.team : PassIcons.home, color: PassColors.white, width: 26, height: 26),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.id});
  final int id;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  Map<String, dynamic>? _chat;
  List<Map<String, dynamic>> _messages = [];
  Object? _error;
  Timer? _poll;
  final _text = TextEditingController();
  bool _sending = false;

  int get _lastId => _messages.isEmpty ? 0 : _messages.last['id'] as int;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        _api.get('/api/chats/${widget.id}/', fresh: true),
        _api.get('/api/chats/${widget.id}/messages/', query: {'before': '2147483647', 'limit': '100'}, fresh: true),
      ]);
      if (!mounted) return;
      setState(() {
        _chat = r[0] as Map<String, dynamic>;
        _messages = (r[1] as List).cast<Map<String, dynamic>>().reversed.toList();
        _error = null;
      });
      unawaited(_api.post('/api/chats/${widget.id}/read/').catchError((_) => null));
      // ponytail: polls every 4 s while open; push (NOTE-20) when the app has it
      _poll ??= Timer.periodic(const Duration(seconds: 4), (_) => _fetchNew());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _fetchNew() async {
    try {
      final r = await _api.get('/api/chats/${widget.id}/messages/', query: {'after': '$_lastId'}, fresh: true) as List;
      if (r.isNotEmpty && mounted) {
        setState(() => _messages = [..._messages, ...r.cast<Map<String, dynamic>>()]);
        unawaited(_api.post('/api/chats/${widget.id}/read/').catchError((_) => null));
      }
    } on ApiException {
      // Try again on the next tick.
    }
  }

  Future<void> _send([String? preset]) async {
    final body = (preset ?? _text.text).trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final m = await _api.post('/api/chats/${widget.id}/messages/', body: {'body': body}) as Map<String, dynamic>;
      if (preset == null) _text.clear();
      if (mounted && !_messages.any((x) => x['id'] == m['id'])) setState(() => _messages = [..._messages, m]);
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e, title: 'Not sent');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (_chat == null) {
      return PassScaffold(
          title: '',
          back: '/friends/chats',
          children: [_error == null ? const LoadingView() : ErrorView(error: _error, onRetry: _load)]);
    }
    final me = AppState.instance.me?.id;
    final group = _chat!['type'] != 'direct';
    final msgs = _messages.reversed.toList(); // newest at the bottom of a reversed list
    return PassScaffold(
      title: _chat!['title'] as String? ?? '',
      subtitle: group ? 'Group' : null,
      alwaysShowTitle: true,
      back: '/friends/chats',
      body: msgs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(PassSpace.xxxl),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Say hi', style: PassText.title2.copyWith(color: c.label)),
                  const SizedBox(height: PassSpace.ml),
                  Pressable(
                    onTap: () => _send('Bump! Want to play?'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: PassSpace.lg, vertical: PassSpace.m),
                      decoration: BoxDecoration(color: c.tintBg, borderRadius: BorderRadius.circular(PassRadii.pill)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        SvgIcon(PassIcons.bolt, color: c.tint, width: 16, height: 16),
                        const SizedBox(width: PassSpace.xs),
                        Text('Send a bump', style: PassText.subhead.copyWith(color: c.tint, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ]),
              ),
            )
          : ListView.builder(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(PassSpace.ml, PassSpace.sm, PassSpace.ml, PassSpace.sm),
              itemCount: msgs.length,
              itemBuilder: (context, i) {
                final m = msgs[i];
                final sender = m['sender'] as Map<String, dynamic>?;
                final mine = sender?['id'] == me;
                final older = i + 1 < msgs.length ? msgs[i + 1] : null;
                final firstOfRun = older == null || (older['sender'] as Map?)?['id'] != sender?['id'];
                final body = (m['body'] as String? ?? '').isEmpty ? 'Shared a session' : m['body'] as String;
                final isBump = body.startsWith('Bump!');
                return Padding(
                  padding: EdgeInsets.only(top: firstOfRun ? PassSpace.ml : 2),
                  child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                    if (group && !mine && firstOfRun && sender != null)
                      Padding(
                        padding: const EdgeInsets.only(left: PassSpace.ml, bottom: 2),
                        child: Text(sender['full_name'] as String? ?? '', style: PassText.caption.copyWith(color: c.label2)),
                      ),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .74),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: PassSpace.l, vertical: PassSpace.m),
                        decoration: BoxDecoration(
                          gradient: isBump ? const LinearGradient(colors: [Color(0xFFFF5A36), Color(0xFFFF2D6F)]) : null,
                          color: isBump ? null : (mine ? c.tint : c.bgCard),
                          borderRadius: BorderRadius.circular(PassRadii.bubble + 2),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (isBump) ...[
                            const SvgIcon(PassIcons.bolt, color: PassColors.white, width: 16, height: 16),
                            const SizedBox(width: PassSpace.xs),
                          ],
                          Flexible(
                            child: Text(body,
                                style: PassText.body.copyWith(
                                    color: mine || isBump ? PassColors.white : c.label,
                                    fontWeight: isBump ? FontWeight.w700 : null)),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                );
              },
            ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(PassSpace.ml, PassSpace.s, PassSpace.ml, PassSpace.sm),
        child: Glass(
          radius: 26,
          padding: const EdgeInsets.fromLTRB(PassSpace.xs, PassSpace.xs, PassSpace.xs, PassSpace.xs),
          child: Row(children: [
            Pressable(
              onTap: () => _send('Bump! Want to play?'),
              semanticLabel: 'Send a bump',
              child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.tintBg, shape: BoxShape.circle),
                child: SvgIcon(PassIcons.bolt, color: c.tint, width: 20, height: 20),
              ),
            ),
            Expanded(
              child: CupertinoTextField(
                controller: _text,
                placeholder: 'Message',
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                padding: const EdgeInsets.symmetric(horizontal: PassSpace.ml, vertical: PassSpace.m),
                decoration: const BoxDecoration(),
                style: PassText.body.copyWith(color: c.label),
                placeholderStyle: PassText.body.copyWith(color: c.label3),
                cursorColor: c.tint,
              ),
            ),
            ListenableBuilder(
              listenable: _text,
              builder: (context, _) => AnimatedOpacity(
                opacity: _text.text.trim().isEmpty ? .35 : 1,
                duration: PassMotion.fast,
                child: Pressable(
                  onTap: _text.text.trim().isEmpty ? null : _send,
                  semanticLabel: 'Send',
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.tint, shape: BoxShape.circle),
                    child: _sending
                        ? const CupertinoActivityIndicator(color: PassColors.white, radius: 8)
                        : const SvgIcon(PassIcons.send, color: PassColors.white, width: 20, height: 20, stroke: 2.4),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
