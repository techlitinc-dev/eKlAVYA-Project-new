import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/session/session_scope.dart';
import '../../../auth/data/dto/auth_dtos.dart';
import '../../data/dto/onboarding_dtos.dart';
import '../../data/datasources/parent_monitoring_remote_data_source.dart';
import '../../data/dto/parent_dtos.dart';
import '../../domain/repositories/onboarding_repository.dart';
import '../../domain/repositories/parent_repository.dart';
import '../providers/parent_providers.dart';

/// State for the parent dashboard specified in Phase 05 text.md §7.6.
class ParentDashboardUiState {
  const ParentDashboardUiState({
    this.loading = true,
    this.childId,
    this.childName,
    this.overallProgress,
    this.currentStreak,
    this.hoursToday,
    this.hoursWeek,
    this.scheduleStatus,
    this.daysUntilExam,
    this.weakAreas = const [],
    this.upcomingTasks = const [],
    this.recentTestScore,
    this.lastActive,
    this.onboardingComplete,
    this.children = const [],
    this.activeChildId,
    this.isOffline = false,
    this.error,
    // Phase 17 parent monitoring (FR-J10)
    this.attentionFlags = const [],
    this.lockedTopics = const [],
    this.dailySummary,
    this.summaryDate,
    this.summaryLanguage,
    this.isGeneratingSummary = false,
    this.summaryError,
  });

  final bool loading;
  final String? childId;
  final String? childName;
  final double? overallProgress;
  final int? currentStreak;
  final double? hoursToday;
  final double? hoursWeek;
  final String? scheduleStatus;
  final int? daysUntilExam;
  final List<Map<String, dynamic>> weakAreas;
  final List<Map<String, dynamic>> upcomingTasks;
  final double? recentTestScore;
  final String? lastActive;
  final bool? onboardingComplete;
  final List<Map<String, dynamic>> children;
  final String? activeChildId;
  final bool isOffline;
  final String? error;

  // Phase 17 parent monitoring (FR-J10)
  final List<String> attentionFlags;
  final List<String> lockedTopics;
  final String? dailySummary;
  final String? summaryDate;
  final String? summaryLanguage;
  final bool isGeneratingSummary;
  final String? summaryError;

  ParentDashboardUiState copyWith({
    bool? loading,
    String? Function()? childId,
    String? Function()? childName,
    double? Function()? overallProgress,
    int? Function()? currentStreak,
    double? Function()? hoursToday,
    double? Function()? hoursWeek,
    String? Function()? scheduleStatus,
    int? Function()? daysUntilExam,
    List<Map<String, dynamic>>? weakAreas,
    List<Map<String, dynamic>>? upcomingTasks,
    double? Function()? recentTestScore,
    String? Function()? lastActive,
    bool? Function()? onboardingComplete,
    List<Map<String, dynamic>>? children,
    String? Function()? activeChildId,
    bool? isOffline,
    String? Function()? error,
    List<String>? attentionFlags,
    List<String>? lockedTopics,
    String? Function()? dailySummary,
    String? Function()? summaryDate,
    String? Function()? summaryLanguage,
    bool? isGeneratingSummary,
    String? Function()? summaryError,
  }) {
    return ParentDashboardUiState(
      loading: loading ?? this.loading,
      childId: childId != null ? childId() : this.childId,
      childName: childName != null ? childName() : this.childName,
      overallProgress: overallProgress != null ? overallProgress() : this.overallProgress,
      currentStreak: currentStreak != null ? currentStreak() : this.currentStreak,
      hoursToday: hoursToday != null ? hoursToday() : this.hoursToday,
      hoursWeek: hoursWeek != null ? hoursWeek() : this.hoursWeek,
      scheduleStatus: scheduleStatus != null ? scheduleStatus() : this.scheduleStatus,
      daysUntilExam: daysUntilExam != null ? daysUntilExam() : this.daysUntilExam,
      weakAreas: weakAreas ?? this.weakAreas,
      upcomingTasks: upcomingTasks ?? this.upcomingTasks,
      recentTestScore: recentTestScore != null ? recentTestScore() : this.recentTestScore,
      lastActive: lastActive != null ? lastActive() : this.lastActive,
      onboardingComplete:
          onboardingComplete != null ? onboardingComplete() : this.onboardingComplete,
      children: children ?? this.children,
      activeChildId: activeChildId != null ? activeChildId() : this.activeChildId,
      isOffline: isOffline ?? this.isOffline,
      error: error != null ? error() : this.error,
      attentionFlags: attentionFlags ?? this.attentionFlags,
      lockedTopics: lockedTopics ?? this.lockedTopics,
      dailySummary: dailySummary != null ? dailySummary() : this.dailySummary,
      summaryDate: summaryDate != null ? summaryDate() : this.summaryDate,
      summaryLanguage:
          summaryLanguage != null ? summaryLanguage() : this.summaryLanguage,
      isGeneratingSummary: isGeneratingSummary ?? this.isGeneratingSummary,
      summaryError: summaryError != null ? summaryError() : this.summaryError,
    );
  }
}

/// Controller managing parent dashboard state and real endpoint resolution.
class ParentDashboardController extends StateNotifier<ParentDashboardUiState> {
  ParentDashboardController({
    required ParentRepository parentRepo,
    required OnboardingRepository onboardingRepo,
    required SessionManager sessionManager,
    ParentMonitoringRemoteDataSource? monitoring,
  })  : _parentRepo = parentRepo,
        _onboardingRepo = onboardingRepo,
        _sessionManager = sessionManager,
        _monitoring = monitoring,
        super(const ParentDashboardUiState()) {
    _lastParentActorId = _sessionManager.currentSession?.role == Role.parent
        ? _sessionManager.currentSession?.actorId
        : null;
    _sessionSub = _sessionManager.activeSession.listen(_onSessionChanged);
    loadDashboard();
  }

  final ParentRepository _parentRepo;
  final OnboardingRepository _onboardingRepo;
  final SessionManager _sessionManager;
  final ParentMonitoringRemoteDataSource? _monitoring;
  StreamSubscription<Session?>? _sessionSub;
  String? _lastParentActorId;

  // Stored in-memory cache for offline fallback per text.md §12
  ChildDashboard? _cachedDashboard;
  bool? _cachedOnboardingComplete;

  Future<void> _onSessionChanged(Session? session) async {
    if (session != null && session.role == Role.parent) {
      if (_lastParentActorId != session.actorId) {
        _lastParentActorId = session.actorId;
        _cachedDashboard = null;
        _cachedOnboardingComplete = null;
        state = const ParentDashboardUiState();
        await loadDashboard();
      }
      return;
    }

    // Clear cached parent data only if the parent session itself was cleared
    // (preserves isolated parent state when temporarily switching to child).
    final storedParent = await _sessionManager.getSession(Role.parent);
    if (storedParent == null && _lastParentActorId != null) {
      _lastParentActorId = null;
      _cachedDashboard = null;
      _cachedOnboardingComplete = null;
      state = const ParentDashboardUiState(loading: false);
    }
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    super.dispose();
  }

  Future<void> loadDashboard([String? targetChildId]) async {
    state = state.copyWith(loading: true, error: () => null, isOffline: false);

    final parentSession = _sessionManager.currentSession;
    final parentId = parentSession?.actorId;

    if (parentId == null || parentId.isEmpty) {
      state = state.copyWith(
        loading: false,
        error: () => 'Parent session not found. Please log in again.',
      );
      return;
    }

    // Step 1: Fetch all linked children from /api/parent/children
    List<Map<String, dynamic>> children = [];
    final childrenResult = await _parentRepo.getChildren(parentId);
    if (childrenResult is ApiSuccess<List<Map<String, dynamic>>>) {
      children = childrenResult.data;
    }

    // Step 2: Resolve target child ID
    String? resolvedChildId = targetChildId ?? state.activeChildId;
    String? resolvedChildName;

    if (resolvedChildId != null && children.any((c) => (c['child_id'] ?? c['student_id']) == resolvedChildId)) {
      final match = children.firstWhere((c) => (c['child_id'] ?? c['student_id']) == resolvedChildId);
      resolvedChildName = match['name'] as String?;
    } else if (children.isNotEmpty) {
      resolvedChildId = (children.first['child_id'] ?? children.first['student_id']) as String?;
      resolvedChildName = children.first['name'] as String?;
    } else {
      // Fallback to onboarding child resolver if list is empty
      final childResult = await _onboardingRepo.getChild(parentId);
      if (childResult is ApiSuccess<ChildProfileResponse>) {
        final childProfile = childResult.data;
        resolvedChildId = childProfile.childId ?? childProfile.studentId;
        resolvedChildName = childProfile.name;
      } else if (childResult is ApiFailure<ChildProfileResponse>) {
        if (childResult.error.httpStatus == 404) {
          resolvedChildId = null;
        } else if (childResult.error.type == ApiErrorType.network) {
          _handleOffline();
          return;
        }
      }
    }

    // Step 3: Resolve onboarding status
    final statusResult = await _onboardingRepo.getStatus(parentId);
    bool? onboardingComplete;
    if (statusResult is ApiSuccess<OnboardingStatusResponse>) {
      onboardingComplete = statusResult.data.onboardingComplete;
      _cachedOnboardingComplete = onboardingComplete;
    }

    // Step 4: If child exists, load real dashboard
    if (resolvedChildId != null && resolvedChildId.isNotEmpty) {
      final dashResult = await _parentRepo.getDashboard(resolvedChildId);

      if (dashResult is ApiSuccess<ChildDashboard>) {
        final d = dashResult.data;
        _cachedDashboard = d;

        state = state.copyWith(
          loading: false,
          children: children,
          activeChildId: () => resolvedChildId,
          childId: () => resolvedChildId,
          childName: () => d.childName ?? resolvedChildName,
          overallProgress: () => d.overallProgress,
          currentStreak: () => d.currentStreak,
          hoursToday: () => d.hoursStudiedToday,
          hoursWeek: () => d.hoursStudiedWeek,
          scheduleStatus: () => d.scheduleStatus,
          daysUntilExam: () => d.daysUntilExam,
          weakAreas: d.weakAreas,
          upcomingTasks: d.upcomingTasks,
          recentTestScore: () => d.recentTestScore,
          lastActive: () => d.lastActive,
          onboardingComplete: () => onboardingComplete,
          isOffline: false,
        );
        await _loadMonitoring(resolvedChildId);
        return;
      } else if (dashResult is ApiFailure<ChildDashboard>) {
        if (dashResult.error.type == ApiErrorType.network) {
          _handleOffline(childId: resolvedChildId, childName: resolvedChildName);
          return;
        }

        state = state.copyWith(
          loading: false,
          children: children,
          activeChildId: () => resolvedChildId,
          childId: () => resolvedChildId,
          childName: () => resolvedChildName,
          onboardingComplete: () => onboardingComplete,
          error: () => dashResult.error.message,
        );
        return;
      }
    }

    // No child profile linked yet
    state = state.copyWith(
      loading: false,
      children: children,
      activeChildId: () => null,
      childId: () => null,
      childName: () => null,
      onboardingComplete: () => onboardingComplete ?? false,
      isOffline: false,
    );
  }

  /// Phase 17 (FR-J10-1): attention flags + locked topics from
  /// GET /api/hermes/parent/overview.
  Future<void> _loadMonitoring(String childId) async {
    final monitoring = _monitoring;
    if (monitoring == null) return;
    try {
      final overview = await monitoring.getOverview(childId);
      state = state.copyWith(
        attentionFlags: overview.attentionFlags,
        lockedTopics: overview.lockedTopics,
      );
      // Prefetch today's summary if one already exists (non-fatal).
      try {
        final summary = await monitoring.getSummary(childId);
        if (summary.text.isNotEmpty) {
          state = state.copyWith(
            dailySummary: () => summary.text,
            summaryDate: () => summary.date,
            summaryLanguage: () => summary.language,
          );
        }
      } catch (_) {}
    } catch (_) {
      // Monitoring is additive; never fail the dashboard for it.
    }
  }

  /// Phase 17 (FR-J10-2): generate today's bilingual summary, then render it.
  Future<bool> generateDailySummary() async {
    final monitoring = _monitoring;
    final childId = state.childId;
    if (monitoring == null || childId == null || state.isGeneratingSummary) {
      return false;
    }
    state = state.copyWith(isGeneratingSummary: true, summaryError: () => null);
    try {
      await monitoring.generateSummary(childId);
      final summary = await monitoring.getSummary(childId);
      state = state.copyWith(
        isGeneratingSummary: false,
        dailySummary: () => summary.text,
        summaryDate: () => summary.date,
        summaryLanguage: () => summary.language,
      );
      return true;
    } catch (e) {
      String friendlyMsg;
      if (e is DioException) {
        final mapped = ApiErrorMapper.fromDioException(e);
        friendlyMsg = mapped.httpStatus == 403
            ? 'Daily AI Summaries require a Premium plan. Upgrade in Billing to unlock.'
            : mapped.message;
      } else {
        friendlyMsg = 'Could not generate daily summary. Please try again.';
      }
      if (!mounted) return false;
      state = state.copyWith(
        isGeneratingSummary: false,
        summaryError: () => friendlyMsg,
      );
      return false;
    }
  }

  /// Switch the active child on the dashboard.
  Future<void> selectChild(String childId) async {
    await loadDashboard(childId);
  }

  /// Create a new student account linked to this parent (Option A).
  Future<ApiResult<Map<String, dynamic>>> createStudentAccount(
      Map<String, dynamic> data) async {
    final parentSession = _sessionManager.currentSession;
    final parentId = parentSession?.actorId;
    if (parentId == null) {
      return const ApiFailure(
        ApiError(
          code: 'UNAUTHENTICATED',
          message: 'Parent session not found',
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    }

    final res = await _parentRepo.createStudentAccount(parentId, data);
    if (res is ApiSuccess<Map<String, dynamic>>) {
      final newChildId = res.data['child_id'] as String?;
      await loadDashboard(newChildId);
    }
    return res;
  }

  /// Request OTP to link an existing student account (Option B).
  Future<ApiResult<Map<String, dynamic>>> requestStudentLinkOtp(
      String studentEmail) async {
    final parentSession = _sessionManager.currentSession;
    final parentId = parentSession?.actorId;
    if (parentId == null) {
      return const ApiFailure(
        ApiError(
          code: 'UNAUTHENTICATED',
          message: 'Parent session not found',
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    }

    return await _parentRepo.requestStudentLinkOtp(parentId, studentEmail);
  }

  /// Verify OTP and link existing student account (Option B).
  Future<ApiResult<Map<String, dynamic>>> verifyStudentLinkOtp(
      String studentEmail, String otp) async {
    final parentSession = _sessionManager.currentSession;
    final parentId = parentSession?.actorId;
    if (parentId == null) {
      return const ApiFailure(
        ApiError(
          code: 'UNAUTHENTICATED',
          message: 'Parent session not found',
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    }

    final res = await _parentRepo.verifyStudentLinkOtp(parentId, studentEmail, otp);
    if (res is ApiSuccess<Map<String, dynamic>>) {
      final linkedChildId = res.data['child_id'] as String?;
      await loadDashboard(linkedChildId);
    }
    return res;
  }

  /// Unlink student account from parent without deleting account/data.
  Future<ApiResult<Map<String, dynamic>>> unlinkChild(String childId) async {
    final parentSession = _sessionManager.currentSession;
    final parentId = parentSession?.actorId;
    if (parentId == null) {
      return const ApiFailure(
        ApiError(
          code: 'UNAUTHENTICATED',
          message: 'Parent session not found',
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    }

    final res = await _parentRepo.unlinkChild(parentId, childId);
    if (res is ApiSuccess<Map<String, dynamic>>) {
      await loadDashboard();
    }
    return res;
  }

  void _handleOffline({String? childId, String? childName}) {
    if (_cachedDashboard != null) {
      final d = _cachedDashboard!;
      state = state.copyWith(
        loading: false,
        childId: () => d.childId,
        childName: () => d.childName ?? childName,
        overallProgress: () => d.overallProgress,
        currentStreak: () => d.currentStreak,
        hoursToday: () => d.hoursStudiedToday,
        hoursWeek: () => d.hoursStudiedWeek,
        scheduleStatus: () => d.scheduleStatus,
        daysUntilExam: () => d.daysUntilExam,
        weakAreas: d.weakAreas,
        upcomingTasks: d.upcomingTasks,
        recentTestScore: () => d.recentTestScore,
        lastActive: () => d.lastActive,
        onboardingComplete: () => _cachedOnboardingComplete,
        isOffline: true,
      );
    } else {
      state = state.copyWith(
        loading: false,
        childId: () => childId,
        childName: () => childName,
        isOffline: true,
        error: () => 'No internet connection.',
      );
    }
  }
}

final parentDashboardControllerProvider =
    StateNotifierProvider<ParentDashboardController, ParentDashboardUiState>((ref) {
  final parentRepo = ref.watch(parentRepositoryProvider);
  final onboardingRepo = ref.watch(onboardingRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  final monitoring = ref.watch(parentMonitoringRemoteDataSourceProvider);

  return ParentDashboardController(
    parentRepo: parentRepo,
    onboardingRepo: onboardingRepo,
    sessionManager: sessionManager,
    monitoring: monitoring,
  );
});
