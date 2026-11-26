import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'api_client.dart';

class TeacherProvider {
  final ApiClient _api;

  TeacherProvider(this._api);

  Future<Response> getCourses() {
    return _api.get('/teacher/courses');
  }

  Future<Response> getDashboard({int days = 30}) {
    return _api.get('/teacher/dashboard', queryParameters: {'days': days});
  }

  Future<Response> getCourseById(int id) {
    return _api.get('/teacher/courses/$id');
  }

  Future<Response> coursePurchasers(int courseId) {
    return _api.get('/teacher/courses/$courseId/purchases', queryParameters: {'limit': 100});
  }

  Future<Response> updateCourseDescription(int id, String description) {
    return _api.patch('/teacher/courses/$id', data: {'description': description});
  }

  Future<Response> getCourseLectures(int courseId) {
    return _api.get('/teacher/courses/$courseId/lectures');
  }

  static final _uploadOptions =
      Options(receiveTimeout: const Duration(minutes: 30));

  static String _fileName(String path) =>
      path.split(RegExp(r'[/\\]')).last;

  static DioMediaType _videoContentType(String path) {
    switch (path.split('.').last.toLowerCase()) {
      case 'webm':
        return DioMediaType('video', 'webm');
      case 'mov':
        return DioMediaType('video', 'quicktime');
      case 'mkv':
        return DioMediaType('video', 'x-matroska');
      case 'pdf':
        return DioMediaType('application', 'pdf');
      default:
        return DioMediaType('video', 'mp4');
    }
  }

  // على الويب تمرّ البايتات مباشرة (dart:io غير متاح) — على الموبايل من مسار الملف
  static MultipartFile _videoFile(String? path,
          {Uint8List? bytes, String? name}) =>
      bytes != null && name != null
          ? MultipartFile.fromBytes(
              bytes,
              filename: name,
              contentType: _videoContentType(name),
            )
          : MultipartFile.fromFileSync(
              path!,
              filename: _fileName(path),
              contentType: _videoContentType(path),
            );

  Future<Response> createLecture(
    int courseId, {
    required String title,
    required String type,
    String? url,
    String? content,
    int? sortOrder,
    String? videoFilePath,
    Uint8List? fileBytes,
    String? fileName,
    void Function(int, int)? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    if (videoFilePath != null) {
      final form = FormData.fromMap({
        'title': title,
        'type': type,
        if (url != null) 'url': url,
        if (content != null) 'content': content,
        if (sortOrder != null) 'sort_order': sortOrder.toString(),
        'video': _videoFile(videoFilePath, bytes: fileBytes, name: fileName),
      });
      return _api.post(
        '/teacher/courses/$courseId/lectures',
        data: form,
        onSendProgress: onSendProgress,
        options: _uploadOptions,
        cancelToken: cancelToken,
      );
    }
    return _api.post('/teacher/courses/$courseId/lectures', data: {
      'title': title,
      'type': type,
      if (url != null) 'url': url,
      if (content != null) 'content': content,
      if (sortOrder != null) 'sort_order': sortOrder,
    }, cancelToken: cancelToken);
  }

  // محاضرات المعلم المنشورة (مع course_name) لإعادة استخدامها في مادة أخرى
  Future<Response> reusableLectures() {
    return _api.get('/teacher/lectures/reusable');
  }

  // نسخ محاضرة سابقة داخل الخادم (بلا رفع ملف) — source_lecture_id بدل title/type
  Future<Response> reuseLecture(
    int courseId,
    int sourceLectureId, {
    String? title,
    int? sortOrder,
  }) {
    final data = <String, dynamic>{'source_lecture_id': sourceLectureId};
    if (title != null && title.isNotEmpty) data['title'] = title;
    if (sortOrder != null) data['sort_order'] = sortOrder;
    return _api.post('/teacher/courses/$courseId/lectures', data: data);
  }

  Future<Response> updateLecture(
    int id, {
    String? title,
    String? type,
    String? url,
    String? content,
    int? sortOrder,
    String? videoFilePath,
    Uint8List? fileBytes,
    String? fileName,
    void Function(int, int)? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    if (videoFilePath != null) {
      final form = FormData.fromMap({
        if (title != null) 'title': title,
        if (type != null) 'type': type,
        if (url != null) 'url': url,
        if (content != null) 'content': content,
        if (sortOrder != null) 'sort_order': sortOrder.toString(),
        'video': _videoFile(videoFilePath, bytes: fileBytes, name: fileName),
      });
      return _api.patch(
        '/teacher/lectures/$id',
        data: form,
        onSendProgress: onSendProgress,
        options: _uploadOptions,
        cancelToken: cancelToken,
      );
    }
    final data = <String, dynamic>{};
    if (title != null) data['title'] = title;
    if (type != null) data['type'] = type;
    if (url != null) data['url'] = url;
    if (content != null) data['content'] = content;
    if (sortOrder != null) data['sort_order'] = sortOrder;
    return _api.patch('/teacher/lectures/$id', data: data, cancelToken: cancelToken);
  }

  Future<Response> deleteLecture(int id) {
    return _api.delete('/teacher/lectures/$id');
  }

  Future<Response> toggleLecturePublished(int id, bool isPublished) {
    return _api.patch('/teacher/lectures/$id/published', data: {'is_published': isPublished});
  }

  Future<Response> reorderLectures(int courseId, List<int> lectureIds) {
    return _api.put('/teacher/courses/$courseId/lectures/order', data: {
      'lecture_ids': lectureIds,
    });
  }

  Future<Response> getStats({String? from, String? to}) {
    final params = <String, dynamic>{};
    if (from != null) params['from'] = from;
    if (to != null) params['to'] = to;
    return _api.get('/teacher/stats', queryParameters: params);
  }

  Future<Response> getEarnings({String? month}) {
    final params = <String, dynamic>{};
    if (month != null) params['month'] = month;
    return _api.get('/teacher/earnings', queryParameters: params);
  }

  Future<Response> getPayouts() {
    return _api.get('/teacher/payouts');
  }
}
