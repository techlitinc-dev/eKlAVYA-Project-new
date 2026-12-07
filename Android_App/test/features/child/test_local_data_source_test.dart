import 'package:eklavya_app/features/child/data/datasources/test_local_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('TestLocalDataSource Tests', () {
    late SharedPreferences prefs;
    late TestLocalDataSourceImpl localDataSource;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      localDataSource = TestLocalDataSourceImpl(preferences: prefs);
    });

    test('saveInProgress persists TestProgressBlob and getInProgress restores it accurately', () async {
      final now = DateTime.utc(2026, 11, 2, 10, 0, 0);
      final blob = TestProgressBlob(
        testId: 'test_123',
        answers: {1: 'A', 2: 'B', 3: '42.5'},
        flagged: {2, 3},
        remainingSeconds: 5400,
        updatedAt: now,
      );

      await localDataSource.saveInProgress(blob);

      final restored = await localDataSource.getInProgress('test_123');
      expect(restored, isNotNull);
      expect(restored!.testId, 'test_123');
      expect(restored.answers, {1: 'A', 2: 'B', 3: '42.5'});
      expect(restored.flagged, {2, 3});
      expect(restored.remainingSeconds, 5400);
      expect(restored.updatedAt, now);
    });

    test('clearInProgress removes stored blob', () async {
      final blob = TestProgressBlob(
        testId: 'test_123',
        answers: {1: 'A'},
        flagged: {},
        remainingSeconds: 100,
        updatedAt: DateTime.now(),
      );

      await localDataSource.saveInProgress(blob);
      expect(await localDataSource.getInProgress('test_123'), isNotNull);

      await localDataSource.clearInProgress('test_123');
      expect(await localDataSource.getInProgress('test_123'), isNull);
    });

    test('markSubmitted sets submitted flag and isSubmitted reports true', () async {
      expect(await localDataSource.isSubmitted('test_123'), isFalse);

      await localDataSource.markSubmitted('test_123');
      expect(await localDataSource.isSubmitted('test_123'), isTrue);
    });
  });
}
