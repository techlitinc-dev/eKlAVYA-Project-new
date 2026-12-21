import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';

/// Debug-only banner shown on auth pages when
/// `--dart-define=SHOW_DEV_BANNER=true` is active in non-release builds.
class AuthDebugBanner extends StatelessWidget {
  const AuthDebugBanner({
    super.key,
    this.configOverride,
  });

  /// Optional [AppConfig] override used in widget tests without a ProviderScope.
  final AppConfig? configOverride;

  /// Returns the current build mode string (`debug`, `profile`, or `release`).
  static String buildModeLabel(AppConfig config) {
    if (kReleaseMode || config.isRelease) return 'release';
    if (kProfileMode) return 'profile';
    return 'debug';
  }

  bool _hasProviderScope(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();

    if (configOverride != null) {
      return _buildBanner(configOverride!);
    }

    if (!_hasProviderScope(context)) {
      return _buildBanner(AppConfig.fromEnvironment());
    }

    return Consumer(
      builder: (context, ref, _) => _buildBanner(ref.watch(appConfigProvider)),
    );
  }

  Widget _buildBanner(AppConfig config) {
    if (!config.showDevBanner || config.isRelease) {
      return const SizedBox.shrink();
    }

    final mode = buildModeLabel(config);

    return Padding(
      key: const Key('auth_debug_banner'),
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.s4),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.s3,
          vertical: EklavyaSpacing.s2,
        ),
        decoration: BoxDecoration(
          color: EklavyaColors.amberBg,
          borderRadius: EklavyaShapes.borderRadiusS,
          border: Border.all(
            color: EklavyaColors.warning.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            const StatusPill(
              label: 'DEV QA',
              type: StatusPillType.warning,
            ),
            const SizedBox(width: EklavyaSpacing.s2),
            Expanded(
              child: Text(
                'Mode: $mode • ${config.baseUrl}',
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.amberText,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
