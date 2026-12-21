import 'package:material_ui/material_ui.dart';

import '../design_system/tokens/colors.dart';

/// Branded Light Lavender pull-to-refresh wrapper (`Task 14.2`).
class LavenderRefreshIndicator extends StatelessWidget {
  const LavenderRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: EklavyaColors.primaryStrong,
      backgroundColor: EklavyaColors.glassFallbackSolid,
      onRefresh: onRefresh,
      child: child,
    );
  }
}
