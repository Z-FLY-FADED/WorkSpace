import 'dart:convert';
import 'package:atlas_workspace/features/career/career_tracking.dart';
import 'package:atlas_workspace/features/career/live_jobs.dart';
import 'package:atlas_workspace/features/workspace/entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 9, 9);

  test('Legacy posting links and follow-up dates remain usable', () {
    const record = WorkspaceEntity(
      id: 'r',
      kind: 'applications',
      payload: {
        'channel': 'https://example.org/jobs/42',
        'status': '面试',
        'follow_up_on': '2026-11-09',
      },
    );
    expect(applicationLink(record)?.path, '/jobs/42');
    expect(applicationNeedsFollowUp(record, now), isTrue);
    expect(applicationNeedsFollowUp(record, DateTime(2026, 11, 8)), isFalse);
    expect(
      applicationNeedsFollowUp(
        WorkspaceEntity(
          id: 'r',
          kind: 'applications',
          payload: {...record.payload, 'status': '结束'},
        ),
        now,
      ),
      isFalse,
    );
  });

  test(
    'Submission appends a transition without overwriting a recorded date',
    () {
      const record = WorkspaceEntity(
        id: 'r',
        kind: 'applications',
        version: 2,
        payload: {
          'status': '待投递',
          'applied_at': '2026-11-08',
          'next_action': '准备投递',
          'resume_version_id': 'resume-1',
          'progress_history': [
            {'status': '待投递', 'at': '2026-11-08T00:00:00Z'},
          ],
        },
      );
      final next = markApplicationSubmitted(record, now);
      expect(next['applied_at'], '2026-11-08');
      expect(next['next_action'], '等待反馈');
      expect(next['resume_version_id'], 'resume-1');
      final history = next['progress_history'] as List;
      expect(history.last['from'], '待投递');
      expect(history.last['status'], '已投递');
      expect(history, hasLength(2));
      final existing = WorkspaceEntity(
        id: 'r',
        kind: 'applications',
        version: 3,
        payload: next,
      );
      expect(
        applicationProgress(existing, {
          ...next,
          'notes': '补充备注',
        }, now)['progress_history'],
        history,
      );
    },
  );

  test(
    'Live refresh keeps failed boards cached and deduplicates official postings',
    () async {
      final one = careerBoards[1];
      final two = careerBoards[2];
      Map<String, dynamic> job(String title, String country) => {
        'id': '42',
        'name': title,
        'visibility': 'PUBLIC',
        'releasedDate': '2026-11-09T01:00:00Z',
        'location': {'country': country, 'city': 'Wuhu'},
      };
      final earlier = now.subtract(const Duration(days: 1));
      final saved = LivePosting.fromProvider(
        two,
        job('机械设计工程师', 'cn'),
        earlier,
      )!;
      final next = await collectLiveJobs(
        previous: LiveJobsSnapshot(postings: [saved], checkedAt: earlier),
        boards: [one, two],
        clock: () => now,
        fetch: (url) async {
          if (url.contains(two.id)) throw StateError('offline');
          final valid = job('Mechanical Engineer', 'cn');
          return jsonEncode({
            'totalFound': 3,
            'content': [
              valid,
              valid,
              {...job('Mechanical Engineer', 'de'), 'id': '43'},
            ],
          });
        },
      );
      expect(next.postings, hasLength(2));
      final fresh = next.postings.singleWhere((post) => post.board == one.id);
      expect(fresh.matches('机械 芜湖', direction: '机械与仿真'), isTrue);
      expect(fresh.matches('mechanical 芜湖', direction: '机械与仿真'), isTrue);
      expect(next.isCached(saved, now), isTrue);
      expect(next.isCached(fresh, now), isFalse);
      expect(next.failures.keys, [two.id]);
      expect(
        LiveJobsSnapshot.parse(jsonEncode(next.toJson())).postings.length,
        2,
      );
    },
  );
}
