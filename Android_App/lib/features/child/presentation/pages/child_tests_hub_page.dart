import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/utils/text_formatter.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/session/session_scope.dart';
import '../../../../router/routes.dart';
import '../../data/dto/child_home_dtos.dart';
import '../providers/child_home_providers.dart';

/// Tests hub (Phase 18): assigned diagnostic tests plus entries into the
/// Custom Test Generator and homework join flow.
class ChildTestsHubPage extends ConsumerStatefulWidget {
  const ChildTestsHubPage({super.key});

  @override
  ConsumerState<ChildTestsHubPage> createState() => _ChildTestsHubPageState();
}

class _ChildTestsHubPageState extends ConsumerState<ChildTestsHubPage> {
  bool _loading = true;
  String? _error;
  List<TestMetadata> _tests = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final sessionManager = ref.read(sessionManagerProvider);
    final childSession = await sessionManager.getSession(Role.child);
    final studentId = childSession?.actorId ??
        (sessionManager.currentSession?.isStudent == true
            ? sessionManager.currentSession?.actorId
            : null);
    if (studentId == null || studentId.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'No active student session found. Please sign in.';
      });
      return;
    }
    final result =
        await ref.read(childHomeRepositoryProvider).getStudentTests(studentId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case ApiSuccess(:final data):
          _tests = data;
          _error = null;
        case ApiFailure(:final error):
          _error = error.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Tests'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(EklavyaSpacing.space4),
              children: [
                // Quick actions
                Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        text: 'Build Custom Test',
                        variant: GlassButtonVariant.primary,
                        icon: Icons.tune_rounded,
                        onPressed: () => context.push(AppRoutes.childCtgStep1),
                      ),
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: GlassButton(
                        text: 'Join Homework',
                        variant: GlassButtonVariant.secondary,
                        icon: Icons.key_rounded,
                        onPressed: () =>
                            context.push(AppRoutes.childHomeworkJoin),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                Text(
                  'Assigned Diagnostic Tests',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                if (_loading)
                  const SkeletonLoader(height: 96, width: double.infinity)
                else if (_error != null)
                  ErrorState(
                    title: 'Unable to Load Tests',
                    message: _error!,
                    onRetry: _load,
                  )
                else if (_tests.isEmpty)
                  const EmptyState(
                    title: 'No Tests Assigned',
                    message:
                        'Your parent has not scheduled any diagnostic tests yet.',
                  )
                else
                  for (final t in _tests)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                      child: GlassCard(
                        padding: const EdgeInsets.all(EklavyaSpacing.space3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    EklavyaTextFormatter.formatExam(t.examType),
                                    style: EklavyaTypography.body.copyWith(
                                      color: EklavyaColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    'ID: ${t.testId}',
                                    style: EklavyaTypography.caption
                                        .copyWith(
                                            color:
                                                EklavyaColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: EklavyaTextFormatter.formatStatus(t.status),
                              type: t.isCompleted
                                  ? StatusPillType.success
                                  : t.isUpcoming
                                      ? StatusPillType.info
                                      : StatusPillType.neutral,
                            ),
                            const SizedBox(width: EklavyaSpacing.space2),
                            if (t.isCompleted)
                              IconButton(
                                icon: const Icon(Icons.insights_rounded,
                                    color: EklavyaColors.primaryVariant),
                                tooltip: 'View results',
                                onPressed: () => context.push(
                                    AppRoutes.childResultsPath(t.testId)),
                              )
                            else if (t.isUpcoming)
                              IconButton(
                                icon: const Icon(Icons.play_arrow_rounded,
                                    color: EklavyaColors.success),
                                tooltip: 'Open instructions',
                                onPressed: () => context.push(
                                    AppRoutes.childTestInstructionsPath(
                                        t.testId)),
                              ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
