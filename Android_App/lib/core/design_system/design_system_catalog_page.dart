import 'package:material_ui/material_ui.dart';
import 'components/analysis_card.dart';
import 'components/empty_state.dart';
import 'components/error_state.dart';
import 'components/glass_bottom_sheet.dart';
import 'components/glass_button.dart';
import 'components/glass_card.dart';
import 'components/glass_chip.dart';
import 'components/glass_dialog.dart';
import 'components/glass_progress.dart';
import 'components/glass_text_field.dart';
import 'components/result_card.dart';
import 'components/schedule_card.dart';
import 'components/skeleton_loader.dart';
import 'components/status_pill.dart';
import 'components/test_question_card.dart';
import 'glass_background.dart';
import 'glass_capabilities.dart';
import 'glass_surface.dart';
import 'tokens/colors.dart';
import 'tokens/shapes.dart';
import 'tokens/spacing.dart';
import 'tokens/typography.dart';

/// Development-only catalog showcasing all design system components,
/// variants, and states.
///
/// NOTE: Hardcoded strings and fixtures in this file are catalog UI visual
/// fixtures strictly limited to debug/development verification and tests.
/// They must NEVER be used as default fallback records for production features.
class DesignSystemCatalogPage extends StatefulWidget {
  const DesignSystemCatalogPage({super.key});

  @override
  State<DesignSystemCatalogPage> createState() => _DesignSystemCatalogPageState();
}

class _DesignSystemCatalogPageState extends State<DesignSystemCatalogPage> {
  final TextEditingController _textCtrl = TextEditingController(text: 'Visual fixture sample');
  final TextEditingController _passCtrl = TextEditingController(text: 'secret123');
  final TextEditingController _errCtrl = TextEditingController(text: 'Invalid input');
  
  bool _chipSelected = true;
  int _selectedQuestionOption = 1;
  bool _overrideFallback = false;

  @override
  void dispose() {
    _textCtrl.dispose();
    _passCtrl.dispose();
    _errCtrl.dispose();
    super.dispose();
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(
        top: EklavyaSpacing.space6,
        bottom: EklavyaSpacing.space3,
      ),
      child: Text(
        title,
        style: EklavyaTypography.h1.copyWith(
          color: EklavyaColors.primaryVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EklavyaColors.glassBgGradientStart,
      appBar: AppBar(
        title: const Text('Eklavya Design System Catalog'),
        backgroundColor: EklavyaColors.glassBgGradientStart,
        foregroundColor: EklavyaColors.textPrimary,
        actions: [
          IconButton(
            icon: Icon(_overrideFallback ? Icons.blur_off : Icons.blur_on),
            tooltip: 'Toggle blur fallback simulation',
            onPressed: () {
              setState(() {
                _overrideFallback = !_overrideFallback;
                GlassCapabilities.debugBlurOverride = !_overrideFallback;
              });
            },
          ),
        ],
      ),
      body: GlassBackground(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(EklavyaSpacing.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Notice banner
              Container(
                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                decoration: BoxDecoration(
                  color: EklavyaColors.primary.withAlpha(0x24),
                  borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                  border: Border.all(color: EklavyaColors.primaryVariant),
                ),
                child: Text(
                  'DEBUG ONLY CATALOG: Visual fixtures displayed here are for theme and component verification only.',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.primaryVariant,
                  ),
                ),
              ),

              // 1. Surfaces
              _buildSectionHeader('1. Glass Surfaces'),
              const GlassSurface(
                padding: EdgeInsets.all(EklavyaSpacing.space4),
                child: Text(
                  'Default Glass Surface (8% white translucent with backdrop blur, highlight, and border)',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              const GlassSurface(
                strong: true,
                padding: EdgeInsets.all(EklavyaSpacing.space4),
                child: Text(
                  'Strong Glass Surface (14% white translucent)',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              const GlassCard(
                child: Text(
                  'GlassCard (Container wrapper with rounded corners)',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),

              // 2. Buttons
              _buildSectionHeader('2. Glass Buttons'),
              Wrap(
                spacing: EklavyaSpacing.space3,
                runSpacing: EklavyaSpacing.space3,
                children: [
                  GlassButton(
                    label: 'Primary',
                    kind: GlassButtonKind.primary,
                    onPressed: () {},
                  ),
                  GlassButton(
                    label: 'Secondary',
                    kind: GlassButtonKind.secondary,
                    onPressed: () {},
                  ),
                  GlassButton(
                    label: 'Ghost',
                    kind: GlassButtonKind.ghost,
                    onPressed: () {},
                  ),
                  GlassButton(
                    label: 'Danger',
                    kind: GlassButtonKind.danger,
                    onPressed: () {},
                  ),
                  const GlassButton(
                    label: 'Disabled',
                    enabled: false,
                  ),
                  const GlassButton(
                    label: 'Loading',
                    loading: true,
                  ),
                  GlassIconButton(
                    icon: Icons.refresh,
                    tooltip: 'Refresh',
                    onPressed: () {},
                  ),
                ],
              ),

              // 3. Status Pills
              _buildSectionHeader('3. Status Pills (Icon + Text Mandatory)'),
              const Wrap(
                spacing: EklavyaSpacing.space2,
                runSpacing: EklavyaSpacing.space2,
                children: [
                  StatusPill(status: EklavyaStatus.scheduled, label: 'SCHEDULED'),
                  StatusPill(status: EklavyaStatus.inProgress, label: 'IN PROGRESS'),
                  StatusPill(status: EklavyaStatus.completed, label: 'COMPLETED'),
                  StatusPill(status: EklavyaStatus.failed, label: 'FAILED'),
                  StatusPill(status: EklavyaStatus.pending, label: 'PENDING'),
                  StatusPill(status: EklavyaStatus.info, label: 'INFO'),
                ],
              ),

              // 4. Chips
              _buildSectionHeader('4. Glass Chips'),
              Wrap(
                spacing: EklavyaSpacing.space2,
                runSpacing: EklavyaSpacing.space2,
                children: [
                  GlassFilterChip(
                    label: 'Filterable Physics',
                    selected: _chipSelected,
                    onSelected: (val) => setState(() => _chipSelected = val),
                  ),
                  GlassChip(
                    label: 'Removable Chip',
                    selected: true,
                    onDeleted: () {},
                  ),
                  const GlassChip(
                    label: 'Disabled Chip',
                    enabled: false,
                  ),
                ],
              ),

              // 5. Inputs
              _buildSectionHeader('5. Text Fields'),
              GlassTextField(
                label: 'Student Name',
                controller: _textCtrl,
                hintText: 'Enter name',
                counterText: 'Fixture 1/1',
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              GlassTextField(
                label: 'Password',
                controller: _passCtrl,
                obscureText: true,
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              GlassTextField(
                label: 'Field with Error',
                controller: _errCtrl,
                errorText: 'Verification failed for test input',
              ),

              // 6. Dialogs & Sheets
              _buildSectionHeader('6. Dialogs & Sheets'),
              Wrap(
                spacing: EklavyaSpacing.space3,
                children: [
                  GlassButton(
                    label: 'Open Glass Dialog',
                    kind: GlassButtonKind.secondary,
                    onPressed: () {
                      showGlassDialog(
                        context: context,
                        title: 'Confirm Submission',
                        content: 'Are you sure you want to finish the exam?',
                        confirmLabel: 'Submit Exam',
                        dismissLabel: 'Cancel',
                        barrierDismissible: true,
                      );
                    },
                  ),
                  GlassButton(
                    label: 'Open Bottom Sheet',
                    kind: GlassButtonKind.ghost,
                    onPressed: () {
                      showGlassBottomSheet(
                        context: context,
                        title: 'Exam Instructions',
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: EklavyaSpacing.space4),
                          child: Text(
                            'Read each question carefully before submitting your final answers.',
                            style: TextStyle(color: EklavyaColors.textSecondary),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),

              // 7. Progress
              _buildSectionHeader('7. Progress Bars'),
              const GlassProgress(
                value: 0.65,
                label: 'Determinate Progress (65%)',
              ),
              const SizedBox(height: EklavyaSpacing.space4),
              const GlassProgress(
                value: null,
                label: 'Indeterminate Progress',
              ),

              // 8. Test Question Card
              _buildSectionHeader('8. Test Question Card'),
              TestQuestionCard(
                questionNumber: 1,
                stem: 'Which of the following is the dimensional formula of Planck constant?',
                options: const [
                  '[M L^2 T^-1]',
                  '[M L T^-1]',
                  '[M L^2 T^-2]',
                  '[M L^0 T^-1]',
                ],
                selectedOptionIndex: _selectedQuestionOption,
                onSelectOption: (idx) => setState(() => _selectedQuestionOption = idx),
              ),

              // 9. Result Card
              _buildSectionHeader('9. Result Card'),
              const ResultCard(
                percentage: 78.5,
                score: 235.5,
                totalMarks: 300.0,
                examType: 'JEE_MAIN',
              ),

              // 10. Analysis Card
              _buildSectionHeader('10. Analysis Card'),
              const AnalysisCard(
                title: 'Subject Breakdown',
                rows: [
                  AnalysisRow(topic: 'Physics: Rotational Dynamics', accuracy: 82.0, priority: 'MEDIUM', performance: 'moderate'),
                  AnalysisRow(topic: 'Chemistry: Coordination Compounds', accuracy: 94.0, priority: 'LOW', performance: 'strong'),
                  AnalysisRow(topic: 'Mathematics: Integral Calculus', accuracy: 48.0, priority: 'HIGH', performance: 'weak'),
                ],
              ),

              // 11. Schedule Card
              _buildSectionHeader('11. Schedule Card'),
              const ScheduleCard(
                dayNumber: 14,
                date: 'Wednesday, Nov 12',
                completedHours: 3.5,
                totalHours: 5.0,
                progress: 0.7,
                status: 'active',
                topics: [
                  ScheduleTopic(name: 'Electrostatics Revision', allocatedHours: 2.0, isCompleted: true),
                  ScheduleTopic(name: 'Aldehydes & Ketones Problems', allocatedHours: 1.5, isCompleted: true),
                  ScheduleTopic(name: 'Definite Integrals Practice', allocatedHours: 1.5, isCompleted: false),
                ],
              ),

              // 12. States & Skeletons
              _buildSectionHeader('12. States & Skeleton Loader'),
              const SkeletonLoader(height: 24, width: 200),
              const SizedBox(height: EklavyaSpacing.space2),
              const SkeletonLoader(height: 16),
              const SizedBox(height: EklavyaSpacing.space2),
              const SkeletonLoader(height: 16, width: 280),
              const SizedBox(height: EklavyaSpacing.space4),
              const GlassSurface(
                child: EmptyState(
                  title: 'No Active Tests',
                  message: 'You have completed all scheduled tests for today.',
                  actionLabel: 'Browse Past Tests',
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space4),
              const GlassSurface(
                child: ErrorState(
                  title: 'Failed to Load Schedule',
                  message: 'Connection timed out while fetching daily schedule.',
                  retryLabel: 'Try Again',
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space8),
            ],
          ),
        ),
      ),
    );
  }
}
