import 'package:flutter/foundation.dart';

enum StreakStatusKind {
  fresh,
  completedToday,
  readyNextDay,
  coveredByGrace,
  welcomeBack,
}

enum StreakAdvanceKind {
  started,
  extended,
  savedByGrace,
  welcomeBack,
  alreadyCompletedToday,
}

@immutable
class StreakState {
  const StreakState({
    this.count = 0,
    this.lastDay,
    this.graceDaysLeft = maxGraceDays,
  });

  static const int maxGraceDays = 2;

  final int count;
  final String? lastDay; // yyyy-MM-dd in player's local time
  final int graceDaysLeft;

  Map<String, dynamic> toJson() => {
        'count': count,
        'lastDay': lastDay,
        'graceDaysLeft': graceDaysLeft,
      };

  factory StreakState.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const StreakState();
    return StreakState(
      count: (json['count'] as num?)?.toInt() ?? 0,
      lastDay: json['lastDay'] as String?,
      graceDaysLeft:
          (json['graceDaysLeft'] as num?)?.toInt() ?? maxGraceDays,
    );
  }
}

@immutable
class StreakUpdate {
  const StreakUpdate({
    required this.state,
    required this.kind,
    required this.graceUsed,
    required this.message,
  });

  final StreakState state;
  final StreakAdvanceKind kind;
  final int graceUsed;
  final String message;
}

/// Healthy streak logic with grace days and "welcome back" framing (`design-doc.md` §8).
///
/// Never punishes or shows "streak lost".
abstract final class StreakService {
  static String dayKey(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _parseDay(String? key) {
    if (key == null || key.isEmpty) return null;
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static int _calendarDayDiff(DateTime from, DateTime to) {
    final a = DateTime(from.year, from.month, from.day);
    final b = DateTime(to.year, to.month, to.day);
    return b.difference(a).inDays;
  }

  /// Inspects how the player's streak stands right now before today's play.
  static StreakStatusKind inspectStatus(
    StreakState current, {
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final lastDate = _parseDay(current.lastDay);
    if (lastDate == null || current.count <= 0) {
      return StreakStatusKind.fresh;
    }
    final diff = _calendarDayDiff(lastDate, today);
    if (diff <= 0) return StreakStatusKind.completedToday;
    if (diff == 1) return StreakStatusKind.readyNextDay;
    final missed = diff - 1;
    if (missed <= current.graceDaysLeft) {
      return StreakStatusKind.coveredByGrace;
    }
    return StreakStatusKind.welcomeBack;
  }

  /// Records completion of today's Daily Walk / Devotional.
  static StreakUpdate recordCompletion(
    StreakState current, {
    DateTime? now,
    bool neutralWording = false,
  }) {
    final today = now ?? DateTime.now();
    final todayStr = dayKey(today);
    final lastDate = _parseDay(current.lastDay);

    if (lastDate == null || current.count <= 0) {
      return StreakUpdate(
        state: StreakState(
          count: 1,
          lastDay: todayStr,
          graceDaysLeft: StreakState.maxGraceDays,
        ),
        kind: StreakAdvanceKind.started,
        graceUsed: 0,
        message: 'Day 1 complete — glad you took a quiet moment today.',
      );
    }

    final diff = _calendarDayDiff(lastDate, today);
    if (diff <= 0) {
      return StreakUpdate(
        state: current,
        kind: StreakAdvanceKind.alreadyCompletedToday,
        graceUsed: 0,
        message: 'Today’s walk is already tucked in.',
      );
    }

    if (diff == 1) {
      final nextCount = current.count + 1;
      // Gently replenish 1 grace day on every 7th consecutive day.
      final nextGrace = nextCount % 7 == 0
          ? (current.graceDaysLeft + 1).clamp(0, StreakState.maxGraceDays)
          : current.graceDaysLeft;
      return StreakUpdate(
        state: StreakState(
          count: nextCount,
          lastDay: todayStr,
          graceDaysLeft: nextGrace,
        ),
        kind: StreakAdvanceKind.extended,
        graceUsed: 0,
        message: nextCount >= 7
            ? (neutralWording
                ? '$nextCount Calm Days in a Row!'
                : '$nextCount Days in the Word!')
            : 'Day $nextCount — steady and calm.',
      );
    }

    final missedDays = diff - 1;
    if (missedDays <= current.graceDaysLeft) {
      final nextCount = current.count + 1;
      final remainingGrace = current.graceDaysLeft - missedDays;
      return StreakUpdate(
        state: StreakState(
          count: nextCount,
          lastDay: todayStr,
          graceDaysLeft: remainingGrace,
        ),
        kind: StreakAdvanceKind.savedByGrace,
        graceUsed: missedDays,
        message:
            'Welcome back! Grace kept your $nextCount-day rhythm intact.',
      );
    }

    return StreakUpdate(
      state: StreakState(
        count: 1,
        lastDay: todayStr,
        graceDaysLeft: StreakState.maxGraceDays,
      ),
      kind: StreakAdvanceKind.welcomeBack,
      graceUsed: 0,
      message: 'Welcome back — today starts a fresh, calm walk.',
    );
  }
}
