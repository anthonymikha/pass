// One question per screen, for sign-up and onboarding: segmented progress on top, a big question,
// the answer, and the button pinned above the keyboard. Steps slide in the direction you go.
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../../theme/tokens.dart';
import '../../widgets/controls.dart';
import '../../widgets/svg_icon.dart';

class StepFrame extends StatelessWidget {
  const StepFrame({
    super.key,
    required this.step,
    required this.count,
    required this.forward,
    this.title,
    required this.child,
    required this.button,
    required this.onNext,
    this.subtitle,
    this.enabled = true,
    this.busy = false,
    this.onBack,
    this.onSkip,
    this.footer,
  });

  final int step, count;

  /// Which way the last move went, so the new step slides in from the right side.
  final bool forward;
  final String button;

  /// Null on screens where the field says it all.
  final String? title;
  final String? subtitle;
  final Widget child;
  final bool enabled, busy;
  final VoidCallback onNext;
  final VoidCallback? onBack, onSkip;

  /// Under the button (e.g. "Already have an account?").
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final mq = MediaQuery.of(context);
    final bottom = math.max(mq.viewInsets.bottom, mq.padding.bottom) + PassSpace.lg;
    return ColoredBox(
      color: c.bgGrouped,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: PassSpace.formMaxWidth),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(children: [
                  SizedBox(
                    width: PassSpace.glassButton,
                    height: PassSpace.glassButton,
                    child: onBack == null
                        ? null
                        : GlassCircleButton(
                            semanticLabel: 'Back',
                            onTap: onBack!,
                            child: SvgIcon(PassIcons.back,
                                color: c.label, viewBox: const Size(12, 20), width: 12, height: 20, stroke: 2.5),
                          ),
                  ),
                  const SizedBox(width: PassSpace.l),
                  Expanded(child: _Progress(step: step, count: count)),
                  const SizedBox(width: PassSpace.l),
                  SizedBox(
                    width: PassSpace.glassButton,
                    child: onSkip == null
                        ? null
                        : PassLink('Skip',
                            color: c.label2,
                            padding: const EdgeInsets.symmetric(vertical: PassSpace.m),
                            onTap: busy ? null : onSkip),
                  ),
                ]),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: PassMotion.smooth.duration,
                  switchInCurve: PassMotion.smooth,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (current, previous) =>
                      Stack(alignment: Alignment.topCenter, children: [...previous, if (current != null) current]),
                  transitionBuilder: (child, animation) {
                    // The incoming step enters from the side we move towards; the outgoing one leaves the other way.
                    final incoming = child.key == ValueKey(step);
                    final dx = (forward ? .22 : -.22) * (incoming ? 1 : -1);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                          position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(animation), child: child),
                    );
                  },
                  child: SingleChildScrollView(
                    key: ValueKey(step),
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxl, PassSpace.gutter, PassSpace.xxl),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (title != null)
                        Text(title!, style: PassText.largeTitle.copyWith(color: c.label, letterSpacing: -0.4)),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: PassSpace.sm),
                          child: Text(subtitle!, style: PassText.body.copyWith(color: c.label2)),
                        ),
                      if (title != null) const SizedBox(height: PassSpace.xxxl),
                      child,
                    ]),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(0, PassSpace.sm, 0, footer == null ? bottom : 0),
                child: PassButton(button, enabled: enabled, busy: busy, onPressed: onNext),
              ),
              if (footer != null) Padding(padding: EdgeInsets.only(bottom: bottom - PassSpace.sm), child: footer),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Thin segments, one per step; done and current ones in tint.
class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.count});
  final int step, count;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Step ${step + 1} of $count',
        child: Row(children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: PassSpace.xs),
            Expanded(
              child: AnimatedContainer(
                duration: PassMotion.smooth.duration,
                curve: PassMotion.smooth,
                height: 4,
                decoration: BoxDecoration(
                  color: i <= step ? context.c.tint : context.c.fill2,
                  borderRadius: BorderRadius.circular(PassRadii.pill),
                ),
              ),
            ),
          ],
        ]),
      );
}

/// The answer field of a text step: big, borderless, focused on arrival.
class BigField extends StatefulWidget {
  const BigField({
    super.key,
    required this.controller,
    required this.placeholder,
    required this.onChanged,
    required this.onSubmitted,
    this.keyboardType,
    this.autofillHints,
    this.obscure = false,
    this.words = false,
    this.focus = true,
  });

  final TextEditingController controller;
  final String placeholder;

  /// Takes focus on arrival (only the first field of a screen).
  final bool focus;
  final ValueChanged<String> onChanged, onSubmitted;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final bool obscure, words;

  @override
  State<BigField> createState() => _BigFieldState();
}

class _BigFieldState extends State<BigField> {
  // Not `autofocus`: that does nothing while the previous step's field still holds focus during the slide.
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.focus) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focus.requestFocus() : null);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final w = widget;
    return CupertinoTextField.borderless(
        controller: w.controller,
        focusNode: _focus,
        placeholder: w.placeholder,
        keyboardType: w.keyboardType,
        autofillHints: w.autofillHints,
        obscureText: w.obscure,
        autocorrect: false,
        textCapitalization: w.words ? TextCapitalization.words : TextCapitalization.none,
        textInputAction: TextInputAction.next,
        onChanged: w.onChanged,
        onSubmitted: w.onSubmitted,
        onEditingComplete: () {}, // keeps focus: the next step's field takes it, not Flutter's "Next" focus move
        padding: const EdgeInsets.symmetric(vertical: PassSpace.ml),
        style: PassText.title1.copyWith(color: c.label),
        placeholderStyle: PassText.title1.copyWith(color: c.label3),
        cursorColor: c.tint,
    );
  }
}

/// A big tappable answer card (gender, activity): title, optional line under it, a check when chosen.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({super.key, required this.title, this.detail, required this.selected, required this.onTap});
  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: PassSpace.m),
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: PassMotion.fast,
          padding: const EdgeInsets.symmetric(horizontal: PassSpace.gutter, vertical: PassSpace.lg),
          decoration: BoxDecoration(
            color: selected ? c.tintBg : c.bgCard,
            borderRadius: BorderRadius.circular(PassRadii.notice),
            border: Border.all(color: selected ? c.tint : PassColors.transparent, width: 1.5),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: PassText.headline.copyWith(color: c.label)),
                if (detail != null)
                  Padding(
                    padding: const EdgeInsets.only(top: PassSpace.xxs),
                    child: Text(detail!, style: PassText.subhead.copyWith(color: c.label2)),
                  ),
              ]),
            ),
            CheckCircle(selected: selected),
          ]),
        ),
      ),
    );
  }
}
