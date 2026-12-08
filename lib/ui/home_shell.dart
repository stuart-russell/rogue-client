import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_model.dart';
import '../theme.dart';
import 'focus_ring.dart';
import 'focusable_tap.dart';
import 'live_guide_screen.dart';
import 'loading_overlay.dart';
import 'favourites_screen.dart';
import 'movies_screen.dart';
import 'recents_screen.dart';
import 'responsive.dart';
import 'search_screen.dart';
import 'series_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = <_Destination>[
  _Destination('TV Guide', Icons.live_tv_outlined, Icons.live_tv_rounded),
  _Destination('Movies', Icons.movie_outlined, Icons.movie_rounded),
  _Destination(
    'Series',
    Icons.video_library_outlined,
    Icons.video_library_rounded,
  ),
  _Destination('Search', Icons.search_rounded, Icons.search_rounded),
  _Destination('Recents', Icons.history_rounded, Icons.history_rounded),
  _Destination(
    'Favourites',
    Icons.favorite_border_rounded,
    Icons.favorite_rounded,
  ),
  _Destination('Settings', Icons.settings_outlined, Icons.settings_rounded),
];

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// Debug-only: `ROGUE_TAB=0..5` opens that tab on launch (QA and screenshots).
  static int _initialIndex() {
    if (!kDebugMode) return 0;
    final raw = Platform.environment['ROGUE_TAB'];
    return (int.tryParse(raw ?? '') ?? 0).clamp(0, 6);
  }

  final GlobalKey _sidebarKey = GlobalKey();
  final GlobalKey _contentKey = GlobalKey();
  final GlobalKey<LiveGuideScreenState> _guideKey = GlobalKey();
  final GlobalKey<SettingsScreenState> _settingsKey = GlobalKey();
  final FocusNode _sidebarFocus = FocusNode(debugLabel: 'sidebar-selected');
  late int _index = _initialIndex();
  bool _bootstrapped = false;
  bool _sidebarFocused = true;
  bool _exitDialogOpen = false;
  late final Set<int> _visited = {_index};

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_handleFocusChange);
    _sidebarFocus.dispose();
    super.dispose();
  }

  bool _isWithin(GlobalKey key, BuildContext focus) {
    final target = key.currentContext;
    if (target == null) return false;
    if (identical(focus, target)) return true;
    var inside = false;
    focus.visitAncestorElements((element) {
      if (identical(element, target)) {
        inside = true;
        return false;
      }
      return true;
    });
    return inside;
  }

  /// Collapse the TV rail while a page control owns focus. Focus on a route
  /// scope (startup, dialogs) leaves the current state alone.
  void _handleFocusChange() {
    if (!mounted || !isTv(context)) return;
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus == null) return;
    final inSidebar = _isWithin(_sidebarKey, focus);
    final inContent = _isWithin(_contentKey, focus);

    if (inSidebar) {
      if (!_sidebarFocused) setState(() => _sidebarFocused = true);
    } else if (inContent) {
      if (_sidebarFocused) setState(() => _sidebarFocused = false);
    }
  }

  List<Widget> _buildPages() => [
    LiveGuideScreen(key: _guideKey, active: _index == 0),
    const MoviesScreen(),
    const SeriesScreen(),
    const SearchScreen(),
    const RecentsScreen(),
    const FavouritesScreen(),
    SettingsScreen(key: _settingsKey),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bootstrapped) return;
    _bootstrapped = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final model = AppScope.read(context);
      await model.catalog.loadAll();
      if (!mounted) return;
      if (!model.epg.hasData || model.epg.isStale) {
        model.epg.load(force: model.epg.isStale);
      }
    });
  }

  /// True while performance mode is loading the guide in the foreground.
  /// Interaction is intentionally blocked until it finishes.
  bool get _guideLoadBlocking {
    if (!mounted) return false;
    final model = AppScope.read(context);
    return model.preferences.performanceMode && model.epg.loading;
  }

  void _select(int index) {
    if (_guideLoadBlocking) return;
    if (_index == index) return;
    setState(() {
      _index = index;
      _visited.add(index);
    });
    if (isTv(context) && _sidebarFocused) {
      // Keep the selected tab focused when the selection moves (e.g. a tap or
      // keyboard activation), so the old tile does not keep a stale ring.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sidebarFocus.requestFocus();
      });
    }
  }

  /// Down on the selected rail tile enters the page at its first control.
  /// Geometry alone dropped into the middle of Settings because the rail tile
  /// sits lower on screen than the appearance cards.
  KeyEventResult _onRailKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    if (!_sidebarFocus.hasFocus || _index != 6) return KeyEventResult.ignored;
    final settings = _settingsKey.currentState;
    if (settings == null) return KeyEventResult.ignored;
    settings.focusFirst();
    return KeyEventResult.handled;
  }

  /// TV Back walks out of the page instead of closing the app:
  /// grid -> category rail (guide) -> sidebar -> exit confirmation.
  Future<void> _handleBack() async {
    if (!isTv(context) || _exitDialogOpen || _guideLoadBlocking) return;
    final focus = FocusManager.instance.primaryFocus?.context;
    final inSidebar = focus != null && _isWithin(_sidebarKey, focus);
    final inContent = focus != null && _isWithin(_contentKey, focus);

    if (inSidebar) {
      await _confirmExit();
      return;
    }
    if (inContent) {
      if (_index == 0) {
        final guide = _guideKey.currentState;
        if (guide != null && guide.handleBack()) return;
      }
      _sidebarFocus.requestFocus();
      return;
    }
    // Focus is on a route scope or lost; put it back on the sidebar.
    _sidebarFocus.requestFocus();
  }

  Future<void> _confirmExit() async {
    if (_exitDialogOpen) return;
    _exitDialogOpen = true;
    bool? exit;
    try {
      exit = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.backgroundElevated,
          title: const Text('Exit Rogue?'),
          content: Text(
            'Are you sure you want to exit the app?',
            style: TextStyle(fontSize: 13.5, color: AppColors.textMuted),
          ),
          actions: [
            FocusRing(
              radius: 12,
              child: TextButton(
                autofocus: true,
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 8),
            FocusRing(
              radius: 12,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Exit'),
              ),
            ),
          ],
        ),
      );
    } finally {
      _exitDialogOpen = false;
    }
    if (!mounted || exit != true) return;
    await SystemNavigator.pop();
  }

  Widget _wrapBack(Widget child) {
    if (!isTv(context)) return child;
    return CallbackShortcuts(
      bindings: {
        // Remotes send a system Back, but keyboards send Escape.
        const SingleActivator(LogicalKeyboardKey.escape): _handleBack,
      },
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _handleBack();
        },
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final tv = isTv(context);
    final pages = _buildPages();
    // In performance mode the guide load is foreground work: cover the shell
    // so the viewer cannot fight a janky UI while it parses/writes.
    final guideLoadBlocking =
        model.preferences.performanceMode && model.epg.loading;

    final content = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _select(3),
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            _select(0),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            _select(1),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            _select(2),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            _select(3),
      },
      // No Focus wrapper here: an invisible full-size focus node intercepted
      // D-pad traversal, so content items could not be reached from the sidebar.
      child: Column(
        children: [
          if (model.catalog.busy || model.epg.loading)
            LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Colors.transparent,
              color: AppColors.accent,
            )
          else
            const SizedBox(height: 2),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                for (var i = 0; i < pages.length; i++)
                  // IndexedStack lays out every page, so without this a D-pad
                  // can land on controls in a tab that is not painted.
                  ExcludeFocus(
                    excluding: i != _index,
                    child: _visited.contains(i)
                        ? pages[i]
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    final Widget shell;
    if (wide) {
      final sidebarCollapsed = tv && !_sidebarFocused;
      shell = _wrapBack(
        Scaffold(
          body: Row(
            children: [
              Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onRailKey,
                child: _Sidebar(
                  key: _sidebarKey,
                  index: _index,
                  onSelect: _select,
                  model: model,
                  collapsed: sidebarCollapsed,
                  selectedFocusNode: _sidebarFocus,
                ),
              ),
              VerticalDivider(width: 1, thickness: 1, color: AppColors.border),
              Expanded(key: _contentKey, child: content),
            ],
          ),
        ),
      );
    } else {
      shell = _wrapBack(
        Scaffold(
          body: SafeArea(bottom: false, child: content),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index <= 3 ? _index : 4,
            height: 62,
            backgroundColor: AppColors.backgroundElevated,
            indicatorColor: AppColors.accent.withValues(alpha: 0.18),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (index) {
              if (index == 4) {
                _showMore(context);
              } else {
                _select(index);
              }
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.live_tv_outlined, size: 22),
                selectedIcon: Icon(Icons.live_tv_rounded, size: 22),
                label: 'Guide',
              ),
              NavigationDestination(
                icon: Icon(Icons.movie_outlined, size: 22),
                selectedIcon: Icon(Icons.movie_rounded, size: 22),
                label: 'Movies',
              ),
              NavigationDestination(
                icon: Icon(Icons.video_library_outlined, size: 22),
                selectedIcon: Icon(Icons.video_library_rounded, size: 22),
                label: 'Series',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_rounded, size: 22),
                selectedIcon: Icon(Icons.search_rounded, size: 22),
                label: 'Search',
              ),
              NavigationDestination(
                icon: Icon(Icons.more_horiz_rounded, size: 22),
                selectedIcon: Icon(Icons.more_horiz_rounded, size: 22),
                label: 'More',
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [shell, if (guideLoadBlocking) const BlockingLoadingOverlay()],
    );
  }

  /// Recents, favourites and settings live behind "More" on phones: six tabs
  /// plus a settings FAB was too cramped to hit.
  Future<void> _showMore(BuildContext context) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.backgroundElevated,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in const [
              (4, 'Recents', Icons.history_rounded),
              (5, 'Favourites', Icons.favorite_rounded),
              (6, 'Settings', Icons.settings_rounded),
            ])
              ListTile(
                leading: Icon(
                  entry.$3,
                  color: _index == entry.$1
                      ? AppColors.accent
                      : AppColors.textMuted,
                ),
                title: Text(
                  entry.$2,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: _index == entry.$1
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: _index == entry.$1
                        ? AppColors.accent
                        : AppColors.text,
                  ),
                ),
                onTap: () => Navigator.pop(context, entry.$1),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice != null && mounted) _select(choice);
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    super.key,
    required this.index,
    required this.onSelect,
    required this.model,
    required this.collapsed,
    required this.selectedFocusNode,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final AppModel model;
  final bool collapsed;
  final FocusNode selectedFocusNode;

  @override
  Widget build(BuildContext context) {
    final account = model.session.account;
    final days = account?.daysRemaining;

    return AnimatedContainer(
      key: const ValueKey('sidebar'),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: collapsed ? 64 : 224,
      color: AppColors.backgroundElevated,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // While the width animates, only reveal labels once they fit.
          final compact = collapsed || constraints.maxWidth < 160;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 0 : 22,
                  26,
                  compact ? 0 : 22,
                  22,
                ),
                child: compact
                    ? Center(
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    : const AppMark(size: 19),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
                  children: [
                    for (var i = 0; i < _destinations.length; i++) ...[
                      if (i == 6)
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 4 : 10,
                            vertical: 10,
                          ),
                          child: Divider(height: 1, color: AppColors.border),
                        ),
                      _SidebarTile(
                        destination: _destinations[i],
                        selected: index == i,
                        collapsed: compact,
                        focusNode: index == i ? selectedFocusNode : null,
                        onTap: () => onSelect(i),
                      ),
                    ],
                  ],
                ),
              ),
              if (!compact && constraints.maxWidth >= 200 && account != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.person_rounded,
                              size: 15,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                model.session.username,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            MetaChip(
                              label: days == null
                                  ? 'No expiry'
                                  : '$days days left',
                              color: days != null && days <= 7
                                  ? AppColors.warning
                                  : AppColors.success,
                            ),
                            MetaChip(
                              label:
                                  '${account.activeConnections}/${account.maxConnections}',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SidebarTile extends StatefulWidget {
  const _SidebarTile({
    required this.destination,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.focusNode,
  });

  final _Destination destination;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;
  final FocusNode? focusNode;

  @override
  State<_SidebarTile> createState() => _SidebarTileState();
}

class _SidebarTileState extends State<_SidebarTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final hovered = _hovered;

    return FocusableTap(
      focusNode: widget.focusNode,
      onTap: widget.onTap,
      // Put the initial D-pad focus on the selected tab.
      autofocus: selected,
      builder: (context, focused) => MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.13)
                : focused
                ? AppColors.accent.withValues(alpha: 0.2)
                : hovered
                ? AppColors.surface.withValues(alpha: 0.8)
                : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: focused ? AppColors.accent : Colors.transparent,
                width: focused ? 1.6 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              // FocusableTap owns the focus node; a focusable InkWell here
              // would create a second node whose ActivateIntent does nothing.
              canRequestFocus: false,
              borderRadius: BorderRadius.circular(10),
              onTap: widget.onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.collapsed ? 0 : 12,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisAlignment: widget.collapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    Icon(
                      selected
                          ? widget.destination.selectedIcon
                          : widget.destination.icon,
                      size: 19,
                      color: selected || focused
                          ? AppColors.accent
                          : AppColors.textMuted,
                    ),
                    if (!widget.collapsed) ...[
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          widget.destination.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: selected || focused
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected || focused
                                ? AppColors.text
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
