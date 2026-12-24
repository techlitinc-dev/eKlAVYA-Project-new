import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_progress.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/network/api_result.dart';
import '../../data/dto/parent_dtos.dart';
import '../../domain/repositories/parent_repository.dart';
import '../controllers/parent_dashboard_controller.dart';
import '../providers/parent_providers.dart';

/// Supported goal types matching backend parent_models.py:211.
enum GoalTypeOption {
  targetScore('target_score', 'Target Score', '%'),
  dailyHours('daily_hours', 'Daily Hours', 'hrs'),
  topicCompletion('topic_completion', 'Topic Completion', 'topics'),
  testCount('test_count', 'Test Count', 'tests');

  const GoalTypeOption(this.apiValue, this.label, this.unit);
  final String apiValue;
  final String label;
  final String unit;

  static GoalTypeOption fromApi(String value) {
    return GoalTypeOption.values.firstWhere(
      (e) => e.apiValue == value,
      orElse: () => GoalTypeOption.targetScore,
    );
  }
}

/// UI State for GoalsScreen matching text.md §7.8.
class GoalsUiState {
  const GoalsUiState({
    required this.childId,
    this.goals = const [],
    this.isLoading = false,
    this.isSaving = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final String childId;
  final List<Goal> goals;
  final bool isLoading;
  final bool isSaving;
  final bool isOffline;
  final String? errorMessage;

  GoalsUiState copyWith({
    String? childId,
    List<Goal>? goals,
    bool? isLoading,
    bool? isSaving,
    bool? isOffline,
    String? Function()? errorMessage,
  }) {
    return GoalsUiState(
      childId: childId ?? this.childId,
      goals: goals ?? this.goals,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      isOffline: isOffline ?? this.isOffline,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller managing Goals state and backend API mutations.
class GoalsController extends StateNotifier<GoalsUiState> {
  GoalsController({
    required String childId,
    required ParentRepository repository,
  })  : _repository = repository,
        super(GoalsUiState(childId: childId)) {
    loadGoals();
  }

  final ParentRepository _repository;

  GoalsUiState get currentUiState => state;

  Future<void> loadGoals() async {
    if (state.childId.trim().isEmpty) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: () => 'Select a child profile to view and manage goals.',
      );
      return;
    }
    state = state.copyWith(isLoading: true, errorMessage: () => null);

    final result = await _repository.getGoals(state.childId);

    if (result is ApiSuccess<List<Goal>>) {
      state = state.copyWith(
        isLoading: false,
        goals: result.data,
        isOffline: false,
      );
    } else if (result is ApiFailure<List<Goal>>) {
      final isOffline = result.error.code == 'NETWORK_UNAVAILABLE';
      state = state.copyWith(
        isLoading: false,
        isOffline: isOffline,
        errorMessage: () => isOffline ? 'No internet connection.' : result.error.message,
      );
    }
  }

  Future<bool> createGoal({
    required String goalType,
    required double targetValue,
    String? deadline,
  }) async {
    if (state.childId.trim().isEmpty) {
      state = state.copyWith(
        isSaving: false,
        errorMessage: () => 'Child profile not found. Please select a child first.',
      );
      return false;
    }
    state = state.copyWith(isSaving: true, errorMessage: () => null);

    final req = GoalRequest(
      childId: state.childId,
      goalType: goalType,
      targetValue: targetValue,
      deadline: deadline,
    );

    final result = await _repository.createGoal(state.childId, req);

    if (result is ApiSuccess<Goal>) {
      state = state.copyWith(isSaving: false);
      // Refresh goals list from server
      await loadGoals();
      return true;
    } else if (result is ApiFailure<Goal>) {
      state = state.copyWith(
        isSaving: false,
        errorMessage: () => result.error.message,
      );
      return false;
    }
    return false;
  }

  Future<bool> updateGoalStatus({
    required String goalId,
    required String newStatus,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: () => null);

    final req = GoalUpdateRequest(status: newStatus);
    final result = await _repository.updateGoal(state.childId, goalId, req);

    if (result is ApiSuccess<Goal>) {
      state = state.copyWith(isSaving: false);
      await loadGoals();
      return true;
    } else if (result is ApiFailure<Goal>) {
      final msg = result.error.httpStatus == 404
          ? 'This goal no longer exists.'
          : result.error.message;
      state = state.copyWith(
        isSaving: false,
        errorMessage: () => msg,
      );
      await loadGoals();
      return false;
    }
    return false;
  }

  Future<bool> updateGoalTarget({
    required String goalId,
    required double targetValue,
    String? deadline,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: () => null);

    final req = GoalUpdateRequest(
      targetValue: targetValue,
      deadline: deadline,
    );
    final result = await _repository.updateGoal(state.childId, goalId, req);

    if (result is ApiSuccess<Goal>) {
      state = state.copyWith(isSaving: false);
      await loadGoals();
      return true;
    } else if (result is ApiFailure<Goal>) {
      final msg = result.error.httpStatus == 404
          ? 'This goal no longer exists.'
          : result.error.message;
      state = state.copyWith(
        isSaving: false,
        errorMessage: () => msg,
      );
      await loadGoals();
      return false;
    }
    return false;
  }
}

/// Provider family for GoalsController keyed by childId.
final goalsControllerProvider =
    StateNotifierProvider.family<GoalsController, GoalsUiState, String>((ref, childId) {
  final repo = ref.watch(parentRepositoryProvider);
  return GoalsController(childId: childId, repository: repo);
});

/// Goals page specified in Phase 05 text.md §7.8.
class GoalsPage extends ConsumerStatefulWidget {
  const GoalsPage({super.key, required this.childId});

  final String childId;

  @override
  ConsumerState<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends ConsumerState<GoalsPage> {
  String _statusFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final dashboardChildId = ref.watch(parentDashboardControllerProvider).childId;
    final effectiveChildId = widget.childId.trim().isNotEmpty
        ? widget.childId.trim()
        : (dashboardChildId ?? '');
    final state = ref.watch(goalsControllerProvider(effectiveChildId));
    final controller = ref.read(goalsControllerProvider(effectiveChildId).notifier);

    final activeCount = state.goals.where((g) => g.status == 'active').length;
    final completedCount = state.goals.where((g) => g.status == 'completed').length;
    final filteredGoals = switch (_statusFilter) {
      'active' => state.goals.where((g) => g.status == 'active').toList(),
      'completed' => state.goals.where((g) => g.status == 'completed').toList(),
      _ => state.goals,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Goals & Targets'),
        backgroundColor: Colors.transparent,
        foregroundColor: EklavyaColors.textPrimary,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh goals',
            onPressed: state.isLoading ? null : controller.loadGoals,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showGoalSheet(context, controller),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Goal'),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Builder(
            builder: (context) {
              if (state.isLoading && state.goals.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(DesignTokens.spacing16),
                  child: Column(
                    children: [
                      SkeletonLoader(height: 120, borderRadius: 16),
                      SizedBox(height: DesignTokens.spacing16),
                      SkeletonLoader(height: 120, borderRadius: 16),
                      SizedBox(height: DesignTokens.spacing16),
                      SkeletonLoader(height: 120, borderRadius: 16),
                    ],
                  ),
                );
              }

              if (state.errorMessage != null && state.goals.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(DesignTokens.spacing24),
                    child: ErrorState(
                      title: state.isOffline ? 'Offline' : 'Unable to load goals',
                      message: state.errorMessage!,
                      onRetry: controller.loadGoals,
                    ),
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: controller.loadGoals,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    DesignTokens.spacing16,
                    DesignTokens.spacing16,
                    DesignTokens.spacing16,
                    DesignTokens.spacing80, // bottom padding for FAB
                  ),
                  children: [
                    if (state.isOffline) ...[
                      _OfflineBanner(onRetry: controller.loadGoals),
                      const SizedBox(height: DesignTokens.spacing16),
                    ],
                    if (state.errorMessage != null && state.goals.isNotEmpty) ...[
                      GlassCard(
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Colors.redAccent),
                            const SizedBox(width: DesignTokens.spacing8),
                            Expanded(
                              child: Text(
                                state.errorMessage!,
                                style: const TextStyle(
                                  color: EklavyaColors.textPrimary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing12),
                    ],
                    if (state.goals.isEmpty) ...[
                      const SizedBox(height: DesignTokens.spacing48),
                      EmptyState(
                        title: 'No goals set yet',
                        description:
                            'Set study hours, test scores, or topic completion targets to motivate your child.',
                        actionLabel: 'Set First Goal',
                        onAction: () => _showGoalSheet(context, controller),
                      ),
                    ] else ...[
                      _GoalsSummaryBar(
                        total: state.goals.length,
                        active: activeCount,
                        completed: completedCount,
                      ),
                      const SizedBox(height: DesignTokens.spacing12),
                      Wrap(
                        spacing: 8,
                        children: [
                          GlassChip(
                            label: 'All (${state.goals.length})',
                            isSelected: _statusFilter == 'all',
                            onSelected: (_) => setState(() => _statusFilter = 'all'),
                          ),
                          GlassChip(
                            label: 'Active ($activeCount)',
                            isSelected: _statusFilter == 'active',
                            onSelected: (_) => setState(() => _statusFilter = 'active'),
                          ),
                          GlassChip(
                            label: 'Completed ($completedCount)',
                            isSelected: _statusFilter == 'completed',
                            onSelected: (_) => setState(() => _statusFilter = 'completed'),
                          ),
                        ],
                      ),
                      const SizedBox(height: DesignTokens.spacing16),
                      if (filteredGoals.isEmpty)
                        EmptyState(
                          title: 'No $_statusFilter goals',
                          description: 'Switch filters or create a new goal.',
                        )
                      else
                        for (final goal in filteredGoals) ...[
                          _GoalCard(
                            goal: goal,
                            onStatusChange: (status) async {
                              final ok = await controller.updateGoalStatus(
                                goalId: goal.goalId,
                                newStatus: status,
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Goal marked as $status.'
                                        : (controller.currentUiState.errorMessage ??
                                            'Failed to update goal.'),
                                  ),
                                ),
                              );
                            },
                            onEdit: () => _showGoalSheet(context, controller, existingGoal: goal),
                          ),
                          const SizedBox(height: DesignTokens.spacing16),
                        ],
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _showGoalSheet(
    BuildContext context,
    GoalsController controller, {
    Goal? existingGoal,
  }) {
    showGlassBottomSheet(
      context: context,
      title: existingGoal != null ? 'Edit Goal Target' : 'Create New Goal',
      child: _GoalFormSheet(
        controller: controller,
        existingGoal: existingGoal,
      ),
    );
  }
}

class _GoalsSummaryBar extends StatelessWidget {
  const _GoalsSummaryBar({
    required this.total,
    required this.active,
    required this.completed,
  });

  final int total;
  final int active;
  final int completed;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _SummaryMetric(label: 'Total Goals', value: '$total', color: EklavyaColors.textPrimary),
          _SummaryMetric(label: 'In Progress', value: '$active', color: EklavyaColors.primaryStrong),
          _SummaryMetric(label: 'Done', value: '$completed', color: EklavyaColors.emeraldText),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: EklavyaColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.amber),
          const SizedBox(width: DesignTokens.spacing12),
          const Expanded(
            child: Text(
              'You are offline. Showing last cached goals.',
              style: TextStyle(color: EklavyaColors.textPrimary, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.goal,
    required this.onStatusChange,
    required this.onEdit,
  });

  final Goal goal;
  final ValueChanged<String> onStatusChange;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final typeOption = GoalTypeOption.fromApi(goal.goalType);
    final progressRatio = goal.targetValue > 0
        ? (goal.currentValue / goal.targetValue).clamp(0.0, 1.0)
        : 0.0;

    final eklavyaStatus = switch (goal.status) {
      'completed' => EklavyaStatus.completed,
      'failed' => EklavyaStatus.failed,
      'cancelled' => EklavyaStatus.pending,
      _ => EklavyaStatus.inProgress,
    };

    final statusLabel = switch (goal.status) {
      'completed' => 'Completed',
      'failed' => 'Failed',
      'cancelled' => 'Cancelled',
      _ => 'Active',
    };

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  typeOption.label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: EklavyaColors.textPrimary,
                      ),
                ),
              ),
              StatusPill(
                status: eklavyaStatus,
                label: statusLabel,
              ),
              const SizedBox(width: DesignTokens.spacing4),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: EklavyaColors.textSecondary),
                onSelected: (value) {
                  if (value == 'edit') {
                    onEdit();
                  } else {
                    onStatusChange(value);
                  }
                },
                itemBuilder: (context) => [
                  if (goal.status == 'active') ...[
                    const PopupMenuItem(
                      value: 'completed',
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline, color: Colors.green, size: 20),
                          SizedBox(width: 8),
                          Text('Mark Completed'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'cancelled',
                      child: Row(
                        children: [
                          Icon(Icons.cancel_outlined, color: Colors.amber, size: 20),
                          SizedBox(width: 8),
                          Text('Cancel Goal'),
                        ],
                      ),
                    ),
                  ] else ...[
                    const PopupMenuItem(
                      value: 'active',
                      child: Row(
                        children: [
                          Icon(Icons.replay_rounded, color: EklavyaColors.primaryStrong, size: 20),
                          SizedBox(width: 8),
                          Text('Reactivate Goal'),
                        ],
                      ),
                    ),
                  ],
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, color: EklavyaColors.textSecondary, size: 20),
                        SizedBox(width: 8),
                        Text('Edit Target'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: DesignTokens.spacing12),
          GlassProgress(
            value: progressRatio,
            label: 'Progress',
          ),
          const SizedBox(height: DesignTokens.spacing8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${goal.currentValue.toStringAsFixed(1)} / ${goal.targetValue.toStringAsFixed(1)} ${typeOption.unit}',
                style: const TextStyle(
                  color: EklavyaColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (goal.deadline != null && goal.deadline!.isNotEmpty)
                Text(
                  'Due: ${goal.deadline}',
                  style: const TextStyle(
                    color: EklavyaColors.textMuted,
                    fontSize: 12,
                  ),
                )
              else
                const Text(
                  'No deadline',
                  style: TextStyle(
                    color: EklavyaColors.textMuted,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GoalFormSheet extends StatefulWidget {
  const _GoalFormSheet({
    required this.controller,
    this.existingGoal,
  });

  final GoalsController controller;
  final Goal? existingGoal;

  @override
  State<_GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends State<_GoalFormSheet> {
  late GoalTypeOption _selectedType;
  late final TextEditingController _targetController;
  late final TextEditingController _deadlineController;
  String? _targetError;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.existingGoal != null
        ? GoalTypeOption.fromApi(widget.existingGoal!.goalType)
        : GoalTypeOption.targetScore;

    _targetController = TextEditingController(
      text: widget.existingGoal != null
          ? widget.existingGoal!.targetValue.toString()
          : '',
    );
    _deadlineController = TextEditingController(
      text: widget.existingGoal?.deadline ?? '',
    );
  }

  @override
  void dispose() {
    _targetController.dispose();
    _deadlineController.dispose();
    super.dispose();
  }

  void _validateAndSubmit() async {
    final text = _targetController.text.trim();
    final value = double.tryParse(text);

    if (value == null || value <= 0) {
      setState(() {
        _targetError = 'Target value must be greater than 0';
      });
      return;
    }

    if (_selectedType == GoalTypeOption.targetScore && value > 100) {
      setState(() {
        _targetError = 'Target score percentage cannot exceed 100%';
      });
      return;
    }

    setState(() {
      _targetError = null;
      _isSubmitting = true;
    });

    final deadline = _deadlineController.text.trim().isNotEmpty
        ? _deadlineController.text.trim()
        : null;

    bool success = false;
    if (widget.existingGoal != null) {
      success = await widget.controller.updateGoalTarget(
        goalId: widget.existingGoal!.goalId,
        targetValue: value,
        deadline: deadline,
      );
    } else {
      success = await widget.controller.createGoal(
        goalType: _selectedType.apiValue,
        targetValue: value,
        deadline: deadline,
      );
    }

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
    });

    if (success) {
      final msg = widget.existingGoal != null
          ? 'Goal target updated.'
          : 'Goal created!';
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } else {
      final err = widget.controller.currentUiState.errorMessage ?? 'Failed to save goal.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: Colors.redAccent),
      );
    }
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );

    if (picked != null) {
      final formatted =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      _deadlineController.text = formatted;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.existingGoal == null) ...[
            const Text(
              'Select Goal Type',
              style: TextStyle(
                color: EklavyaColors.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: DesignTokens.spacing8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: GoalTypeOption.values.map((type) {
                return GlassChip(
                  label: type.label,
                  isSelected: _selectedType == type,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _selectedType = type);
                    }
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: DesignTokens.spacing16),
          ],
          GlassTextField(
            controller: _targetController,
            label: 'Target Value (${_selectedType.unit})',
            hint: 'e.g. ${_selectedType == GoalTypeOption.targetScore ? "85" : "3"}',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            errorText: _targetError,
          ),
          const SizedBox(height: DesignTokens.spacing16),
          InkWell(
            onTap: _pickDeadline,
            borderRadius: BorderRadius.circular(12),
            child: IgnorePointer(
              child: GlassTextField(
                controller: _deadlineController,
                label: 'Deadline (Optional)',
                hint: 'YYYY-MM-DD',
                suffixIcon: const Icon(Icons.calendar_today_rounded, size: 20),
              ),
            ),
          ),
          const SizedBox(height: DesignTokens.spacing24),
          GlassButton(
            label: widget.existingGoal != null ? 'Update Target' : 'Save Goal',
            isLoading: _isSubmitting,
            onPressed: _isSubmitting ? null : _validateAndSubmit,
          ),
        ],
      ),
    );
  }
}
