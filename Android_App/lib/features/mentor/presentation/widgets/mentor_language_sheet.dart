import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../domain/models/mentor_models.dart';

/// Opens the 11-language Hermes selector sheet (`Task 9.2`).
Future<String?> showMentorLanguageSheet(
  BuildContext context, {
  required String selectedCode,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EklavyaColors.glassFallbackSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => MentorLanguageSheet(
      selectedCode: selectedCode,
      onSelected: (code) => Navigator.of(sheetContext).pop(code),
    ),
  );
}

/// Bottom sheet displaying all 11 supported Hermes mentor languages with native
/// labels and English descriptions (`en, hi, mr, ta, te, bn, kn, ml, gu, pa, ur`).
class MentorLanguageSheet extends StatelessWidget {
  const MentorLanguageSheet({
    super.key,
    required this.selectedCode,
    required this.onSelected,
  });

  final String selectedCode;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            EklavyaSpacing.s5,
            EklavyaSpacing.s4,
            EklavyaSpacing.s5,
            EklavyaSpacing.s4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mentor Language',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: EklavyaColors.textPrimary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s1),
              Text(
                'Hermes replies in your chosen language for this session.',
                style: textTheme.bodySmall?.copyWith(
                  color: EklavyaColors.textMuted,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: kHermesLanguages.length,
                  separatorBuilder: (_, _) => const Divider(
                    height: 1,
                    color: EklavyaColors.glassBorder,
                  ),
                  itemBuilder: (context, index) {
                    final lang = kHermesLanguages[index];
                    final isSelected = lang.code == selectedCode;
                    return ListTile(
                      key: Key('mentor_lang_${lang.code}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: EklavyaSpacing.s2,
                        vertical: EklavyaSpacing.s1,
                      ),
                      leading: Container(
                        width: 40,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? EklavyaColors.primaryStrong
                                  .withValues(alpha: 0.12)
                              : EklavyaColors.softPink.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          lang.code.toUpperCase(),
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? EklavyaColors.primaryStrong
                                : EklavyaColors.textSecondary,
                          ),
                        ),
                      ),
                      title: Text(
                        lang.nativeLabel,
                        style: textTheme.bodyLarge?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? EklavyaColors.primaryStrong
                              : EklavyaColors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        lang.englishName,
                        style: textTheme.bodySmall?.copyWith(
                          color: EklavyaColors.textMuted,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: EklavyaColors.primaryStrong,
                            )
                          : null,
                      onTap: () => onSelected(lang.code),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
