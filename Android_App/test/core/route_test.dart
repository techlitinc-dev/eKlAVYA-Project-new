import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/router/routes.dart';

void main() {
  group('Route Contracts (text.md §6.2)', () {
    test('route path constants match specification verbatim', () {
      expect(AppRoutes.loginParent, '/auth/login-parent');
      expect(AppRoutes.registerParent, '/auth/register-parent');
      expect(AppRoutes.loginChild, '/auth/login-child');

      expect(AppRoutes.parentDashboard, '/parent/dashboard');
      expect(AppRoutes.parentChildProfile, '/parent/child-profile');
      expect(AppRoutes.parentScheduleTest, '/parent/schedule-test');
      expect(AppRoutes.parentResults, '/parent/results');

      expect(AppRoutes.childDashboard, '/child/dashboard');
      expect(AppRoutes.childTestList, '/child/tests');
      expect(AppRoutes.childTestTaking, '/child/tests/:testId');
      expect(AppRoutes.childResults, '/child/results/:testId');
      expect(AppRoutes.childSchedule, '/child/schedule');
    });

    test('parameterized path builders inject dynamic IDs without hardcoded values', () {
      expect(
        AppRoutes.childTestTakingPath('test_diag_987'),
        '/child/tests/test_diag_987',
      );
      expect(
        AppRoutes.childResultsPath('test_diag_987'),
        '/child/results/test_diag_987',
      );
      expect(
        AppRoutes.parentResultsPath('report_xyz'),
        '/parent/results?analyticsId=report_xyz',
      );
      expect(
        AppRoutes.parentResultsPath(null),
        '/parent/results',
      );
      expect(
        AppRoutes.childSchedulePath('sched_456'),
        '/child/schedule?scheduleId=sched_456',
      );
    });
  });
}

