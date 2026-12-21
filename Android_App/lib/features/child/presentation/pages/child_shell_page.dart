import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';

/// Tab descriptors for the student shell (task.md 18.3).
const List<({String path, String label, IconData icon})> kChildTabs = [
  (path: AppRoutes.childDashboard, label: 'Dashboard', icon: Icons.home_rounded),
  (path: AppRoutes.childMentor, label: 'Mentor', icon: Icons.psychology_rounded),
  (path: AppRoutes.childPyq, label: 'PYQ', icon: Icons.menu_book_rounded),
  (path: AppRoutes.childTestList, label: 'Tests', icon: Icons.assignment_rounded),
];

/// Extra destinations under the "More" tab (task.md 18.3).
const List<({String path, String label, IconData icon})> kChildMoreDestinations = [
  (path: AppRoutes.childRevision, label: 'Revision Hub', icon: Icons.style_rounded),
  (path: AppRoutes.childAiHub, label: 'AI Hub', icon: Icons.psychology_rounded),
  (path: AppRoutes.childTools, label: 'Exam Tools', icon: Icons.insights_rounded),
  (path: AppRoutes.childHomeworkJoin, label: 'Join Homework', icon: Icons.key_rounded),
  (path: AppRoutes.childSchedule, label: 'Study Schedule', icon: Icons.calendar_month_rounded),
  (path: AppRoutes.childSettings, label: 'Settings', icon: Icons.settings_rounded),
];

/// Pure tab-resolution helper (unit-testable): maps a location to the
/// selected bottom-nav index, or 4 ("More") for secondary destinations.
int resolveChildTabIndex(String location) {
  for (var i = 0; i < kChildTabs.length; i++) {
    final path = kChildTabs[i].path;
    if (location == path || location.startsWith('$path/')) return i;
  }
  // Test sub-routes (instructions/runner/results) belong to the Tests tab.
  if (location.startsWith('/child/tests')) return 3;
  if (location.startsWith('/child/results') ||
      location.startsWith('/child/analytics')) {
    return 3;
  }
  return 4; // More
}

/// Student shell with the persistent 5-tab bottom navigation (task.md 18.3/18.4).
class ChildShellPage extends StatelessWidget {
  const ChildShellPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final selected = resolveChildTabIndex(location);

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected > 3 ? 4 : selected,
        onDestinationSelected: (index) {
          if (index == 4) {
            _showMoreSheet(context);
          } else {
            context.go(kChildTabs[index].path);
          }
        },
        destinations: [
          for (final tab in kChildTabs)
            NavigationDestination(
              icon: Icon(tab.icon),
              label: tab.label,
            ),
          const NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            label: 'More',
          ),
        ],
      ),
    );
  }

  void _showMoreSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => GlassCard(
        margin: const EdgeInsets.all(EklavyaSpacing.space3),
        padding: const EdgeInsets.all(EklavyaSpacing.space4),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'More',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              for (final dest in kChildMoreDestinations)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(dest.icon, color: EklavyaColors.primaryVariant),
                  title: Text(
                    dest.label,
                    style: EklavyaTypography.body
                        .copyWith(color: EklavyaColors.textPrimary),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded,
                      size: 14, color: EklavyaColors.textSecondary),
                  onTap: () {
                    // Defer the navigation until after the sheet's pop
                    // animation completes; pushing mid-pop races the tree.
                    final router = GoRouter.of(context);
                    Navigator.of(ctx).pop();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      router.push(dest.path);
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
