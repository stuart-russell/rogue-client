import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Makes D-pad Up/Down walk controls in visual order instead of by the
/// default "same horizontal band" rule.
///
/// Flutter's directional traversal prefers a candidate that overlaps the
/// focused control's horizontal band, even when it is much further away. On a
/// settings page that mixes full-width text with right-aligned switches and
/// left-aligned buttons, that rule skips whole rows (and can jump into the
/// navigation rail), so not every control is reachable. Here Up/Down simply
/// pick the nearest control above or below, breaking ties horizontally.
///
/// Left/Right are left to Flutter so grids, wraps and segmented controls keep
/// their normal behaviour, and focus stays inside this subtree.
class VerticalFocusTraversal extends StatefulWidget {
  const VerticalFocusTraversal({super.key, required this.child});

  final Widget child;

  @override
  State<VerticalFocusTraversal> createState() => _VerticalFocusTraversalState();
}

class _VerticalFocusTraversalState extends State<VerticalFocusTraversal> {
  final FocusNode _group = FocusNode(
    debugLabel: 'vertical-focus',
    skipTraversal: true,
    canRequestFocus: false,
  );

  @override
  void dispose() {
    _group.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final isDown = event.logicalKey == LogicalKeyboardKey.arrowDown;
    final isUp = event.logicalKey == LogicalKeyboardKey.arrowUp;
    if (!isDown && !isUp) return KeyEventResult.ignored;

    final current = FocusManager.instance.primaryFocus;
    if (current == null) return KeyEventResult.ignored;
    final origin = current.rect;

    final candidates = <FocusNode>[];
    for (final candidate in _group.traversalDescendants) {
      if (candidate == current || !candidate.canRequestFocus) continue;
      if (candidate.context == null) continue;
      final rect = candidate.rect;
      if (rect.isEmpty) continue;
      final dy = rect.center.dy - origin.center.dy;
      if (isDown ? dy > 1 : dy < -1) candidates.add(candidate);
    }
    if (candidates.isEmpty) return KeyEventResult.handled;

    candidates.sort((a, b) {
      final aDy = (a.rect.center.dy - origin.center.dy).abs();
      final bDy = (b.rect.center.dy - origin.center.dy).abs();
      if ((aDy - bDy).abs() > 1) return aDy.compareTo(bDy);
      final aDx = (a.rect.center.dx - origin.center.dx).abs();
      final bDx = (b.rect.center.dx - origin.center.dx).abs();
      return aDx.compareTo(bDx);
    });

    candidates.first.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _group,
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: widget.child,
    );
  }
}
