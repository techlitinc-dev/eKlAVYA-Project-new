import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../glass_page_background.dart';
import '../tokens/colors.dart';
import '../tokens/elevation.dart';
import '../tokens/motion.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Portal role determining the bottom navigation items in [EklavyaAppShell].
enum EklavyaShellRole {
  student,
  parent,
}

class EklavyaShellNavItem {
  const EklavyaShellNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Shared Light Lavender Luxury scaffold wrapping [GlassPageBackground] +
/// role-specific animated bottom navigation bar.
class EklavyaAppShell extends StatelessWidget {
  const EklavyaAppShell({
    super.key,
    required this.role,
    required this.currentIndex,
    required this.onSelectTab,
    required this.child,
    this.appBar,
    this.floatingActionButton,
    this.staticOrbs = false,
  });

  final EklavyaShellRole role;
  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final Widget child;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final bool staticOrbs;

  static const List<EklavyaShellNavItem> studentNavItems = <EklavyaShellNavItem>[
    EklavyaShellNavItem(
      label: 'Dashboard',
      icon: Icons.dashboard_outlined,
      activeIcon: Icons.dashboard_rounded,
    ),
    EklavyaShellNavItem(
      label: 'Mentor',
      icon: Icons.smart_toy_outlined,
      activeIcon: Icons.smart_toy_rounded,
    ),
    EklavyaShellNavItem(
      label: 'Tests',
      icon: Icons.assignment_outlined,
      activeIcon: Icons.assignment_rounded,
    ),
    EklavyaShellNavItem(
      label: 'Revision',
      icon: Icons.psychology_outlined,
      activeIcon: Icons.psychology_rounded,
    ),
    EklavyaShellNavItem(
      label: 'More',
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
    ),
  ];

  static const List<EklavyaShellNavItem> parentNavItems = <EklavyaShellNavItem>[
    EklavyaShellNavItem(
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    EklavyaShellNavItem(
      label: 'Reports',
      icon: Icons.bar_chart_outlined,
      activeIcon: Icons.bar_chart_rounded,
    ),
    EklavyaShellNavItem(
      label: 'Schedule',
      icon: Icons.calendar_today_outlined,
      activeIcon: Icons.calendar_today_rounded,
    ),
    EklavyaShellNavItem(
      label: 'More',
      icon: Icons.more_horiz_outlined,
      activeIcon: Icons.more_horiz_rounded,
    ),
  ];

  List<EklavyaShellNavItem> get _items =>
      role == EklavyaShellRole.student ? studentNavItems : parentNavItems;

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final clampedIndex = currentIndex.clamp(0, items.length - 1);
    final duration = GlassCapabilities.getDuration(context, EklavyaMotion.base);

    return GlassPageBackground(
      staticOrbs: staticOrbs,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        floatingActionButton: floatingActionButton,
        body: SafeArea(
          bottom: false,
          child: child,
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: EklavyaColors.glassSurfaceStrong,
            border: Border(
              top: BorderSide(color: EklavyaColors.glassBorder, width: 1.0),
            ),
            boxShadow: EklavyaElevation.mdShadow,
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: EklavyaSpacing.s2,
                vertical: EklavyaSpacing.s2,
              ),
              child: Row(
                children: List<Widget>.generate(items.length, (index) {
                  final item = items[index];
                  final selected = index == clampedIndex;
                  return Expanded(
                    child: Semantics(
                      button: true,
                      selected: selected,
                      label: item.label,
                      child: InkWell(
                        borderRadius: EklavyaShapes.borderRadiusM,
                        splashColor: EklavyaColors.pressedOverlay,
                        highlightColor: EklavyaColors.pressedOverlay,
                        onTap: () => onSelectTab(index),
                        child: AnimatedContainer(
                          duration: duration,
                          curve: EklavyaMotion.standard,
                          constraints: const BoxConstraints(
                            minHeight: EklavyaSpacing.minTouchTarget,
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: EklavyaSpacing.s1,
                            horizontal: EklavyaSpacing.s1,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? EklavyaColors.primary.withValues(alpha: 0.14)
                                : Colors.transparent,
                            borderRadius: EklavyaShapes.borderRadiusM,
                            border: Border.all(
                              color: selected
                                  ? EklavyaColors.primaryStrong.withValues(alpha: 0.35)
                                  : Colors.transparent,
                              width: 1.0,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Icon(
                                selected ? item.activeIcon : item.icon,
                                size: 22.0,
                                color: selected
                                    ? EklavyaColors.primaryStrong
                                    : EklavyaColors.textSecondary,
                              ),
                              const SizedBox(height: 2.0),
                              Text(
                                item.label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: EklavyaTypography.caption.copyWith(
                                  fontSize: 12.0,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: selected
                                      ? EklavyaColors.primaryStrong
                                      : EklavyaColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
