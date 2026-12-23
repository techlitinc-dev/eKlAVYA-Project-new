import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/session/session_scope.dart';
import '../../data/dto/child_profile_dtos.dart';
import '../../domain/repositories/child_profile_repository.dart';
import '../providers/child_profile_providers.dart';

/// State for child profile view screen per Phase 06 text.md §10.3 & §11.
@immutable
class ChildProfileViewState {
  const ChildProfileViewState({
    this.isLoading = true,
    this.profile,
    this.isNotFound = false,
    this.errorMessage,
  });

  final bool isLoading;
  final ChildProfileResponse? profile;
  final bool isNotFound;
  final String? errorMessage;

  ChildProfileViewState copyWith({
    bool? isLoading,
    ChildProfileResponse? Function()? profile,
    bool? isNotFound,
    String? Function()? errorMessage,
  }) {
    return ChildProfileViewState(
      isLoading: isLoading ?? this.isLoading,
      profile: profile != null ? profile() : this.profile,
      isNotFound: isNotFound ?? this.isNotFound,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller managing child profile retrieval and state transitions.
class ChildProfileViewController extends StateNotifier<ChildProfileViewState> {
  ChildProfileViewController({
    required ChildProfileRepository repository,
    required SessionManager sessionManager,
  })  : _repository = repository,
        _sessionManager = sessionManager,
        super(const ChildProfileViewState()) {
    loadProfile();
  }

  final ChildProfileRepository _repository;
  final SessionManager _sessionManager;

  Future<void> loadProfile() async {
    state = state.copyWith(
      isLoading: true,
      errorMessage: () => null,
      isNotFound: false,
    );

    final parentSession = await _sessionManager.getSession(Role.parent);
    if (!mounted) return;
    final parentId = parentSession?.actorId ?? _sessionManager.currentSession?.actorId;

    if (parentId == null || parentId.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: () => 'Active parent session not found. Please log in again.',
      );
      return;
    }

    final result = await _repository.getChildProfile(parentId: parentId);
    if (!mounted) return;

    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoading: false,
          profile: () => data,
          isNotFound: false,
          errorMessage: () => null,
        );
      case ApiFailure(:final error):
        if (error.httpStatus == 404) {
          // Treated as empty state per text.md §3: no child yet
          state = state.copyWith(
            isLoading: false,
            profile: () => null,
            isNotFound: true,
            errorMessage: () => null,
          );
        } else {
          state = state.copyWith(
            isLoading: false,
            errorMessage: () => error.message,
          );
        }
    }
  }

  /// Updates local state with the modified profile returned from PUT (E3).
  void setUpdatedProfile(ChildProfileResponse updated) {
    state = state.copyWith(
      profile: () => updated,
      isNotFound: false,
      errorMessage: () => null,
    );
  }

  /// Clears profile state upon successful deletion (E4).
  void clearProfile() {
    state = const ChildProfileViewState(
      isLoading: false,
      isNotFound: true,
      profile: null,
    );
  }
}

/// Riverpod provider for [ChildProfileViewController].
final childProfileViewControllerProvider = StateNotifierProvider.autoDispose<
    ChildProfileViewController, ChildProfileViewState>((ref) {
  final repository = ref.watch(childProfileRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);

  return ChildProfileViewController(
    repository: repository,
    sessionManager: sessionManager,
  );
});
