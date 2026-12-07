/// Validation rules for child profile creation and editing per Phase 06 text.md §9.
abstract final class ChildProfileValidators {
  static final RegExp _usernameRegex = RegExp(r'^[a-zA-Z0-9_@.]+$');
  static final RegExp _letterRegex = RegExp(r'[a-zA-Z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');

  /// Validates child's full name: 2–100 characters after trim, non-blank.
  static String? validateName(String? value) {
    if (value == null) return 'Name must be 2–100 characters';
    final trimmed = value.trim();
    if (trimmed.length < 2 || trimmed.length > 100) {
      return 'Name must be 2–100 characters';
    }
    return null;
  }

  /// Validates child's age: integer between 14 and 19 inclusive.
  static String? validateAge(dynamic value) {
    if (value == null) return 'Age must be between 14 and 19';
    final int? parsed = (value is int) ? value : int.tryParse(value.toString().trim());
    if (parsed == null || parsed < 14 || parsed > 19) {
      return 'Age must be between 14 and 19';
    }
    return null;
  }

  /// Validates child's grade: integer between 9 and 12 inclusive.
  static String? validateGrade(dynamic value) {
    if (value == null) return 'Grade must be between 9 and 12';
    final int? parsed = (value is int) ? value : int.tryParse(value.toString().trim());
    if (parsed == null || parsed < 9 || parsed > 12) {
      return 'Grade must be between 9 and 12';
    }
    return null;
  }

  /// Validates learning level: beginner, intermediate, or advanced.
  static String? validateLevel(String? value) {
    if (value == null || !const ['beginner', 'intermediate', 'advanced'].contains(value)) {
      return 'Please select a learning level';
    }
    return null;
  }

  /// Validates child's login username: 3–30 characters after trim; letters, digits, _, @, .
  static String? validateUsername(String? value) {
    if (value == null) return '3–30 characters; letters, numbers, _ @ . only';
    final trimmed = value.trim();
    if (trimmed.length < 3 || trimmed.length > 30) {
      return '3–30 characters; letters, numbers, _ @ . only';
    }
    if (!_usernameRegex.hasMatch(trimmed)) {
      return '3–30 characters; letters, numbers, _ @ . only';
    }
    return null;
  }

  /// Validates child's login password: 8–50 characters, at least one letter and one number.
  static String? validatePassword(String? value) {
    if (value == null) {
      return '8–50 characters with at least one letter and one number';
    }
    if (value.length < 8 || value.length > 50) {
      return '8–50 characters with at least one letter and one number';
    }
    if (!_letterRegex.hasMatch(value) || !_digitRegex.hasMatch(value)) {
      return '8–50 characters with at least one letter and one number';
    }
    return null;
  }
}
