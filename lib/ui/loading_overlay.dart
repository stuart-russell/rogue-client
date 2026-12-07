import 'package:flutter/material.dart';

import '../theme.dart';

/// Full-screen progress screen used while the TV guide loads in performance
/// mode.
///
/// The point is to make the load foreground work: pointer input is absorbed by
/// [ModalBarrier] and keyboard/D-pad events are consumed by a focused node, so
/// the UI underneath cannot be operated until the guide is ready.
class BlockingLoadingOverlay extends StatefulWidget {
  const BlockingLoadingOverlay({
    super.key,
    this.title = 'Loading TV guide…',
    this.message = 'Fetching channels and programmes. Please wait.',
  });

  final String title;
  final String message;

  @override
  State<BlockingLoadingOverlay> createState() => _BlockingLoadingOverlayState();
}

class _BlockingLoadingOverlayState extends State<BlockingLoadingOverlay> {
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'blocking-load');
  final FocusNode _input = FocusNode(debugLabel: 'blocking-load-input');
  FocusNode? _previous;

  @override
  void initState() {
    super.initState();
    // Put focus back where the viewer was once loading finishes.
    _previous = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scope.requestFocus(_input);
    });
  }

  @override
  void dispose() {
    final previous = _previous;
    if (previous != null && previous.context != null) {
      previous.requestFocus();
    }
    _scope.dispose();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ModalBarrier(dismissible: false, color: Colors.black54),
        FocusScope(
          node: _scope,
          child: Focus(
            focusNode: _input,
            autofocus: true,
            onKeyEvent: (node, event) => KeyEventResult.handled,
            child: Material(
              color: AppColors.background,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
