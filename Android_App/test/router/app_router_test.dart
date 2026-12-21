import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/core/network/api_client.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session_events.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_model.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';
import 'package:eklavya_app/features/schedule/domain/repositories/schedule_repository.dart';
import 'package:eklavya_app/features/schedule/presentation/providers/schedule_providers.dart';
import 'package:eklavya_app/router/app_router.dart';
import 'package:eklavya_app/router/routes.dart';
import '../helpers/fake_secure_storage.dart';

class _StubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode({'children': [], 'notifications': {}}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const int nowMs = 1730000000000;

  const validParentSession = Session(
    token: 'parent_tok',
    refreshToken: 'parent_ref',
    actorId: 'parent_1',
    displayName: 'Priya Sharma',
    isStudent: false,
    obtainedAtEpochMs: nowMs,
    expiresInSeconds: 3600,
  );

  const validStudentSession = Session(
    token: 'student_tok',
    refreshToken: 'student_ref',
    actorId: 'child_1',
    displayName: 'Aarav Sharma',
    isStudent: true,
    obtainedAtEpochMs: nowMs,
    expiresInSeconds: 3600,
  );

  const expiredParentSession = Session(
    token: 'parent_expired_tok',
    refreshToken: 'parent_expired_ref',
    actorId: 'parent_1',
    isStudent: false,
    obtainedAtEpochMs: nowMs - 7200 * 1000,
    expiresInSeconds: 3600,
  );

  const expiredStudentSession = Session(
    token: 'student_expired_tok',
    refreshToken: 'student_expired_ref',
    actorId: 'child_1',
    isStudent: true,
    obtainedAtEpochMs: nowMs - 7200 * 1000,
    expiresInSeconds: 3600,
  );

  group('RouteRole classification (routes.dart)', () {
    test('maps public, parent, student, and shared routes accurately', () {
      expect(AppRoutes.routeRoleForPath('/welcome'), RouteRole.public);
      expect(AppRoutes.routeRoleForPath('/parent/login'), RouteRole.public);
      expect(AppRoutes.routeRoleForPath('/parent/register'), RouteRole.public);
      expect(AppRoutes.routeRoleForPath('/auth/login-child'), RouteRole.public);
      expect(AppRoutes.routeRoleForPath('/dev/design-system'), RouteRole.public);

      expect(AppRoutes.routeRoleForPath('/parent/dashboard'), RouteRole.parent);
      expect(AppRoutes.routeRoleForPath('/parent/assignments'), RouteRole.parent);
      expect(AppRoutes.routeRoleForPath('/parent/billing'), RouteRole.parent);
      expect(AppRoutes.routeRoleForPath('/parent/subscription'), RouteRole.parent);
      expect(AppRoutes.routeRoleForPath('/parent/children/create'), RouteRole.parent);

      expect(AppRoutes.routeRoleForPath('/child/dashboard'), RouteRole.student);
      expect(AppRoutes.routeRoleForPath('/child/tests/custom/c1/runner'), RouteRole.student);
      expect(AppRoutes.routeRoleForPath('/child/revision'), RouteRole.student);
      expect(AppRoutes.routeRoleForPath('/child/tools'), RouteRole.student);
      expect(AppRoutes.routeRoleForPath('/child/ai-hub'), RouteRole.student);

      expect(AppRoutes.routeRoleForPath('/schedule/day/s1/3'), RouteRole.anyAuthenticated);
    });
  });

  group('Strict Role Guard Matrix (resolveAppRedirect)', () {
    final matrixCases = <({
      String name,
      String uri,
      Session? session,
      Role? activeRole,
      Role? lastExpiredRole,
      String? expectedPath,
      Map<String, String>? expectedQuery,
      bool expectNull,
    })>[
      // 1-6: Unauthenticated → protected routes preserve ?from=
      (
        name: 'unauthenticated + /parent/dashboard -> /parent/login?from=...',
        uri: '/parent/dashboard',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'from': '/parent/dashboard'},
        expectNull: false,
      ),
      (
        name: 'unauthenticated + /parent/reports?child_id=c1 -> /parent/login?from=...',
        uri: '/parent/reports?child_id=c1',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'from': '/parent/reports?child_id=c1'},
        expectNull: false,
      ),
      (
        name: 'unauthenticated + /parent/assignments -> /parent/login?from=...',
        uri: '/parent/assignments',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'from': '/parent/assignments'},
        expectNull: false,
      ),
      (
        name: 'unauthenticated + /parent/billing -> /parent/login?from=...',
        uri: '/parent/billing',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'from': '/parent/billing'},
        expectNull: false,
      ),
      (
        name: 'unauthenticated + /child/dashboard -> /auth/login-child?from=...',
        uri: '/child/dashboard',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: '/auth/login-child',
        expectedQuery: {'from': '/child/dashboard'},
        expectNull: false,
      ),
      (
        name: 'unauthenticated + /child/tests/t1/runner -> /auth/login-child?from=...',
        uri: '/child/tests/t1/runner',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: '/auth/login-child',
        expectedQuery: {'from': '/child/tests/t1/runner'},
        expectNull: false,
      ),
      (
        name: 'unauthenticated + /schedule/day/s1/2 -> /parent/login?from=...',
        uri: '/schedule/day/s1/2',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'from': '/schedule/day/s1/2'},
        expectNull: false,
      ),
      (
        name: 'expired student on shared /schedule/day -> /auth/login-child?from=...',
        uri: '/schedule/day/s1/2',
        session: expiredStudentSession,
        activeRole: Role.child,
        lastExpiredRole: Role.child,
        expectedPath: '/auth/login-child',
        expectedQuery: {'from': '/schedule/day/s1/2'},
        expectNull: false,
      ),

      // 9-14: Cross-role strict isolation (GAP-033)
      (
        name: 'student session + /parent/dashboard -> /parent/login (strict)',
        uri: '/parent/dashboard',
        session: validStudentSession,
        activeRole: Role.child,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'notice': 'parent_role_required'},
        expectNull: false,
      ),
      (
        name: 'student session + /parent/billing -> /parent/login (strict)',
        uri: '/parent/billing',
        session: validStudentSession,
        activeRole: Role.child,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'notice': 'parent_role_required'},
        expectNull: false,
      ),
      (
        name: 'student session + /parent/children/create -> /parent/login (strict)',
        uri: '/parent/children/create',
        session: validStudentSession,
        activeRole: Role.child,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'notice': 'parent_role_required'},
        expectNull: false,
      ),
      (
        name: 'parent session + /child/dashboard -> /auth/login-child (strict)',
        uri: '/child/dashboard',
        session: validParentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: '/auth/login-child',
        expectedQuery: {'notice': 'student_role_required'},
        expectNull: false,
      ),
      (
        name: 'parent session + /child/pyq -> /auth/login-child (strict)',
        uri: '/child/pyq',
        session: validParentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: '/auth/login-child',
        expectedQuery: {'notice': 'student_role_required'},
        expectNull: false,
      ),
      (
        name: 'mismatched Role.parent + isStudent session rejected on /parent/dashboard',
        uri: '/parent/dashboard',
        session: validStudentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: '/parent/login',
        expectedQuery: {'from': '/parent/dashboard'},
        expectNull: false,
      ),

      // 15-20: Authenticated valid routes & login/welcome redirects
      (
        name: 'parent session + /parent/dashboard passes',
        uri: '/parent/dashboard',
        session: validParentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: null,
        expectedQuery: null,
        expectNull: true,
      ),
      (
        name: 'parent session + /parent/login -> /parent/dashboard',
        uri: '/parent/login',
        session: validParentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: '/parent/dashboard',
        expectedQuery: const {},
        expectNull: false,
      ),
      (
        name: 'parent session + /parent/login?from=/parent/goals -> /parent/goals',
        uri: '/parent/login?from=%2Fparent%2Fgoals',
        session: validParentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: '/parent/goals',
        expectedQuery: const {},
        expectNull: false,
      ),
      (
        name: 'parent session + /parent/login?from=https://evil.com rejects open redirect',
        uri: '/parent/login?from=https%3A%2F%2Fevil.com',
        session: validParentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: '/parent/dashboard',
        expectedQuery: const {},
        expectNull: false,
      ),
      (
        name: 'student session + /child/dashboard passes',
        uri: '/child/dashboard',
        session: validStudentSession,
        activeRole: Role.child,
        lastExpiredRole: null,
        expectedPath: null,
        expectedQuery: null,
        expectNull: true,
      ),
      (
        name: 'student session + /auth/login-child -> /child/dashboard',
        uri: '/auth/login-child',
        session: validStudentSession,
        activeRole: Role.child,
        lastExpiredRole: null,
        expectedPath: '/child/dashboard',
        expectedQuery: const {},
        expectNull: false,
      ),
      (
        name: 'student session + /auth/login-child?from=/child/pyq -> /child/pyq',
        uri: '/auth/login-child?from=%2Fchild%2Fpyq',
        session: validStudentSession,
        activeRole: Role.child,
        lastExpiredRole: null,
        expectedPath: '/child/pyq',
        expectedQuery: const {},
        expectNull: false,
      ),
      (
        name: 'parent session + /schedule/day/s1/1 passes',
        uri: '/schedule/day/s1/1',
        session: validParentSession,
        activeRole: Role.parent,
        lastExpiredRole: null,
        expectedPath: null,
        expectedQuery: null,
        expectNull: true,
      ),
      (
        name: 'student session + /schedule/day/s1/1 passes',
        uri: '/schedule/day/s1/1',
        session: validStudentSession,
        activeRole: Role.child,
        lastExpiredRole: null,
        expectedPath: null,
        expectedQuery: null,
        expectNull: true,
      ),

      // 24-27: Public routes & expired tokens
      (
        name: 'public /welcome passes when unauthenticated',
        uri: '/welcome',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: null,
        expectedQuery: null,
        expectNull: true,
      ),
      (
        name: 'public /parent/register passes when unauthenticated',
        uri: '/parent/register',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: null,
        expectedQuery: null,
        expectNull: true,
      ),
      (
        name: 'public /dev/design-system passes when unauthenticated',
        uri: '/dev/design-system',
        session: null,
        activeRole: null,
        lastExpiredRole: null,
        expectedPath: null,
        expectedQuery: null,
        expectNull: true,
      ),
      (
        name: 'expired parent session on /parent/settings -> /parent/login?from=...',
        uri: '/parent/settings',
        session: expiredParentSession,
        activeRole: Role.parent,
        lastExpiredRole: Role.parent,
        expectedPath: '/parent/login',
        expectedQuery: {'from': '/parent/settings'},
        expectNull: false,
      ),
    ];

    for (final tc in matrixCases) {
      test(tc.name, () {
        final result = resolveAppRedirect(
          uri: Uri.parse(tc.uri),
          session: tc.session,
          activeRole: tc.activeRole,
          lastExpiredRole: tc.lastExpiredRole,
          nowEpochMs: nowMs,
        );

        if (tc.expectNull) {
          expect(result, isNull);
        } else {
          expect(result, isNotNull);
          final redirected = Uri.parse(result!);
          expect(redirected.path, tc.expectedPath);
          if (tc.expectedQuery != null) {
            expect(redirected.queryParameters, tc.expectedQuery);
          }
        }
      });
    }
  });

  group('ParentShellPage & resolveParentTabIndex', () {
    test('maps parent locations to shell tabs', () {
      expect(resolveParentTabIndex('/parent/dashboard'), 0);
      expect(resolveParentTabIndex('/parent/reports'), 1);
      expect(resolveParentTabIndex('/parent/results'), 1);
      expect(resolveParentTabIndex('/parent/scheduled-tracker'), 2);
      expect(resolveParentTabIndex('/parent/schedule-test'), 2);
      expect(resolveParentTabIndex('/parent/settings'), 3);
      expect(resolveParentTabIndex('/parent/billing'), 3);
    });

    testWidgets('ParentShellPage renders EklavyaAppShell and navigates between tabs',
        (tester) async {
      final router = GoRouter(
        initialLocation: AppRoutes.parentDashboard,
        routes: [
          ShellRoute(
            builder: (context, state, child) => ParentShellPage(child: child),
            routes: [
              GoRoute(
                path: AppRoutes.parentDashboard,
                builder: (context, state) => const Text('parent-home-body'),
              ),
              GoRoute(
                path: AppRoutes.parentReports,
                builder: (context, state) => const Text('parent-reports-body'),
              ),
              GoRoute(
                path: AppRoutes.parentScheduledTracker,
                builder: (context, state) => const Text('parent-schedule-body'),
              ),
              GoRoute(
                path: AppRoutes.parentSettings,
                builder: (context, state) => const Text('parent-settings-body'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Reports'), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.text('parent-home-body'), findsOneWidget);

      await tester.tap(find.text('Reports'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('parent-reports-body'), findsOneWidget);

      await tester.tap(find.text('More'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Parent Menu'), findsOneWidget);
      await tester.ensureVisible(find.text('Settings'));
      await tester.pump();
      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('parent-settings-body'), findsOneWidget);
    });
  });

  group('appRouterProvider reactive session-expired redirect', () {
    testWidgets(
      'redirects to login when active session is cleared / SessionExpired emitted',
      (tester) async {
        final fakeSecure = FakeSecureStorage();
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = SecureSessionStorage(
          secureStorage: fakeSecure,
          preferences: prefs,
        );
        final dio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'))
          ..httpClientAdapter = _StubAdapter();
        final manager = SessionManagerImpl(storage, refreshDio: dio);

        await manager.saveSession(
          Role.parent,
          Session(
            token: 'live_parent_tok',
            refreshToken: 'live_parent_ref',
            actorId: 'parent_live',
            displayName: 'Priya',
            isStudent: false,
            obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            expiresInSeconds: 3600,
          ),
        );

        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(baseUrl: 'http://10.0.2.2:8000', isRelease: false),
            ),
            secureStorageProvider.overrideWithValue(fakeSecure),
            sharedPreferencesProvider.overrideWithValue(prefs),
            refreshDioProvider.overrideWithValue(dio),
            dioProvider.overrideWithValue(dio),
            sessionManagerProvider.overrideWithValue(manager),
          ],
        );
        addTearDown(container.dispose);

        final router = container.read(appRouterProvider);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Starts at /welcome -> valid parent session redirects to /parent/dashboard
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.parentDashboard,
        );

        // Simulate 401 refresh failure clearing session & emitting SessionExpired
        await manager.clear(Role.parent);
        SessionEventBus.emit(const SessionExpired(Role.parent));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final currentUri = router.routerDelegate.currentConfiguration.uri;
        expect(currentUri.path, AppRoutes.parentLogin);
        expect(currentUri.queryParameters['from'], AppRoutes.parentDashboard);
      },
    );
  });

  group('Shared /schedule/day/:dayNumber role guard & context (Task 8.1 / GAP-033)', () {
    test('classifies short & full /schedule/day paths as anyAuthenticated and resolves role context', () {
      expect(AppRoutes.routeRoleForPath('/schedule/day/3'), RouteRole.anyAuthenticated);
      expect(
        AppRoutes.routeRoleForPath('/schedule/day/sched_1/3'),
        RouteRole.anyAuthenticated,
      );

      expect(
        resolveAppRedirect(
          uri: Uri.parse('/schedule/day/3'),
          session: null,
          activeRole: null,
          nowEpochMs: nowMs,
        ),
        '/parent/login?from=%2Fschedule%2Fday%2F3',
      );
      expect(
        resolveAppRedirect(
          uri: Uri.parse('/schedule/day/3'),
          session: expiredStudentSession,
          activeRole: Role.child,
          lastExpiredRole: Role.child,
          nowEpochMs: nowMs,
        ),
        '/auth/login-child?from=%2Fschedule%2Fday%2F3',
      );
      expect(
        resolveAppRedirect(
          uri: Uri.parse('/schedule/day/3'),
          session: validParentSession,
          activeRole: Role.parent,
          nowEpochMs: nowMs,
        ),
        isNull,
      );
      expect(
        resolveAppRedirect(
          uri: Uri.parse('/schedule/day/3'),
          session: validStudentSession,
          activeRole: Role.child,
          nowEpochMs: nowMs,
        ),
        isNull,
      );

      expect(
        resolveDayDetailIsParent(
          session: validParentSession,
          activeRole: Role.parent,
        ),
        isTrue,
      );
      expect(
        resolveDayDetailIsParent(
          session: validStudentSession,
          activeRole: Role.child,
        ),
        isFalse,
      );
    });

    testWidgets(
      'navigating to /schedule/day/:dayNumber resolves parent viewer vs child completion context',
      (tester) async {
        const sampleSchedule = Schedule(
          scheduleId: 'sch_shared_1',
          studentId: 'child_1',
          analyticsId: 'an_1',
          examType: 'JEE_MAIN',
          examDate: '2026-05-01',
          generatedDate: '2026-12-18',
          totalDays: 10,
          dailyStudyHours: 4.0,
          days: <ScheduleDay>[
            ScheduleDay(
              dayNumber: 3,
              scheduleDate: '2026-12-20',
              totalHours: 3.0,
              topics: <DailyTopic>[
                DailyTopic(
                  topic: 'Electrostatics',
                  subject: 'Physics',
                  priority: 'HIGH',
                  estimatedHours: 3.0,
                ),
              ],
            ),
          ],
        );

        Future<void> verifyRoleNavigation({
          required Role role,
          required Session session,
          required bool expectReadOnlyNotice,
        }) async {
          final fakeSecure = FakeSecureStorage();
          SharedPreferences.setMockInitialValues(<String, Object>{});
          final prefs = await SharedPreferences.getInstance();
          final storage = SecureSessionStorage(
            secureStorage: fakeSecure,
            preferences: prefs,
          );
          final dio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'))
            ..httpClientAdapter = _StubAdapter();
          final manager = SessionManagerImpl(storage, refreshDio: dio);
          await manager.saveSession(role, session);

          final container = ProviderContainer(
            overrides: [
              appConfigProvider.overrideWithValue(
                const AppConfig(baseUrl: 'http://10.0.2.2:8000', isRelease: false),
              ),
              secureStorageProvider.overrideWithValue(fakeSecure),
              sharedPreferencesProvider.overrideWithValue(prefs),
              refreshDioProvider.overrideWithValue(dio),
              dioProvider.overrideWithValue(dio),
              sessionManagerProvider.overrideWithValue(manager),
              scheduleRepositoryProvider.overrideWithValue(
                _DayDetailStubScheduleRepo(sampleSchedule),
              ),
            ],
          );
          addTearDown(container.dispose);

          final router = container.read(appRouterProvider);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp.router(routerConfig: router),
            ),
          );
          await tester.pump();

          router.go('/schedule/day/3?scheduleId=sch_shared_1');
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('Electrostatics'), findsOneWidget);
          if (expectReadOnlyNotice) {
            expect(
              find.text('Study progress is marked by your child directly from their dashboard.'),
              findsOneWidget,
            );
            expect(find.text('Mark Day Complete'), findsNothing);
          } else {
            expect(find.text('Mark Day Complete'), findsOneWidget);
            expect(
              find.text('Study progress is marked by your child directly from their dashboard.'),
              findsNothing,
            );
          }
        }

        await verifyRoleNavigation(
          role: Role.parent,
          session: Session(
            token: 'parent_tok',
            refreshToken: 'parent_ref',
            actorId: 'parent_1',
            displayName: 'Priya Sharma',
            isStudent: false,
            obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            expiresInSeconds: 3600,
          ),
          expectReadOnlyNotice: true,
        );

        await verifyRoleNavigation(
          role: Role.child,
          session: Session(
            token: 'student_tok',
            refreshToken: 'student_ref',
            actorId: 'child_1',
            displayName: 'Aarav Sharma',
            isStudent: true,
            obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            expiresInSeconds: 3600,
          ),
          expectReadOnlyNotice: false,
        );
      },
    );
  });
}

class _DayDetailStubScheduleRepo implements ParentScheduleRepository, ChildScheduleRepository {
  _DayDetailStubScheduleRepo(this._schedule);

  final Schedule _schedule;

  @override
  Future<ApiResult<Schedule>> getSchedule(String scheduleId) async =>
      ApiSuccess<Schedule>(_schedule);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
