/// Validation rules for exam selection and subject preferences per Phase 08 text.md §3 & §7.
class ExamValidators {
  const ExamValidators._();

  /// Canonical subject sets required for each exam type.
  static const Map<String, List<String>> requiredSubjectsByExam = {
    'JEE_MAIN': ['Physics', 'Chemistry', 'Mathematics'],
    'JEE_ADVANCED': ['Physics', 'Chemistry', 'Mathematics'],
    'JEE_COMBO': ['Physics', 'Chemistry', 'Mathematics'],
    'NEET': ['Physics', 'Chemistry', 'Biology'],
    'MHT_CET': ['Physics', 'Chemistry', 'Mathematics'],
  };

  /// Returns canonical subjects for the given exam type.
  static List<String> getSubjectsForExam(String examType) {
    return requiredSubjectsByExam[examType] ?? const [];
  }

  /// Validates exam type against supported entrance exam types.
  static String? validateExamType(String? examType) {
    if (examType == null || examType.trim().isEmpty) {
      return 'Exam type is required';
    }
    if (!requiredSubjectsByExam.containsKey(examType)) {
      return 'Invalid exam type: \'$examType\'. Must be one of: ${requiredSubjectsByExam.keys.join(', ')}';
    }
    return null;
  }

  /// Validates target exam date is in the future and at least 30 days ahead.
  static String? validateExamDate(DateTime? examDate, [DateTime? nowOverride]) {
    if (examDate == null) {
      return 'Target exam date is required';
    }

    final now = nowOverride ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(examDate.year, examDate.month, examDate.day);

    if (!target.isAfter(today)) {
      return 'Exam date must be in the future';
    }

    final days = target.difference(today).inDays;
    if (days < 30) {
      return 'Exam date must be at least 30 days in the future';
    }

    return null;
  }

  /// Validates subject weightages:
  /// 1. Exact match of subjects for the specified exam type.
  /// 2. All weightages non-negative.
  /// 3. Total weightages sum to exactly 100.
  static String? validateSubjectPreferences(
    String examType,
    Map<String, int> preferences,
  ) {
    final expectedSubjects = requiredSubjectsByExam[examType];
    if (expectedSubjects == null) {
      return 'Unknown exam type: $examType';
    }

    final expectedSet = expectedSubjects.toSet();
    final actualSet = preferences.keys.toSet();

    if (actualSet.length != expectedSet.length || !actualSet.containsAll(expectedSet)) {
      final sortedExpected = expectedSubjects.toList()..sort();
      final sortedActual = preferences.keys.toList()..sort();
      return 'Invalid subjects for $examType. Expected: ${sortedExpected.join(', ')}. Got: ${sortedActual.join(', ')}';
    }

    // Check non-negative
    for (final entry in preferences.entries) {
      if (entry.value < 0) {
        return 'Subject weightage cannot be negative. ${entry.key}: ${entry.value}';
      }
    }

    // Check sum == 100
    final total = preferences.values.fold<int>(0, (sum, val) => sum + val);
    if (total != 100) {
      return 'Subject weightages must sum to 100. Current total: $total';
    }

    return null;
  }
}
