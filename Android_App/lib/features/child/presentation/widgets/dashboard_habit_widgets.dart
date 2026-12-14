import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/dashboard_habit_dtos.dart';
import '../controllers/child_dashboard_controller.dart';

// ─── J2-3: Exam Countdown Card ──────────────────────────────────────────────

/// Large numeric days-remaining display with the target exam label.
class ExamCountdownCard extends StatelessWidget {
  const ExamCountdownCard({
    super.key,
    required this.daysUntilExam,
    required this.examLabel,
  });

  final int daysUntilExam;
  final String examLabel;

  @override
  Widget build(BuildContext context) {
    final urgent = daysUntilExam <= 7;
    return GlassCard(
      borderColor: urgent
          ? EklavyaColors.warning
          : EklavyaColors.primaryVariant.withAlpha(0x66),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (urgent ? EklavyaColors.warning : EklavyaColors.primary)
                  .withAlpha(0x24),
              border: Border.all(
                color: urgent ? EklavyaColors.warning : EklavyaColors.primary,
              ),
            ),
            child: Center(
              child: Text(
                '$daysUntilExam',
                style: EklavyaTypography.h1.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: EklavyaSpacing.space4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  daysUntilExam <= 1
                      ? 'Exam Tomorrow!'
                      : 'Exam in $daysUntilExam days',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                Text(
                  examLabel,
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.timer_outlined,
            color: EklavyaColors.warning,
            size: 28,
          ),
        ],
      ),
    );
  }
}

// ─── J2-4: Concept Wall Alert Banner ─────────────────────────────────────────

/// Amber banner shown while a micro-topic Concept Wall is active.
class ConceptWallBanner extends StatelessWidget {
  const ConceptWallBanner({
    super.key,
    required this.topicName,
    required this.onResolve,
  });

  final String topicName;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      borderColor: EklavyaColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: EklavyaColors.warning),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  'Concept Wall Active: $topicName',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.warning,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Text(
            'Hermes detected a foundational gap. Complete a short Socratic remediation session to unlock dependent topics.',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            text: 'Resolve with Hermes Mentor',
            variant: GlassButtonVariant.secondary,
            icon: Icons.psychology_alt_rounded,
            onPressed: onResolve,
          ),
        ],
      ),
    );
  }
}

// ─── J2-5: Daily Dose CTA + Sprint Sheet ─────────────────────────────────────

/// Call-to-action card that opens the 5-question sprint bottom sheet.
class DailyDoseCard extends StatelessWidget {
  const DailyDoseCard({
    super.key,
    required this.dose,
    required this.completed,
    required this.onStart,
  });

  final DailyDoseDto? dose;
  final bool completed;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      borderColor: EklavyaColors.warning.withAlpha(0x66),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusPill(
                label: completed ? 'COMPLETED' : 'DAILY DOSE',
                type: completed ? StatusPillType.success : StatusPillType.warning,
              ),
              const Spacer(),
              Text(
                '+${dose?.streakBonusPoints ?? 50} pts',
                style: EklavyaTypography.bodySmall.copyWith(
                  color: EklavyaColors.success,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Text(
            '${dose?.totalQuestions ?? 5} High-Yield Questions Today',
            style: EklavyaTypography.h2.copyWith(
              color: EklavyaColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Text(
            'A 3-minute sprint across ${dose?.questions.map((q) => q.subject).toSet().length ?? 3} subjects to lock in your streak.',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            text: completed ? 'Sprint Submitted — Nice!' : 'Start 5-Question Sprint',
            variant: GlassButtonVariant.primary,
            icon: Icons.bolt_rounded,
            onPressed: completed ? null : onStart,
          ),
        ],
      ),
    );
  }
}

/// Opens the Daily Dose sprint sheet.
Future<void> showDailyDoseSprintSheet(BuildContext context) {
  return showGlassBottomSheet(
    context: context,
    title: 'Daily Dose Sprint',
    child: const _DailyDoseSprintSheet(),
  );
}

class _DailyDoseSprintSheet extends StatefulWidget {
  const _DailyDoseSprintSheet();

  @override
  State<_DailyDoseSprintSheet> createState() => _DailyDoseSprintSheetState();
}

class _DailyDoseSprintSheetState extends State<_DailyDoseSprintSheet> {
  static const _sprintSeconds = 180;
  Timer? _timer;
  int _secondsLeft = _sprintSeconds;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _clock {
    final m = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return _SprintBody(timerExpired: _secondsLeft <= 0, clock: _clock);
  }
}

/// Sheet body driven by the dashboard controller via Riverpod.
class _SprintBody extends ConsumerWidget {
  const _SprintBody({required this.timerExpired, required this.clock});

  final bool timerExpired;
  final String clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(childDashboardControllerProvider);
    final controller = ref.read(childDashboardControllerProvider.notifier);

    final dose = state.dose;
    if (dose == null || dose.questions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(EklavyaSpacing.space4),
        child: Text('No Daily Dose questions are available right now.'),
      );
    }

    final result = state.doseResult;
    if (result != null) {
      return Padding(
        padding: const EdgeInsets.all(EklavyaSpacing.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sprint scored: ${result.correct}/${dose.questions.length} correct',
              style: EklavyaTypography.h2.copyWith(
                color: EklavyaColors.success,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              '+${result.pointsEarned} pts earned • Weekly total: ${result.weeklyPointsTotal}',
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textPrimary,
              ),
            ),
          ],
        ),
      );
    }

    final idx = state.doseQuestionIndex;
    final q = dose.questions[idx];
    final answer = state.doseAnswers[q.id] ?? '';
    final isLast = idx == dose.questions.length - 1;

    return Padding(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Q${idx + 1} of ${dose.questions.length} • ${q.subject}',
                style: EklavyaTypography.bodySmall.copyWith(
                  color: EklavyaColors.primaryVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                timerExpired ? 'Time up!' : clock,
                style: EklavyaTypography.body.copyWith(
                  color: timerExpired ? EklavyaColors.error : EklavyaColors.warning,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          LatexRenderer(
            content: q.statementHtml,
            style: EklavyaTypography.body.copyWith(color: EklavyaColors.textPrimary),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          if (q.type == 'MCQ')
            ...q.options.map(
              (opt) => Padding(
                padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                child: GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  borderColor: answer == opt.key
                      ? EklavyaColors.primary
                      : EklavyaColors.glassBorder,
                  child: InkWell(
                    onTap: () => controller.answerDoseQuestion(q.id, opt.key),
                    child: Row(
                      children: [
                        Text(
                          '${opt.key}. ',
                          style: EklavyaTypography.body.copyWith(
                            fontWeight: FontWeight.bold,
                            color: EklavyaColors.textPrimary,
                          ),
                        ),
                        Expanded(
                          child: LatexRenderer(
                            content: opt.html,
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            TextField(
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(
                hintText: 'Numerical answer',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => controller.answerDoseQuestion(q.id, v),
            ),
          if (state.doseSubmitError != null) ...[
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              state.doseSubmitError!,
              style: EklavyaTypography.bodySmall
                  .copyWith(color: EklavyaColors.error),
            ),
          ],
          const SizedBox(height: EklavyaSpacing.space3),
          Row(
            children: [
              if (idx > 0)
                GlassButton(
                  text: 'Back',
                  variant: GlassButtonVariant.ghost,
                  onPressed: () => controller.goToDoseQuestion(idx - 1),
                ),
              const Spacer(),
              if (!isLast)
                GlassButton(
                  text: 'Next',
                  variant: GlassButtonVariant.secondary,
                  onPressed: () => controller.goToDoseQuestion(idx + 1),
                )
              else
                GlassButton(
                  text: timerExpired ? 'Time Up — Submit' : 'Submit Sprint',
                  variant: GlassButtonVariant.primary,
                  isLoading: state.isSubmittingDose,
                  onPressed: state.isSubmittingDose
                      ? null
                      : () => controller.submitDoseSprint(),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── J2-6: Activity Heatmap ─────────────────────────────────────────────────

/// 7-column monthly consistency heatmap with intensity levels 0–4 and a
/// tap-to-inspect [GlassDialog].
class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({super.key, required this.heatmap});

  final MonthlyHeatmapDto heatmap;

  static const _levels = <Color>[
    Color(0x33FFFFFF), // 0 — empty
    Color(0x6600B894), // 1
    Color(0x9900B894), // 2
    Color(0xCC00B894), // 3
    Color(0xFF00B894), // 4
  ];

  void _showCellDialog(BuildContext context, HeatmapDayDto day) {
    showDialog(
      context: context,
      builder: (ctx) => GlassDialog(
        title: day.date,
        content:
            '${day.solvedCount} questions solved${day.targetMet ? ' • daily target met' : ''}.',
        confirmLabel: 'Close',
        onConfirm: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final target = heatmap.dailyTargetQuestions;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Consistency Heatmap',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                heatmap.month,
                style: EklavyaTypography.bodySmall
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          if (heatmap.days.isEmpty)
            Text(
              'No activity recorded yet — solve questions to light up your month.',
              style: EklavyaTypography.bodySmall
                  .copyWith(color: EklavyaColors.textSecondary),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: EklavyaSpacing.space1,
                crossAxisSpacing: EklavyaSpacing.space1,
                childAspectRatio: 1,
              ),
              itemCount: heatmap.days.length,
              itemBuilder: (context, i) {
                final day = heatmap.days[i];
                final level = day.intensity(target).clamp(0, 4);
                return GestureDetector(
                  onTap: () => _showCellDialog(context, day),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _levels[level],
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: EklavyaColors.glassBorder),
                    ),
                    child: Center(
                      child: Text(
                        '${i + 1}',
                        style: EklavyaTypography.caption.copyWith(
                          color: level >= 3
                              ? Colors.black87
                              : EklavyaColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: EklavyaSpacing.space2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Streak: ${heatmap.currentStreak} days (best ${heatmap.longestStreak})',
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
              Text(
                'Daily target: $target Qs',
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── J2-7: Weekly League Card ────────────────────────────────────────────────

/// League tier badge, current rank, XP total, and the top rankers list.
class WeeklyLeagueCard extends StatelessWidget {
  const WeeklyLeagueCard({super.key, required this.league});

  final LeagueStandingsDto league;

  IconData _tierIcon(String tier) => switch (tier.toLowerCase()) {
        'master' => Icons.emoji_events_rounded,
        'diamond' => Icons.diamond_rounded,
        'platinum' => Icons.workspace_premium_rounded,
        'gold' => Icons.military_tech_rounded,
        'silver' => Icons.shield_rounded,
        _ => Icons.military_tech_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final tier = league.currentLeague;
    return GlassCard(
      borderColor: EklavyaColors.primaryVariant.withAlpha(0x66),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_tierIcon(tier), color: EklavyaColors.warning, size: 28),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  'Weekly $tier League',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              StatusPill(label: tier.toUpperCase(), type: StatusPillType.info),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          Row(
            children: [
              Expanded(
                child: _stat('Rank', '#${league.userRank}'),
              ),
              Expanded(
                child: _stat('Competitors', '${league.totalCompetitors}'),
              ),
              Expanded(
                child: _stat('Weekly XP', '${league.weeklyPoints}'),
              ),
            ],
          ),
          if (league.xpToNextLeague != null) ...[
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              '${league.xpToNextLeague} XP to the next league',
              style: EklavyaTypography.caption
                  .copyWith(color: EklavyaColors.warning),
            ),
          ],
          if (league.topRankers.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            for (final r in league.topRankers.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: EklavyaSpacing.space1),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        '#${r.rank}',
                        style: EklavyaTypography.caption
                            .copyWith(color: EklavyaColors.textSecondary),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        r.name,
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: r.rank == league.userRank
                              ? EklavyaColors.primaryVariant
                              : EklavyaColors.textPrimary,
                          fontWeight: r.rank == league.userRank
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                    Text(
                      '${r.points} XP',
                      style: EklavyaTypography.caption
                          .copyWith(color: EklavyaColors.textSecondary),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: EklavyaTypography.caption
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: EklavyaTypography.h2.copyWith(
              color: EklavyaColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      );
}
