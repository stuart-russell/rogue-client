import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Sends an arrow key to a specific focus node instead of letting Flutter pick
/// the nearest control geometrically.
///
/// The guide uses this to make Right from the category rail enter the channel
/// list and Left from a channel return to the categories. With the search field
/// sitting above the rail, geometric traversal treated the field as the nearest
/// target to the right and opened the on-screen keyboard.
class FocusDirectionRelay extends StatefulWidget {
  const FocusDirectionRelay({
    super.key,
    required this.child,
    required this.targets,
  });

  final Widget child;

  /// Arrow key -> node to focus. Keys that are absent use normal traversal.
  final Map<LogicalKeyboardKey, FocusNode> targets;

  @override
  State<FocusDirectionRelay> createState() => _FocusDirectionRelayState();
}

class _FocusDirectionRelayState extends State<FocusDirectionRelay> {
  final FocusNode _relay = FocusNode(
    debugLabel: 'focus-direction-relay',
    skipTraversal: true,
    canRequestFocus: false,
  );

  @override
  void dispose() {
    _relay.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final target = widget.targets[event.logicalKey];
    if (target == null || target.context == null || !target.canRequestFocus) {
      return KeyEventResult.ignored;
    }
    target.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _relay,
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: widget.child,
    );
  }
}
