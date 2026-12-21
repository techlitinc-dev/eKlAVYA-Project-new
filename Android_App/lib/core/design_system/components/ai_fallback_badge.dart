import 'package:material_ui/material_ui.dart';

import '../tokens/colors.dart';
import '../tokens/typography.dart';

/// Parses `mock: true`, `fallback: true`, or degraded/mock `provider_status`
/// metadata across Hermes & AI Hub API payloads (`GAP-049` / Task 9.6).
bool isAiFallbackPayload(Map<dynamic, dynamic> payload) {
  if (payload['mock'] == true || payload['fallback'] == true) {
    return true;
  }

  final rawStatus = (payload['provider_status'] ??
          payload['providerStatus'] ??
          payload['status_detail'])
      ?.toString()
      .toLowerCase()
      .trim();
  if (rawStatus == 'mock' ||
      rawStatus == 'fallback' ||
      rawStatus == 'degraded' ||
      rawStatus == 'offline') {
    return true;
  }

  final meta = payload['metadata'];
  if (meta is Map) {
    return isAiFallbackPayload(meta);
  }
  return false;
}

/// Transparent disclosure pill rendered whenever AI output comes from a mock
/// or degraded fallback provider (`GAP-049` / Task 9.6).
class AiFallbackBadge extends StatelessWidget {
  const AiFallbackBadge({super.key, this.label = 'AI fallback'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: EklavyaColors.amberBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: EklavyaColors.warning.withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.amberText,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
