import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

// ---------------------------------------------------------------------------
// Progress data models — mirrors the Firestore schema defined in the admin
// project's Cloud Functions (functions/src/progress.js).
// ---------------------------------------------------------------------------

/// Video watched segment: a contiguous range of seconds the student has watched.
class WatchedSegment {
  final double start;
  final double end;

  const WatchedSegment({required this.start, required this.end});

  factory WatchedSegment.fromJson(Map<String, dynamic> json) {
    return WatchedSegment(
      start: (json['start'] as num).toDouble(),
      end: (json['end'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {'start': start, 'end': end};

  /// Duration in seconds.
  double get duration => end - start;
}

/// Per-module completion summary (denormalized inside CourseProgress).
class ModuleProgressSummary {
  final String status; // 'not_started' | 'in_progress' | 'completed'
  final double completionPercentage;
  final int videosWatched;
  final int videosTotal;
  final int pdfsRead;
  final int pdfsTotal;
  final int notesRead;
  final int notesTotal;
  final int audiosListened;
  final int audiosTotal;
  final int imagesViewed;
  final int imagesTotal;
  final int linksViewed;
  final int linksTotal;
  final DateTime? lastAccessedAt;
  final DateTime? completedAt;

  const ModuleProgressSummary({
    required this.status,
    required this.completionPercentage,
    this.videosWatched = 0,
    this.videosTotal = 0,
    this.pdfsRead = 0,
    this.pdfsTotal = 0,
    this.notesRead = 0,
    this.notesTotal = 0,
    this.audiosListened = 0,
    this.audiosTotal = 0,
    this.imagesViewed = 0,
    this.imagesTotal = 0,
    this.linksViewed = 0,
    this.linksTotal = 0,
    this.lastAccessedAt,
    this.completedAt,
  });

  factory ModuleProgressSummary.fromJson(Map<String, dynamic> json) {
    return ModuleProgressSummary(
      status: json['status'] ?? 'not_started',
      completionPercentage: (json['completionPercentage'] as num?)?.toDouble() ?? 0,
      videosWatched: json['videosWatched'] ?? 0,
      videosTotal: json['videosTotal'] ?? 0,
      pdfsRead: json['pdfsRead'] ?? 0,
      pdfsTotal: json['pdfsTotal'] ?? 0,
      notesRead: json['notesRead'] ?? 0,
      notesTotal: json['notesTotal'] ?? 0,
      audiosListened: json['audiosListened'] ?? 0,
      audiosTotal: json['audiosTotal'] ?? 0,
      imagesViewed: json['imagesViewed'] ?? 0,
      imagesTotal: json['imagesTotal'] ?? 0,
      linksViewed: json['linksViewed'] ?? 0,
      linksTotal: json['linksTotal'] ?? 0,
      lastAccessedAt: _parseTimestamp(json['lastAccessedAt']),
      completedAt: _parseTimestamp(json['completedAt']),
    );
  }

  /// Total items completed across all content types.
  int get totalCompleted =>
      videosWatched + pdfsRead + notesRead + audiosListened + imagesViewed + linksViewed;

  /// Total items across all content types.
  int get totalItems =>
      videosTotal + pdfsTotal + notesTotal + audiosTotal + imagesTotal + linksTotal;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ModuleProgressSummary &&
          status == other.status &&
          completionPercentage == other.completionPercentage &&
          videosWatched == other.videosWatched &&
          videosTotal == other.videosTotal &&
          pdfsRead == other.pdfsRead &&
          pdfsTotal == other.pdfsTotal &&
          notesRead == other.notesRead &&
          notesTotal == other.notesTotal &&
          audiosListened == other.audiosListened &&
          audiosTotal == other.audiosTotal &&
          imagesViewed == other.imagesViewed &&
          imagesTotal == other.imagesTotal &&
          linksViewed == other.linksViewed &&
          linksTotal == other.linksTotal;

  @override
  int get hashCode => Object.hash(
        status, completionPercentage,
        videosWatched, videosTotal,
        pdfsRead, pdfsTotal,
        notesRead, notesTotal,
        audiosListened, audiosTotal,
        imagesViewed, imagesTotal,
        linksViewed, linksTotal,
      );
}

/// Per-course progress document: `progress/{userId}/courseProgress/{courseId}`.
class CourseProgress {
  final String userId;
  final String courseId;
  final String status; // 'not_started' | 'in_progress' | 'completed' | 'reviewing'
  final double completionPercentage;
  final double weight;
  final Map<String, ModuleProgressSummary> moduleProgress;
  final String? lastAccessedModuleId;
  final String? lastAccessedContentId;
  final String? lastAccessedContentType;
  final DateTime? startedAt;
  final DateTime? lastActivityAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;

  const CourseProgress({
    required this.userId,
    required this.courseId,
    required this.status,
    required this.completionPercentage,
    this.weight = 1,
    this.moduleProgress = const {},
    this.lastAccessedModuleId,
    this.lastAccessedContentId,
    this.lastAccessedContentType,
    this.startedAt,
    this.lastActivityAt,
    this.updatedAt,
    this.completedAt,
  });

  factory CourseProgress.fromJson(Map<String, dynamic> json, String docId) {
    // Parse moduleProgress map
    final Map<String, ModuleProgressSummary> modules = {};
    if (json['moduleProgress'] is Map) {
      final rawModules = json['moduleProgress'] as Map<String, dynamic>;
      for (final entry in rawModules.entries) {
        if (entry.value is Map) {
          modules[entry.key] = ModuleProgressSummary.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }

    return CourseProgress(
      userId: json['userId'] ?? '',
      courseId: json['courseId'] ?? docId,
      status: json['status'] ?? 'not_started',
      completionPercentage: (json['completionPercentage'] as num?)?.toDouble() ?? 0,
      weight: (json['weight'] as num?)?.toDouble() ?? 1,
      moduleProgress: modules,
      lastAccessedModuleId: json['lastAccessedModuleId'],
      lastAccessedContentId: json['lastAccessedContentId'],
      lastAccessedContentType: json['lastAccessedContentType'],
      startedAt: _parseTimestamp(json['startedAt']),
      lastActivityAt: _parseTimestamp(json['lastActivityAt']),
      updatedAt: _parseTimestamp(json['updatedAt']),
      completedAt: _parseTimestamp(json['completedAt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CourseProgress &&
          userId == other.userId &&
          courseId == other.courseId &&
          status == other.status &&
          completionPercentage == other.completionPercentage &&
          weight == other.weight &&
          lastAccessedModuleId == other.lastAccessedModuleId &&
          lastAccessedContentId == other.lastAccessedContentId &&
          mapEquals(moduleProgress, other.moduleProgress);

  @override
  int get hashCode => Object.hash(
        userId, courseId, status, completionPercentage,
        weight, lastAccessedModuleId, lastAccessedContentId,
        // Use entries for stable map hashing
        Object.hashAll(moduleProgress.entries.map((e) => Object.hash(e.key, e.value))),
      );
}

/// Per-content-item progress: `progress/{userId}/contentItems/{contentId}`.
class ContentItemProgress {
  final String userId;
  final String courseId;
  final String moduleId;
  final String contentId;
  final String contentType;
  final String status; // 'not_started' | 'in_progress' | 'completed'
  final DateTime? completedAt;
  final double percentage;
  final int viewCount;
  final double totalTimeSpent;
  final DateTime? firstAccessedAt;
  final DateTime? lastAccessedAt;

  // Video-specific
  final double? currentPosition;
  final double? totalDuration;
  final double? percentageWatched;
  final List<WatchedSegment>? watchedSegments;

  // PDF-specific
  final int? currentPage;
  final int? totalPages;
  final double? percentageRead;

  const ContentItemProgress({
    required this.userId,
    required this.courseId,
    required this.moduleId,
    required this.contentId,
    required this.contentType,
    required this.status,
    this.completedAt,
    this.percentage = 0,
    this.viewCount = 0,
    this.totalTimeSpent = 0,
    this.firstAccessedAt,
    this.lastAccessedAt,
    this.currentPosition,
    this.totalDuration,
    this.percentageWatched,
    this.watchedSegments,
    this.currentPage,
    this.totalPages,
    this.percentageRead,
  });

  /// The server nests type-specific data under `videoProgress` /
  /// `documentProgress` (see recordProgress). Top-level keys are read only as
  /// a fallback for legacy docs.
  factory ContentItemProgress.fromJson(Map<String, dynamic> json, String docId) {
    final video = json['videoProgress'] is Map
        ? Map<String, dynamic>.from(json['videoProgress'] as Map)
        : const <String, dynamic>{};
    final doc = json['documentProgress'] is Map
        ? Map<String, dynamic>.from(json['documentProgress'] as Map)
        : const <String, dynamic>{};

    dynamic pick(Map<String, dynamic> nested, String key) =>
        nested[key] ?? json[key];

    List<WatchedSegment>? segments;
    final rawSegments = pick(video, 'watchedSegments');
    if (rawSegments is List) {
      segments = rawSegments
          .whereType<Map>()
          .map((s) => WatchedSegment.fromJson(Map<String, dynamic>.from(s)))
          .toList();
    }

    final pctWatched = (pick(video, 'percentageWatched') as num?)?.toDouble();
    final pctRead = (pick(doc, 'percentageRead') as num?)?.toDouble();
    final status = json['status'] as String? ?? 'not_started';

    return ContentItemProgress(
      userId: json['userId'] ?? '',
      courseId: json['courseId'] ?? '',
      moduleId: json['moduleId'] ?? '',
      contentId: json['contentId'] ?? docId,
      contentType: json['contentType'] ?? '',
      status: status,
      completedAt: _parseTimestamp(json['completedAt']),
      percentage: (json['percentage'] as num?)?.toDouble() ??
          pctWatched ??
          pctRead ??
          (status == 'completed' ? 100 : 0),
      viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
      totalTimeSpent: (json['totalTimeSpent'] as num?)?.toDouble() ?? 0,
      firstAccessedAt: _parseTimestamp(json['firstAccessedAt']),
      lastAccessedAt: _parseTimestamp(json['lastAccessedAt']),
      currentPosition: (pick(video, 'currentPosition') as num?)?.toDouble(),
      totalDuration: (pick(video, 'totalDuration') as num?)?.toDouble(),
      percentageWatched: pctWatched,
      watchedSegments: segments,
      currentPage: (pick(doc, 'currentPage') as num?)?.toInt(),
      totalPages: (pick(doc, 'totalPages') as num?)?.toInt(),
      percentageRead: pctRead,
    );
  }
}

/// Streak history entry.
class StreakDayEntry {
  final String date; // "YYYY-MM-DD"
  final int minutesActive;
  final int contentItemsCompleted;

  const StreakDayEntry({
    required this.date,
    this.minutesActive = 0,
    this.contentItemsCompleted = 0,
  });

  /// A day is listed in `streakHistory` only when the student was active, so
  /// presence (not a count) is what marks it active.
  bool get wasActive => true;

  /// Server fields are `minutesActive` / `contentItemsCompleted` (not `count`).
  factory StreakDayEntry.fromJson(Map<String, dynamic> json) {
    return StreakDayEntry(
      date: json['date'] ?? '',
      minutesActive: (json['minutesActive'] as num?)?.toInt() ?? 0,
      contentItemsCompleted: (json['contentItemsCompleted'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Student streak: `streaks/{userId}`.
class StudentStreak {
  final String userId;
  final int currentStreak;
  final int longestStreak;
  final String? lastActivityDate; // "YYYY-MM-DD"
  final List<StreakDayEntry> streakHistory;
  final DateTime? updatedAt;

  const StudentStreak({
    required this.userId,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastActivityDate,
    this.streakHistory = const [],
    this.updatedAt,
  });

  factory StudentStreak.fromJson(Map<String, dynamic> json, String docId) {
    List<StreakDayEntry> history = [];
    if (json['streakHistory'] is List) {
      history = (json['streakHistory'] as List)
          .whereType<Map>()
          .map((e) => StreakDayEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return StudentStreak(
      userId: json['userId'] ?? docId,
      currentStreak: json['currentStreak'] ?? 0,
      longestStreak: json['longestStreak'] ?? 0,
      lastActivityDate: json['lastActivityDate'],
      streakHistory: history,
      updatedAt: _parseTimestamp(json['updatedAt']),
    );
  }
}

/// Resume position: `progress/{userId}/resume/{contentId}`.
/// Client-writable — used purely for "resume where you left off" UX.
class ResumePosition {
  final String contentId;
  final String courseId;
  final String moduleId;
  final String contentType;
  final double? currentPosition; // seconds (video/audio)
  final int? currentPage;        // page number (PDF)
  final DateTime? updatedAt;

  const ResumePosition({
    required this.contentId,
    required this.courseId,
    required this.moduleId,
    required this.contentType,
    this.currentPosition,
    this.currentPage,
    this.updatedAt,
  });

  factory ResumePosition.fromJson(Map<String, dynamic> json, String docId) {
    return ResumePosition(
      contentId: json['contentId'] ?? docId,
      courseId: json['courseId'] ?? '',
      moduleId: json['moduleId'] ?? '',
      contentType: json['contentType'] ?? '',
      currentPosition: (json['currentPosition'] as num?)?.toDouble(),
      currentPage: json['currentPage'] as int?,
      updatedAt: _parseTimestamp(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{
      'contentId': contentId,
      'courseId': courseId,
      'moduleId': moduleId,
      'contentType': contentType,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (currentPosition != null) data['currentPosition'] = currentPosition;
    if (currentPage != null) data['currentPage'] = currentPage;
    return data;
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

DateTime? _parseTimestamp(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  return null;
}

