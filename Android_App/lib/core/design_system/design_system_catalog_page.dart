import 'package:material_ui/material_ui.dart';
import 'design_system.dart';

/// Development-only catalog showcasing all Light Lavender Luxury token swatches
/// and every glass component variant & state (debug route `/dev/design-system`).
class DesignSystemCatalogPage extends StatefulWidget {
  const DesignSystemCatalogPage({super.key});

  @override
  State<DesignSystemCatalogPage> createState() => _DesignSystemCatalogPageState();
}

class _DesignSystemCatalogPageState extends State<DesignSystemCatalogPage> {
  final TextEditingController _textCtrl =
      TextEditingController(text: 'Visual fixture sample');
  final TextEditingController _passCtrl =
      TextEditingController(text: 'secret123');
  final TextEditingController _errCtrl =
      TextEditingController(text: 'Invalid input');

  bool _chipSelected = true;
  int _selectedQuestionOption = 1;
  bool _overrideFallback = false;
  String _sortKey = 'subject';
  bool _sortAsc = true;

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
        top: EklavyaSpacing.s6,
        bottom: EklavyaSpacing.s3,
      ),
      child: Text(
        title,
        style: EklavyaTypography.h1.copyWith(
          color: EklavyaColors.primaryStrong,
        ),
      ),
    );
  }

  Widget _buildSwatch(String name, Color color) {
    return Container(
      width: 112,
      padding: const EdgeInsets.all(EklavyaSpacing.s2),
      decoration: BoxDecoration(
        color: EklavyaColors.glassSurfaceStrong,
        borderRadius: EklavyaShapes.borderRadiusM,
        border: Border.all(color: EklavyaColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            height: 28,
            decoration: BoxDecoration(
              color: color,
              borderRadius: EklavyaShapes.borderRadiusS,
              border: Border.all(color: EklavyaColors.glassBorder),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s1),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EklavyaTypography.caption.copyWith(
              fontWeight: FontWeight.w600,
              color: EklavyaColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tableRows = <Map<String, String>>[
      <String, String>{'subject': 'Physics', 'topic': 'Rotational Motion', 'status': 'COMPLETED'},
      <String, String>{'subject': 'Chemistry', 'topic': 'Electrochemistry', 'status': 'IN_PROGRESS'},
    ];
    if (!_sortAsc) {
      tableRows.sort((a, b) => b[_sortKey]!.compareTo(a[_sortKey]!));
    } else {
      tableRows.sort((a, b) => a[_sortKey]!.compareTo(b[_sortKey]!));
    }

    return GlassPageBackground(
      staticOrbs: true,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Eklavya Design System Catalog'),
          backgroundColor: EklavyaColors.glassSurfaceStrong,
          foregroundColor: EklavyaColors.textPrimary,
          elevation: 0,
          actions: <Widget>[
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
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(EklavyaSpacing.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Notice banner
              GlassCard(
                variant: GlassCardVariant.well,
                borderRadius: EklavyaShapes.borderRadiusM,
                padding: const EdgeInsets.all(EklavyaSpacing.s3),
                child: Text(
                  'DEBUG ONLY CATALOG (/dev/design-system): Light Lavender Luxury tokens & component QA.',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.primaryStrong,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

              // 0. Token Swatches
              _buildSectionHeader('0. Light Lavender Token Swatches'),
              Wrap(
                spacing: EklavyaSpacing.s2,
                runSpacing: EklavyaSpacing.s2,
                children: <Widget>[
                  _buildSwatch('primary', EklavyaColors.primary),
                  _buildSwatch('primaryMid', EklavyaColors.primaryMid),
                  _buildSwatch('primaryStrong', EklavyaColors.primaryStrong),
                  _buildSwatch('primaryDeep', EklavyaColors.primaryDeep),
                  _buildSwatch('secondary', EklavyaColors.secondary),
                  _buildSwatch('accentOrchid', EklavyaColors.accentOrchid),
                  _buildSwatch('softPink', EklavyaColors.softPink),
                  _buildSwatch('success', EklavyaColors.success),
                  _buildSwatch('warning', EklavyaColors.warning),
                  _buildSwatch('error', EklavyaColors.error),
                  _buildSwatch('textPrimary', EklavyaColors.textPrimary),
                  _buildSwatch('textSecondary', EklavyaColors.textSecondary),
                ],
              ),

              // 1. Surfaces
              _buildSectionHeader('1. Glass Surfaces'),
              const GlassSurface(
                padding: EdgeInsets.all(EklavyaSpacing.s4),
                child: Text(
                  'Default Glass Surface (pearl-white translucent with backdrop blur, highlight, and border)',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              const GlassCard(
                variant: GlassCardVariant.standard,
                child: Text(
                  'GlassCard Standard',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              const GlassCard(
                variant: GlassCardVariant.strong,
                child: Text(
                  'GlassCard Strong',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              const GlassCard(
                variant: GlassCardVariant.well,
                child: Text(
                  'GlassCard Well',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              const GlassCard(
                variant: GlassCardVariant.soft3d,
                child: Text(
                  'GlassCard Soft 3D',
                  style: TextStyle(color: EklavyaColors.textPrimary),
                ),
              ),

              // 2. Buttons
              _buildSectionHeader('2. Glass Buttons'),
              Wrap(
                spacing: EklavyaSpacing.s3,
                runSpacing: EklavyaSpacing.s3,
                children: <Widget>[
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
                spacing: EklavyaSpacing.s2,
                runSpacing: EklavyaSpacing.s2,
                children: <Widget>[
                  StatusPill(type: StatusPillType.success, label: 'SUCCESS'),
                  StatusPill(type: StatusPillType.warning, label: 'WARNING'),
                  StatusPill(type: StatusPillType.error, label: 'ERROR'),
                  StatusPill(type: StatusPillType.info, label: 'INFO'),
                  StatusPill(type: StatusPillType.neutral, label: 'NEUTRAL'),
                  StatusPill(status: EklavyaStatus.inProgress, label: 'IN PROGRESS'),
                ],
              ),

              // 4. Chips
              _buildSectionHeader('4. Glass Chips'),
              Wrap(
                spacing: EklavyaSpacing.s2,
                runSpacing: EklavyaSpacing.s2,
                children: <Widget>[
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
                prefixIcon: Icons.person_outline,
                counterText: 'Fixture 1/1',
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              GlassTextField(
                label: 'Password',
                controller: _passCtrl,
                obscureText: true,
                prefixIcon: Icons.lock_outline,
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              GlassTextField(
                label: 'Field with Error',
                controller: _errCtrl,
                errorText: 'Verification failed for test input',
              ),

              // 6. Dialogs & Sheets
              _buildSectionHeader('6. Dialogs & Sheets'),
              Wrap(
                spacing: EklavyaSpacing.s3,
                runSpacing: EklavyaSpacing.s2,
                children: <Widget>[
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
                          padding: EdgeInsets.symmetric(vertical: EklavyaSpacing.s4),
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
              const SizedBox(height: EklavyaSpacing.s4),
              const GlassProgress(
                value: null,
                label: 'Indeterminate Progress',
              ),
              const SizedBox(height: EklavyaSpacing.s4),
              const Align(
                alignment: Alignment.centerLeft,
                child: GlassProgress.circular(value: 0.75, label: 'Circular'),
              ),

              // 8. Test Question Card
              _buildSectionHeader('8. Test Question Card'),
              TestQuestionCard(
                questionNumber: 1,
                stem: 'Which of the following is the dimensional formula of Planck constant?',
                options: const <String>[
                  '[M L^2 T^-1]',
                  '[M L T^-1]',
                  '[M L^2 T^-2]',
                  '[M L^0 T^-1]',
                ],
                selectedOptionIndex: _selectedQuestionOption,
                onSelectOption: (idx) =>
                    setState(() => _selectedQuestionOption = idx),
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
                rows: <AnalysisRow>[
                  AnalysisRow(
                    topic: 'Physics: Rotational Dynamics',
                    accuracy: 82.0,
                    priority: 'MEDIUM',
                    performance: 'moderate',
                  ),
                  AnalysisRow(
                    topic: 'Chemistry: Coordination Compounds',
                    accuracy: 94.0,
                    priority: 'LOW',
                    performance: 'strong',
                  ),
                  AnalysisRow(
                    topic: 'Mathematics: Integral Calculus',
                    accuracy: 48.0,
                    priority: 'HIGH',
                    performance: 'weak',
                  ),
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
                topics: <ScheduleTopic>[
                  ScheduleTopic(
                    name: 'Electrostatics Revision',
                    allocatedHours: 2.0,
                    isCompleted: true,
                  ),
                  ScheduleTopic(
                    name: 'Aldehydes & Ketones Problems',
                    allocatedHours: 1.5,
                    isCompleted: true,
                  ),
                  ScheduleTopic(
                    name: 'Definite Integrals Practice',
                    allocatedHours: 1.5,
                    isCompleted: false,
                  ),
                ],
              ),

              // 12. States, DataTable & LaTeX
              _buildSectionHeader('12. States, DataTable & LaTeX'),
              const SkeletonLoader(height: 24, width: 200),
              const SizedBox(height: EklavyaSpacing.s2),
              const SkeletonLoader(height: 16),
              const SizedBox(height: EklavyaSpacing.s4),
              GlassDataTable<Map<String, String>>(
                caption: 'Sample syllabus table',
                sortKey: _sortKey,
                sortAscending: _sortAsc,
                onSort: (k) => setState(() {
                  if (_sortKey == k) {
                    _sortAsc = !_sortAsc;
                  } else {
                    _sortKey = k;
                    _sortAsc = true;
                  }
                }),
                columns: <EklavyaDataColumn<Map<String, String>>>[
                  EklavyaDataColumn<Map<String, String>>(
                    key: 'subject',
                    header: 'Subject',
                    sortable: true,
                    cellBuilder: (r) => Text(r['subject']!),
                  ),
                  EklavyaDataColumn<Map<String, String>>(
                    key: 'topic',
                    header: 'Topic',
                    width: 180,
                    cellBuilder: (r) => Text(r['topic']!),
                  ),
                  EklavyaDataColumn<Map<String, String>>(
                    key: 'status',
                    header: 'Status',
                    width: 170,
                    cellBuilder: (r) => Align(
                      alignment: Alignment.centerLeft,
                      child: StatusPill(
                        type: r['status'] == 'COMPLETED'
                            ? StatusPillType.success
                            : StatusPillType.info,
                        label: r['status']!,
                      ),
                    ),
                  ),
                ],
                rows: tableRows,
              ),
              const SizedBox(height: EklavyaSpacing.s4),
              const GlassCard(
                child: LatexRenderer(
                  content:
                      r'Gauss law: $\Phi_E = \frac{q}{\varepsilon_0}$ and $$E = mc^2$$',
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s4),
              const GlassCard(
                child: EmptyState(
                  title: 'No Active Tests',
                  message: 'You have completed all scheduled tests for today.',
                  actionLabel: 'Browse Past Tests',
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s4),
              const GlassCard(
                child: ErrorState(
                  title: 'Failed to Load Schedule',
                  message: 'Connection timed out while fetching daily schedule.',
                  retryLabel: 'Try Again',
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s8),
            ],
          ),
        ),
      ),
    );
  }
}
