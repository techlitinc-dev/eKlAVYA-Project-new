import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/network/api_error.dart';
import '../../domain/models/child_profile.dart';
import '../../domain/repositories/child_repository.dart';

/// Shows a destructive confirmation [GlassDialog] before deleting or unlinking
/// a child profile.
Future<bool> showDeleteChildConfirmDialog(
  BuildContext context, {
  required ChildProfile child,
  String actionLabel = 'Delete',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => GlassDialog(
      title: '$actionLabel Child Profile',
      content:
          'Are you sure you want to ${actionLabel.toLowerCase()} ${child.name}?',
      confirmLabel: actionLabel,
      dismissLabel: 'Cancel',
      isDestructive: true,
      onDismiss: () => Navigator.of(dialogContext).pop(false),
      onConfirm: () => Navigator.of(dialogContext).pop(true),
    ),
  );
  return result == true;
}

/// Validation helper for Task 5.2 child creation and edit forms.
abstract final class ChildProfilesValidators {
  static final RegExp _emailRegExp =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');
  static final RegExp _letterRegExp = RegExp(r'[A-Za-z]');
  static final RegExp _digitRegExp = RegExp(r'[0-9]');

  static String? validateName(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Name is required.';
    if (trimmed.length < 2 || trimmed.length > 100) {
      return 'Name must be between 2 and 100 characters.';
    }
    return null;
  }

  static String? validateAge(int? age) {
    if (age == null || age < 6 || age > 18) {
      return 'Age must be between 6 and 18.';
    }
    return null;
  }

  static String? validateGrade(ChildGradeOption? grade) {
    if (grade == null) {
      return 'Please select a grade/class.';
    }
    return null;
  }

  static String? validateLevel(ChildLevelOption? level) {
    if (level == null) {
      return 'Please select a preparation level.';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty || !_emailRegExp.hasMatch(trimmed)) {
      return 'Please enter a valid student email address.';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final raw = value ?? '';
    if (raw.length < 8 ||
        raw.length > 50 ||
        !_letterRegExp.hasMatch(raw) ||
        !_digitRegExp.hasMatch(raw)) {
      return 'Password must be 8–50 characters with at least one letter and number.';
    }
    return null;
  }

  /// Validates all fields required to create a child profile.
  static Map<String, String> validateCreateForm({
    required String name,
    required int? age,
    required ChildGradeOption? grade,
    required ChildLevelOption? level,
    required String email,
    required String password,
  }) {
    final errors = <String, String>{};
    final nameErr = validateName(name);
    if (nameErr != null) errors['name'] = nameErr;

    final ageErr = validateAge(age);
    if (ageErr != null) errors['age'] = ageErr;

    final gradeErr = validateGrade(grade);
    if (gradeErr != null) errors['grade'] = gradeErr;

    final levelErr = validateLevel(level);
    if (levelErr != null) errors['level'] = levelErr;

    final emailErr = validateEmail(email);
    if (emailErr != null) errors['email'] = emailErr;

    final passwordErr = validatePassword(password);
    if (passwordErr != null) errors['password'] = passwordErr;

    return errors;
  }
}

/// Immutable state managed by [ChildProfilesController].
@immutable
class ChildProfilesState {
  const ChildProfilesState({
    this.isLoading = false,
    this.isRefreshing = false,
    this.isMutating = false,
    this.deletingChildId,
    this.children = const <ChildProfile>[],
    this.error,
    this.fieldErrors = const <String, String>{},
    this.lastCreatedCredentials,
    this.successMessage,
  });

  final bool isLoading;
  final bool isRefreshing;
  final bool isMutating;
  final String? deletingChildId;
  final List<ChildProfile> children;
  final ApiError? error;
  final Map<String, String> fieldErrors;
  final CreateChildResult? lastCreatedCredentials;
  final String? successMessage;

  bool get hasChildren => children.isNotEmpty;

  ChildProfilesState copyWith({
    bool? isLoading,
    bool? isRefreshing,
    bool? isMutating,
    String? Function()? deletingChildId,
    List<ChildProfile>? children,
    ApiError? Function()? error,
    Map<String, String>? fieldErrors,
    CreateChildResult? Function()? lastCreatedCredentials,
    String? Function()? successMessage,
  }) {
    return ChildProfilesState(
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isMutating: isMutating ?? this.isMutating,
      deletingChildId:
          deletingChildId != null ? deletingChildId() : this.deletingChildId,
      children: children ?? this.children,
      error: error != null ? error() : this.error,
      fieldErrors: fieldErrors ?? this.fieldErrors,
      lastCreatedCredentials: lastCreatedCredentials != null
          ? lastCreatedCredentials()
          : this.lastCreatedCredentials,
      successMessage:
          successMessage != null ? successMessage() : this.successMessage,
    );
  }
}

/// Parent-side controller managing child list, pull-to-refresh, validation,
/// optimistic-off CRUD mutations, and confirmation-gated deletion.
class ChildProfilesController extends StateNotifier<ChildProfilesState> {
  ChildProfilesController({
    required ChildRepository repository,
    required String? Function() parentIdReader,
  })  : _repository = repository,
        _parentIdReader = parentIdReader,
        super(const ChildProfilesState());

  final ChildRepository _repository;
  final String? Function() _parentIdReader;

  String? _resolveParentId() {
    final parentId = (_parentIdReader() ?? '').trim();
    if (parentId.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        isMutating: false,
        error: () => const ApiError(
          code: 'UNAUTHENTICATED',
          message: 'Parent session not found. Please log in again.',
          type: ApiErrorType.authentication,
        ),
      );
      return null;
    }
    return parentId;
  }

  /// Loads all linked children for the authenticated parent.
  Future<void> loadChildren() async {
    final parentId = _resolveParentId();
    if (parentId == null) return;

    state = state.copyWith(
      isLoading: true,
      error: () => null,
      successMessage: () => null,
    );

    final result = await _repository.listChildren(parentId: parentId);
    if (!mounted) return;

    result.when(
      success: (items) {
        state = state.copyWith(
          isLoading: false,
          children: List<ChildProfile>.unmodifiable(items),
        );
      },
      failure: (err) {
        state = state.copyWith(
          isLoading: false,
          error: () => err,
        );
      },
    );
  }

  /// Pull-to-refresh action preserving existing children until refresh settles.
  Future<void> refresh() async {
    final parentId = _resolveParentId();
    if (parentId == null) return;

    state = state.copyWith(
      isRefreshing: true,
      error: () => null,
    );

    final result = await _repository.listChildren(parentId: parentId);
    if (!mounted) return;

    result.when(
      success: (items) {
        state = state.copyWith(
          isRefreshing: false,
          children: List<ChildProfile>.unmodifiable(items),
        );
      },
      failure: (err) {
        state = state.copyWith(
          isRefreshing: false,
          error: () => err,
        );
      },
    );
  }

  /// Validates and creates a child account with optimistic-off list insertion.
  Future<CreateChildResult?> createChild({
    required String name,
    required int? age,
    required ChildGradeOption? grade,
    required ChildLevelOption? level,
    ChildExamOption exam = ChildExamOption.jee,
    required String email,
    required String password,
  }) async {
    final validationErrors = ChildProfilesValidators.validateCreateForm(
      name: name,
      age: age,
      grade: grade,
      level: level,
      email: email,
      password: password,
    );

    if (validationErrors.isNotEmpty) {
      state = state.copyWith(
        fieldErrors: validationErrors,
        error: () => null,
      );
      return null;
    }

    final parentId = _resolveParentId();
    if (parentId == null) return null;

    state = state.copyWith(
      isMutating: true,
      error: () => null,
      fieldErrors: const <String, String>{},
      successMessage: () => null,
    );

    final result = await _repository.createChild(
      parentId: parentId,
      name: name,
      age: age!,
      grade: grade!,
      level: level!,
      exam: exam,
      email: email,
      password: password,
    );
    if (!mounted) return null;

    return result.when(
      success: (created) {
        // GAP-030: Only append to list after backend returns valid child_id.
        final updatedList = <ChildProfile>[...state.children, created.profile];
        state = state.copyWith(
          isMutating: false,
          children: List<ChildProfile>.unmodifiable(updatedList),
          lastCreatedCredentials: () => created,
          successMessage: () => 'Student profile created for ${created.profile.name}.',
        );
        return created;
      },
      failure: (err) {
        state = state.copyWith(
          isMutating: false,
          error: () => err,
          fieldErrors: _extractFieldErrors(err),
        );
        return null;
      },
    );
  }

  /// Validates and updates an existing child profile without optimistic changes.
  Future<ChildProfile?> updateChild({
    required String childId,
    required String name,
    required int? age,
    required ChildGradeOption? grade,
    required ChildLevelOption? level,
  }) async {
    final errors = <String, String>{};
    final nameErr = ChildProfilesValidators.validateName(name);
    if (nameErr != null) errors['name'] = nameErr;
    final ageErr = ChildProfilesValidators.validateAge(age);
    if (ageErr != null) errors['age'] = ageErr;
    final gradeErr = ChildProfilesValidators.validateGrade(grade);
    if (gradeErr != null) errors['grade'] = gradeErr;
    final levelErr = ChildProfilesValidators.validateLevel(level);
    if (levelErr != null) errors['level'] = levelErr;

    if (errors.isNotEmpty) {
      state = state.copyWith(fieldErrors: errors, error: () => null);
      return null;
    }

    final parentId = _resolveParentId();
    if (parentId == null) return null;

    state = state.copyWith(
      isMutating: true,
      error: () => null,
      fieldErrors: const <String, String>{},
      successMessage: () => null,
    );

    final result = await _repository.updateChild(
      parentId: parentId,
      childId: childId,
      name: name,
      age: age,
      grade: grade,
      level: level,
    );
    if (!mounted) return null;

    return result.when(
      success: (updated) {
        final next = state.children
            .map((c) => c.childId == childId ? updated : c)
            .toList();
        state = state.copyWith(
          isMutating: false,
          children: List<ChildProfile>.unmodifiable(next),
          successMessage: () => 'Updated ${updated.name}.',
        );
        return updated;
      },
      failure: (err) {
        state = state.copyWith(
          isMutating: false,
          error: () => err,
          fieldErrors: _extractFieldErrors(err),
        );
        return null;
      },
    );
  }

  /// Deletes a child profile ONLY when [confirmed] is true (`GlassDialog` confirm).
  /// Optimistic-off: removes from state only after API success.
  Future<bool> deleteChild({
    required String childId,
    required bool confirmed,
  }) async {
    if (!confirmed) return false;

    final parentId = _resolveParentId();
    if (parentId == null) return false;

    state = state.copyWith(
      isMutating: true,
      deletingChildId: () => childId,
      error: () => null,
      successMessage: () => null,
    );

    final result = await _repository.deleteChild(
      parentId: parentId,
      childId: childId,
    );
    if (!mounted) return false;

    return result.when(
      success: (message) {
        final remaining =
            state.children.where((c) => c.childId != childId).toList();
        state = state.copyWith(
          isMutating: false,
          deletingChildId: () => null,
          children: List<ChildProfile>.unmodifiable(remaining),
          successMessage: () => message,
        );
        return true;
      },
      failure: (err) {
        state = state.copyWith(
          isMutating: false,
          deletingChildId: () => null,
          error: () => err,
        );
        return false;
      },
    );
  }

  /// Unlinks a child profile ONLY when [confirmed] is true.
  Future<bool> unlinkChild({
    required String childId,
    required bool confirmed,
  }) async {
    if (!confirmed) return false;

    final parentId = _resolveParentId();
    if (parentId == null) return false;

    state = state.copyWith(
      isMutating: true,
      deletingChildId: () => childId,
      error: () => null,
      successMessage: () => null,
    );

    final result = await _repository.unlinkChild(
      parentId: parentId,
      childId: childId,
    );
    if (!mounted) return false;

    return result.when(
      success: (message) {
        final remaining =
            state.children.where((c) => c.childId != childId).toList();
        state = state.copyWith(
          isMutating: false,
          deletingChildId: () => null,
          children: List<ChildProfile>.unmodifiable(remaining),
          successMessage: () => message,
        );
        return true;
      },
      failure: (err) {
        state = state.copyWith(
          isMutating: false,
          deletingChildId: () => null,
          error: () => err,
        );
        return false;
      },
    );
  }

  /// Triggers parent-initiated credential reset (`blocked-by-backend` per GAP/F009).
  Future<bool> resetCredentials({required String childId}) async {
    final parentId = _resolveParentId();
    if (parentId == null) return false;

    state = state.copyWith(
      isMutating: true,
      error: () => null,
      successMessage: () => null,
    );

    final result = await _repository.resetCredentials(
      parentId: parentId,
      childId: childId,
    );
    if (!mounted) return false;

    return result.when(
      success: (_) {
        state = state.copyWith(
          isMutating: false,
          successMessage: () => 'Student credentials reset successfully.',
        );
        return true;
      },
      failure: (err) {
        state = state.copyWith(
          isMutating: false,
          error: () => err,
        );
        return false;
      },
    );
  }

  void clearCreatedCredentials() {
    state = state.copyWith(lastCreatedCredentials: () => null);
  }

  void clearFeedback() {
    state = state.copyWith(
      error: () => null,
      successMessage: () => null,
      fieldErrors: const <String, String>{},
    );
  }

  static Map<String, String> _extractFieldErrors(ApiError error) {
    final mapped = <String, String>{};
    final details = error.details;
    if (details is List) {
      for (final item in details) {
        if (item is Map) {
          final loc = item['loc'];
          final msg = item['msg']?.toString();
          if (loc is List && loc.isNotEmpty && msg != null && msg.isNotEmpty) {
            final field = _canonicalField(loc.last.toString());
            if (field != null) mapped[field] = msg;
          }
        }
      }
    } else if (details is Map) {
      for (final entry in details.entries) {
        final field = _canonicalField(entry.key.toString());
        final msg = entry.value?.toString();
        if (field != null && msg != null && msg.isNotEmpty) {
          mapped[field] = msg;
        }
      }
    }
    return mapped;
  }

  static String? _canonicalField(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'name' => 'name',
      'age' => 'age',
      'grade' => 'grade',
      'current_level' || 'level' => 'level',
      'email' || 'username' => 'email',
      'password' => 'password',
      _ => null,
    };
  }
}
