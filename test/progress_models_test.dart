import 'package:flutter_test/flutter_test.dart';
import 'package:aptitude4us_academy/models/progress_models.dart';

void main() {
  group('ContentItemProgress.fromJson (server shape)', () {
    test('reads nested videoProgress', () {
      final p = ContentItemProgress.fromJson({
        'userId': 'u', 'courseId': 'c', 'moduleId': 'm', 'contentId': 'v1',
        'contentType': 'video', 'status': 'completed', 'viewCount': 3,
        'videoProgress': {
          'currentPosition': 12.5, 'totalDuration': 300,
          'percentageWatched': 92,
          'watchedSegments': [
            {'start': 0, 'end': 280}
          ],
        },
      }, 'v1');
      expect(p.status, 'completed');
      expect(p.percentageWatched, 92);
      expect(p.percentage, 92);
      expect(p.totalDuration, 300);
      expect(p.currentPosition, 12.5);
      expect(p.watchedSegments, hasLength(1));
      expect(p.viewCount, 3);
    });

    test('reads nested documentProgress', () {
      final p = ContentItemProgress.fromJson({
        'contentType': 'pdf', 'status': 'in_progress',
        'documentProgress': {
          'currentPage': 4, 'totalPages': 10, 'percentageRead': 40,
        },
      }, 'd1');
      expect(p.currentPage, 4);
      expect(p.totalPages, 10);
      expect(p.percentage, 40);
    });

    test('completed note without nested data reports 100%', () {
      final p = ContentItemProgress.fromJson(
          {'contentType': 'note', 'status': 'completed'}, 'n1');
      expect(p.percentage, 100);
    });

    test('legacy top-level fields still work', () {
      final p = ContentItemProgress.fromJson(
          {'contentType': 'pdf', 'currentPage': 2, 'totalPages': 5}, 'd2');
      expect(p.currentPage, 2);
      expect(p.totalPages, 5);
    });
  });

  group('StreakDayEntry.fromJson', () {
    test('reads minutesActive and contentItemsCompleted', () {
      final e = StreakDayEntry.fromJson({
        'date': '2026-11-14', 'minutesActive': 12, 'contentItemsCompleted': 2,
      });
      expect(e.minutesActive, 12);
      expect(e.contentItemsCompleted, 2);
    });
  });
}
