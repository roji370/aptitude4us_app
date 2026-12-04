import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/progress_models.dart';
import '../utils/logger.dart';

/// Service for reading progress data from Firestore and calling the
/// `recordProgress` Cloud Function.
///
/// All *writes* to progress collections go through the Cloud Function
/// (except `resume`, which is client-writable).
class ProgressService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  // ---------------------------------------------------------------------------
  // Cloud Function — recordProgress callable
  // ---------------------------------------------------------------------------

  /// FIFO serialization: chains calls so only one is in-flight at a time.
  /// Two overlapping calls from one client split the same wall-clock allowance,
  /// so we serialize them. Unlike a Completer, this never raises uncaught
  /// async errors when a call fails.
  static Future<void> _tail = Future.value();

  static Future<T> _serialize<T>(Future<T> Function() task) {
    final run = _tail.then((_) => task());
    _tail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// Core entry point: calls the `recordProgress` Cloud Function.
  ///
  /// Valid actions: 'start', 'update_position', 'complete'.
  /// For videos, 'complete' is a hint — completion is derived server-side
  /// from segments vs duration. For PDFs/notes/etc, 'complete' grants completion.
  ///
  /// [progressData]: payload passed as the `data` field to the callable.
  ///   - Video: `{ watchedSegments: [{start, end}, ...], currentPosition: double }`
  ///   - PDF: `{ currentPage: int, totalPages: int }`
  ///
  /// Returns the function response data map.
  /// Throws [FirebaseFunctionsException] on server errors.
  ///
  /// Serialized: only one call in flight at a time. Retries on transient
  /// errors; never retries `invalid-argument`, `permission-denied`, `not-found`.
  static Future<Map<String, dynamic>> recordProgress({
    required String courseId,
    required String moduleId,
    required String contentId,
    required String contentType,
    required String action,
    Map<String, dynamic>? progressData,
  }) =>
      _serialize(() => _doRecordProgress(
            courseId: courseId,
            moduleId: moduleId,
            contentId: contentId,
            contentType: contentType,
            action: action,
            progressData: progressData,
          ));

  static Future<Map<String, dynamic>> _doRecordProgress({
    required String courseId,
    required String moduleId,
    required String contentId,
    required String contentType,
    required String action,
    Map<String, dynamic>? progressData,
    int attempt = 0,
  }) async {
    try {
      Logger.d(
        'ProgressService: recordProgress($action) for $contentType $contentId',
      );

      final callable = _functions.httpsCallable(
        'recordProgress',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
      );

      final payload = <String, dynamic>{
        'courseId': courseId,
        'moduleId': moduleId,
        'contentId': contentId,
        'contentType': contentType,
        'action': action,
      };
      if (progressData != null) {
        payload['data'] = progressData;
      }

      final result = await callable.call<Map<String, dynamic>>(payload);
      final responseData = Map<String, dynamic>.from(result.data);

      Logger.d('ProgressService: recordProgress result: $responseData');
      return responseData;
    } on FirebaseFunctionsException catch (e) {
      Logger.e('ProgressService: recordProgress error: ${e.code} ${e.message}');

      // Never retry these — they indicate permanent failure
      if (e.code == 'invalid-argument' ||
          e.code == 'permission-denied' ||
          e.code == 'not-found' ||
          e.code == 'unauthenticated') {
        rethrow;
      }

      // Retry transient errors with backoff (max 2 retries)
      if (attempt < 2 &&
          (e.code == 'unavailable' ||
           e.code == 'deadline-exceeded' ||
           e.code == 'internal')) {
        final delay = Duration(milliseconds: 1000 * (attempt + 1));
        Logger.i('ProgressService: retrying in ${delay.inMilliseconds}ms (attempt ${attempt + 1})');
        await Future.delayed(delay);
        return _doRecordProgress(
          courseId: courseId,
          moduleId: moduleId,
          contentId: contentId,
          contentType: contentType,
          action: action,
          progressData: progressData,
          attempt: attempt + 1,
        );
      }

      rethrow;
    } catch (e) {
      Logger.e('ProgressService: recordProgress unexpected error: $e');
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Resume subcollection — client-writable
  // ---------------------------------------------------------------------------

  /// Writes a resume position to `progress/{uid}/resume/{contentId}`.
  /// This is the only progress path the client writes directly to Firestore.
  ///
  /// Fields must exactly match the Firestore rules allow-list:
  /// userId, courseId, moduleId, contentId, contentType,
  /// currentPosition, currentPage, updatedAt.
  static Future<void> saveResumePosition({
    required String contentId,
    required String courseId,
    required String moduleId,
    required String contentType,
    double? currentPosition,
    int? currentPage,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final data = <String, dynamic>{
      'userId': uid,
      'contentId': contentId,
      'courseId': courseId,
      'moduleId': moduleId,
      'contentType': contentType,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    // Only include position fields if they're valid (non-negative numbers)
    if (currentPosition != null && currentPosition >= 0) {
      data['currentPosition'] = currentPosition;
    }
    if (currentPage != null && currentPage >= 0) {
      data['currentPage'] = currentPage;
    }

    try {
      await _firestore
          .collection('progress')
          .doc(uid)
          .collection('resume')
          .doc(contentId)
          .set(data);
    } catch (e) {
      // Resume writes are best-effort — never block the user.
      Logger.w('ProgressService: saveResumePosition failed: $e');
    }
  }

  /// Reads the resume position for a content item.
  static Future<ResumePosition?> getResumePosition(String contentId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;

    try {
      final doc = await _firestore
          .collection('progress')
          .doc(uid)
          .collection('resume')
          .doc(contentId)
          .get();

      if (!doc.exists || doc.data() == null) return null;
      return ResumePosition.fromJson(doc.data()!, doc.id);
    } catch (e) {
      Logger.w('ProgressService: getResumePosition failed: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Course Progress reads (prefer streams for real-time UI)
  // ---------------------------------------------------------------------------

  /// Gets progress for a single course (one-shot).
  static Future<CourseProgress?> getCourseProgress(String courseId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;

    try {
      final doc = await _firestore
          .collection('progress')
          .doc(uid)
          .collection('courseProgress')
          .doc(courseId)
          .get();

      if (!doc.exists || doc.data() == null) return null;
      return CourseProgress.fromJson(doc.data()!, doc.id);
    } catch (e) {
      Logger.w('ProgressService: getCourseProgress failed: $e');
      return null;
    }
  }

  /// Gets progress for all courses (one-shot).
  static Future<Map<String, CourseProgress>> getAllCourseProgress() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return {};

    try {
      final snapshot = await _firestore
          .collection('progress')
          .doc(uid)
          .collection('courseProgress')
          .get();

      final map = <String, CourseProgress>{};
      for (final doc in snapshot.docs) {
        if (doc.data().isNotEmpty) {
          map[doc.id] = CourseProgress.fromJson(doc.data(), doc.id);
        }
      }
      return map;
    } catch (e) {
      Logger.w('ProgressService: getAllCourseProgress failed: $e');
      return {};
    }
  }

  /// Streams progress for a single course (real-time updates).
  /// Prefer this over getCourseProgress for UI — the server recalculates
  /// asynchronously via triggers, so percentages may lag by a few seconds.
  static Stream<CourseProgress?> streamCourseProgress(String courseId) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(null);

    return _firestore
        .collection('progress')
        .doc(uid)
        .collection('courseProgress')
        .doc(courseId)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return CourseProgress.fromJson(doc.data()!, doc.id);
    });
  }

  /// Streams all course progress docs (real-time).
  static Stream<Map<String, CourseProgress>> streamAllCourseProgress() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value({});

    return _firestore
        .collection('progress')
        .doc(uid)
        .collection('courseProgress')
        .snapshots()
        .map((snapshot) {
      final map = <String, CourseProgress>{};
      for (final doc in snapshot.docs) {
        if (doc.data().isNotEmpty) {
          map[doc.id] = CourseProgress.fromJson(doc.data(), doc.id);
        }
      }
      return map;
    });
  }

  // ---------------------------------------------------------------------------
  // Content Item Progress reads
  // ---------------------------------------------------------------------------

  /// Gets progress for a single content item.
  static Future<ContentItemProgress?> getContentItemProgress(
    String contentId,
  ) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;

    try {
      final doc = await _firestore
          .collection('progress')
          .doc(uid)
          .collection('contentItems')
          .doc(contentId)
          .get();

      if (!doc.exists || doc.data() == null) return null;
      return ContentItemProgress.fromJson(doc.data()!, doc.id);
    } catch (e) {
      Logger.w('ProgressService: getContentItemProgress failed: $e');
      return null;
    }
  }

  /// Gets progress for all content items in a module.
  static Future<List<ContentItemProgress>> getModuleContentProgress(
    String moduleId,
  ) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return [];

    try {
      final snapshot = await _firestore
          .collection('progress')
          .doc(uid)
          .collection('contentItems')
          .where('moduleId', isEqualTo: moduleId)
          .get();

      return snapshot.docs
          .where((doc) => doc.data().isNotEmpty)
          .map((doc) => ContentItemProgress.fromJson(doc.data(), doc.id))
          .toList();
    } catch (e) {
      Logger.w('ProgressService: getModuleContentProgress failed: $e');
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // Streak reads
  // ---------------------------------------------------------------------------

  /// Streams the student's streak data (real-time).
  static Stream<StudentStreak?> streamStreak() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(null);

    return _firestore
        .collection('streaks')
        .doc(uid)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return StudentStreak.fromJson(doc.data()!, doc.id);
    });
  }

  /// Gets the student's streak data (one-shot).
  static Future<StudentStreak?> getStreak() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;

    try {
      final doc = await _firestore.collection('streaks').doc(uid).get();
      if (!doc.exists || doc.data() == null) return null;
      return StudentStreak.fromJson(doc.data()!, doc.id);
    } catch (e) {
      Logger.w('ProgressService: getStreak failed: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // User-level progress fields
  // ---------------------------------------------------------------------------

  /// Streams progress-related fields from the user document.
  /// Includes `lastActivityDate` so the UI can derive whether the streak
  /// is stale (student hasn't been active today or yesterday).
  static Stream<Map<String, dynamic>> streamUserProgressFields() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value({});

    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return <String, dynamic>{};
      final data = doc.data()!;
      return {
        'examReadiness': (data['examReadiness'] as num?)?.toDouble() ?? 0,
        'currentStreak': data['currentStreak'] ?? 0,
        'totalCoursesCompleted': data['totalCoursesCompleted'] ?? 0,
        'lastActivityDate': data['lastActivityDate'] as String?,
      };
    });
  }

  /// Returns the display streak: 0 if the student hasn't been active
  /// today or yesterday (the streak is effectively broken even though
  /// the server hasn't reset it yet).
  ///
  /// Uses day-difference in UTC to avoid DST off-by-one and timezone
  /// disagreement between server and device.
  static int displayStreak(int rawStreak, String? lastActivityDate, {DateTime? now}) {
    if (rawStreak <= 0) return 0;
    final last = lastActivityDate == null ? null : DateTime.tryParse(lastActivityDate);
    if (last == null) return 0;
    final n = now ?? DateTime.now();
    final today = DateTime.utc(n.year, n.month, n.day);
    final day = DateTime.utc(last.year, last.month, last.day);
    return today.difference(day).inDays.abs() <= 1 ? rawStreak : 0;
  }
}
