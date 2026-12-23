/// Shared text, enum-label, and date formatting helpers for Eklavya UI.
///
/// Ensures raw backend identifiers (e.g. `jee_main`, `not_started`,
/// `high_yield`, `motion_in_1d`) and ISO timestamps render as clean,
/// human-readable strings across all student and parent screens.
abstract final class EklavyaTextFormatter {
  static const Map<String, String> _examAliases = {
    'jee_main': 'JEE Main',
    'jee main': 'JEE Main',
    'jeemain': 'JEE Main',
    'jee_advanced': 'JEE Advanced',
    'jee advanced': 'JEE Advanced',
    'jee_adv': 'JEE Advanced',
    'jee adv': 'JEE Advanced',
    'neet': 'NEET-UG',
    'neet_ug': 'NEET-UG',
    'neet ug': 'NEET-UG',
    'mht_cet': 'MHT-CET',
    'mht cet': 'MHT-CET',
    'mhtcet': 'MHT-CET',
  };

  static const Map<String, String> _statusAliases = {
    'not_started': 'Not Started',
    'in_progress': 'In Progress',
    'completed': 'Completed',
    'submitted': 'Submitted',
    'active': 'Active',
    'pending': 'Pending',
    'scheduled': 'Scheduled',
    'cancelled': 'Cancelled',
    'canceled': 'Cancelled',
    'expired': 'Expired',
    'missed': 'Missed',
    'on_track': 'On Track',
    'ahead': 'Ahead',
    'behind': 'Behind',
    'verified': 'Verified',
    'paid': 'Paid',
    'failed': 'Failed',
    'due': 'Due',
    'correct': 'Correct',
    'incorrect': 'Incorrect',
    'unattempted': 'Unattempted',
    'skipped': 'Skipped',
  };

  static const Set<String> _upperAcronyms = {
    'jee',
    'neet',
    'mht',
    'cet',
    'pyq',
    'nta',
    'cbt',
    'ncert',
    'ai',
    'mcq',
    'nat',
    'pdf',
    'otp',
    'id',
    'ug',
    'pg',
    '1d',
    '2d',
    '3d',
  };

  static const Set<String> _lowercaseWords = {
    'of',
    'and',
    'in',
    'the',
    'for',
    'to',
    'by',
    'with',
    'on',
    'at',
  };

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Formats exam identifiers like `jee_main` -> `JEE Main`, `mht_cet` -> `MHT-CET`.
  static String formatExam(String? raw, {String fallback = '—'}) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return fallback;
    final key = trimmed.toLowerCase().replaceAll('-', '_');
    return _examAliases[key] ??
        _examAliases[trimmed.toLowerCase()] ??
        formatLabel(trimmed, fallback: fallback);
  }

  /// Formats status tokens like `not_started` -> `Not Started`.
  static String formatStatus(String? raw, {String fallback = '—'}) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return fallback;
    final key = trimmed.toLowerCase().replaceAll(' ', '_').replaceAll('-', '_');
    return _statusAliases[key] ?? formatLabel(trimmed, fallback: fallback);
  }

  /// Formats snake_case / kebab-case / lowercase labels into clean Title Case.
  static String formatLabel(String? raw, {String fallback = '—'}) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return fallback;

    final normalized = trimmed
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (normalized.isEmpty) return fallback;

    final words = normalized.split(' ');
    final out = <String>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (w.isEmpty) continue;
      final lower = w.toLowerCase();
      if (_upperAcronyms.contains(lower)) {
        out.add(lower.toUpperCase());
      } else if (i > 0 && _lowercaseWords.contains(lower)) {
        out.add(lower);
      } else if (w.length == 1) {
        out.add(w.toUpperCase());
      } else {
        out.add('${w[0].toUpperCase()}${lower.substring(1)}');
      }
    }
    return out.isEmpty ? fallback : out.join(' ');
  }

  /// Formats ISO date strings into `22 Dec 2026` (or `22 Dec 2026, 2:30 PM`).
  static String formatDate(
    String? raw, {
    bool includeTime = false,
    String fallback = '—',
  }) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return fallback;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return trimmed;

    final dt = trimmed.contains('T') ? parsed.toLocal() : parsed;
    final datePart = '${dt.day} ${_months[dt.month - 1]} ${dt.year}';
    if (!includeTime) return datePart;

    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$datePart, $hour12:$minute $amPm';
  }
}
