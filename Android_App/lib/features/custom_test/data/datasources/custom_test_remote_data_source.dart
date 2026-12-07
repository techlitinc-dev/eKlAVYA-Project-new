import 'package:dio/dio.dart';
import '../dtos/ctg_dtos.dart';

/// Remote data source for the Phase 13 Custom Test Generator (J5).
abstract interface class CustomTestRemoteDataSource {
  /// GET `/api/custom-test/build/step1` — exam + subject catalog.
  Future<CtgStep1ResponseDto> getStep1Options();

  /// POST `/api/custom-test/build/step2` — chapters for the selection.
  Future<CtgStep2ResponseDto> getStep2Chapters({
    required String examId,
    required List<String> subjectIds,
  });

  /// POST `/api/custom-test/generate` — synthesize the full test payload.
  Future<CtgGeneratedTestDto> generateTest({
    required String examId,
    required List<String> subjectIds,
    required List<CtgChapterAllocation> chapterAllocations,
    required int durationMinutes,
    String? title,
    String? difficulty,
  });

  /// POST `/api/custom-test/submit` — grade the attempt.
  Future<CtgSubmitResultDto> submitTest({
    required String testId,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  });

  /// GET `/api/custom-test/analysis/{testId}` — report card.
  Future<CtgAnalysisDto> getAnalysis(String testId);

  /// GET `/api/assignment/student/id/{code}` — validate + fetch homework.
  Future<HomeworkAssignmentDto> getAssignment(String code);

  /// POST `/api/assignment/student/id/{code}/submit` — grade + classroom rank.
  Future<HomeworkSubmitResultDto> submitAssignment({
    required String code,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  });
}

class CustomTestRemoteDataSourceImpl implements CustomTestRemoteDataSource {
  CustomTestRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<CtgStep1ResponseDto> getStep1Options() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/api/custom-test/build/step1');
    return CtgStep1ResponseDto.fromJson(response.data ?? const {});
  }

  @override
  Future<CtgStep2ResponseDto> getStep2Chapters({
    required String examId,
    required List<String> subjectIds,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/custom-test/build/step2',
      data: {'examId': examId, 'subjectIds': subjectIds},
    );
    return CtgStep2ResponseDto.fromJson(response.data ?? const {});
  }

  @override
  Future<CtgGeneratedTestDto> generateTest({
    required String examId,
    required List<String> subjectIds,
    required List<CtgChapterAllocation> chapterAllocations,
    required int durationMinutes,
    String? title,
    String? difficulty,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/custom-test/generate',
      data: {
        'examId': examId,
        if (title != null) 'title': title,
        'subjectIds': subjectIds,
        'chapterAllocations': [for (final a in chapterAllocations) a.toJson()],
        'durationMinutes': durationMinutes,
        if (difficulty != null) 'difficulty': difficulty,
      },
    );
    return CtgGeneratedTestDto.fromJson(response.data ?? const {});
  }

  @override
  Future<CtgSubmitResultDto> submitTest({
    required String testId,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/custom-test/submit',
      data: {
        'testId': testId,
        'timeTakenSeconds': timeTakenSeconds,
        'responses': [for (final r in responses) r.toJson()],
      },
    );
    return CtgSubmitResultDto.fromJson(response.data ?? const {});
  }

  @override
  Future<CtgAnalysisDto> getAnalysis(String testId) async {
    final response = await _dio
        .get<Map<String, dynamic>>('/api/custom-test/analysis/$testId');
    return CtgAnalysisDto.fromJson(response.data ?? const {});
  }

  @override
  Future<HomeworkAssignmentDto> getAssignment(String code) async {
    final response = await _dio
        .get<Map<String, dynamic>>('/api/assignment/student/id/$code');
    return HomeworkAssignmentDto.fromJson(response.data ?? const {});
  }

  @override
  Future<HomeworkSubmitResultDto> submitAssignment({
    required String code,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/assignment/student/id/$code/submit',
      data: {
        'timeTakenSeconds': timeTakenSeconds,
        'responses': [for (final r in responses) r.toJson()],
      },
    );
    return HomeworkSubmitResultDto.fromJson(response.data ?? const {});
  }
}
