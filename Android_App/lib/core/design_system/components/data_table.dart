import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'empty_state.dart';
import 'glass_card.dart';

/// Column definition for [GlassDataTable].
class EklavyaDataColumn<T> {
  const EklavyaDataColumn({
    required this.key,
    required this.header,
    required this.cellBuilder,
    this.sortable = false,
    this.width = 140.0,
  });

  final String key;
  final String header;
  final Widget Function(T row) cellBuilder;
  final bool sortable;
  final double width;
}

/// Sortable, horizontally scrollable glass data table with row hover/press
/// states and keyboard-scrollable semantics.
class GlassDataTable<T> extends StatelessWidget {
  const GlassDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.caption = 'Data table',
    this.sortKey,
    this.sortAscending = true,
    this.onSort,
    this.onRowTap,
    this.emptyTitle = 'No records found',
    this.emptyMessage = 'There are no items to display yet.',
  });

  final List<EklavyaDataColumn<T>> columns;
  final List<T> rows;
  final String caption;
  final String? sortKey;
  final bool sortAscending;
  final ValueChanged<String>? onSort;
  final ValueChanged<T>? onRowTap;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return GlassCard(
        child: EmptyState(
          title: emptyTitle,
          message: emptyMessage,
        ),
      );
    }

    return Semantics(
      label: '$caption, horizontally scrollable',
      container: true,
      child: GlassCard(
        padding: EdgeInsets.zero,
        borderRadius: EklavyaShapes.borderRadiusM,
        child: ClipRRect(
          borderRadius: EklavyaShapes.borderRadiusM,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // Header row
                Container(
                  color: EklavyaColors.glassSurfaceStrong,
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.s4,
                    vertical: EklavyaSpacing.s3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final col in columns)
                        SizedBox(
                          width: col.width,
                          child: col.sortable && onSort != null
                              ? InkWell(
                                  onTap: () => onSort!(col.key),
                                  borderRadius: EklavyaShapes.borderRadiusS,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: EklavyaSpacing.s1,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Flexible(
                                          child: Text(
                                            col.header,
                                            style: EklavyaTypography.bodySmall.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color: EklavyaColors.textPrimary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: EklavyaSpacing.s1),
                                        Icon(
                                          sortKey == col.key
                                              ? (sortAscending
                                                  ? Icons.arrow_upward_rounded
                                                  : Icons.arrow_downward_rounded)
                                              : Icons.unfold_more_rounded,
                                          size: 16.0,
                                          color: sortKey == col.key
                                              ? EklavyaColors.primaryStrong
                                              : EklavyaColors.textMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : Text(
                                  col.header,
                                  style: EklavyaTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: EklavyaColors.textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: EklavyaColors.glassBorder),
                // Data rows
                for (int i = 0; i < rows.length; i++) ...<Widget>[
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onRowTap != null ? () => onRowTap!(rows[i]) : null,
                      hoverColor: EklavyaColors.pressedOverlay,
                      splashColor: EklavyaColors.pressedOverlay,
                      highlightColor: EklavyaColors.pressedOverlay,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: EklavyaSpacing.s4,
                          vertical: EklavyaSpacing.s3,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (final col in columns)
                              SizedBox(
                                width: col.width,
                                child: col.cellBuilder(rows[i]),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (i < rows.length - 1)
                    const Divider(height: 1, color: EklavyaColors.glassBorder),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
