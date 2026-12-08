import 'package:flutter/material.dart';

/// Keeps the focused control inside the visible part of its scrollables.
///
/// Android TV does not scroll a list when D-pad traversal moves focus to an
/// off-screen item. Custom cards use [FocusableTap], which highlights itself,
/// but Material controls (switches, buttons, segmented buttons) need this
/// listener as well so Settings and detail pages stay usable with a remote.
///
/// The focused control is only revealed when it is actually clipped. Centring
/// on every focus change scrolled lists even when the target was already
/// visible, which made Settings jump around and left neighbouring controls
/// outside the build cache.
class FocusRevealer extends StatefulWidget {
  const FocusRevealer({super.key, required this.child});

  final Widget child;

  @override
  State<FocusRevealer> createState() => _FocusRevealerState();
}

class _FocusRevealerState extends State<FocusRevealer> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_revealFocused);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_revealFocused);
    super.dispose();
  }

  void _revealFocused() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null || !focusContext.mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !focusContext.mounted) return;
      final object = focusContext.findRenderObject();
      if (object is! RenderBox || !object.attached || !object.hasSize) return;

      final visible = _visibleInEveryScrollable(focusContext, object);
      if (visible) return;

      Scrollable.ensureVisible(
        focusContext,
        alignment: 0.5,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
      );
    });
  }

  /// Whether [object] is fully inside the viewport of every scrollable that
  /// contains [context]. Nested scrollables (a guide row inside the horizontal
  /// timeline inside the vertical list) must all show it.
  bool _visibleInEveryScrollable(BuildContext context, RenderBox object) {
    var visible = true;
    context.visitAncestorElements((element) {
      if (element is! StatefulElement || element.state is! ScrollableState) {
        return true;
      }
      final viewport = element.renderObject;
      if (viewport is! RenderBox || !viewport.hasSize) return true;
      final rect = MatrixUtils.transformRect(
        object.getTransformTo(viewport),
        object.paintBounds,
      );
      final bounds = Offset.zero & viewport.size;
      if (!bounds.contains(rect.topLeft) ||
          !bounds.contains(rect.bottomRight - const Offset(0.01, 0.01))) {
        visible = false;
        return false;
      }
      return true;
    });
    return visible;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
