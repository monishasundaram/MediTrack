import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/no_retry.dart';
import '../../../../core/utils/date_format.dart';
import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../../medications/domain/medication.dart';
import '../../data/remote_dose_repository.dart';
import '../../domain/adherence_history.dart';
import '../../domain/dose_repository.dart';

final doseRepositoryProvider = Provider<DoseRepository>(
  (ref) => RemoteDoseRepository(ref.watch(protectedApiProvider)),
);

final todayDosesProvider = FutureProvider.autoDispose<List<DoseItem>>(
  (ref) => ref.watch(doseRepositoryProvider).today(),
  retry: noRetry,
);

typedef DateSpan = ({DateTime start, DateTime end});

final doseHistoryProvider = FutureProvider.autoDispose
    .family<List<DoseItem>, DateSpan>(
      (ref, span) => ref
          .watch(doseRepositoryProvider)
          .history(start: span.start, end: span.end),
      retry: noRetry,
    );

final adherenceHistoryProvider = FutureProvider.autoDispose
    .family<AdherenceHistory, int>(
      (ref, days) => ref.watch(doseRepositoryProvider).adherence(days: days),
      retry: noRetry,
    );

final pausedMedicinesProvider = FutureProvider.autoDispose<List<Medication>>(
  (ref) => ref.watch(doseRepositoryProvider).pausedMedicines(),
  retry: noRetry,
);

typedef DoseKey = ({String scheduleId, String date}); // date: yyyy-mm-dd

/// One dose on one day. A past day is looked up in history and a future day in
/// the upcoming list, so it is never confused with today's dose.
final doseDetailProvider = FutureProvider.autoDispose
    .family<DoseItem?, DoseKey>((ref, key) async {
      final repo = ref.watch(doseRepositoryProvider);
      final today = isoDate(DateTime.now());
      final List<DoseItem> doses;
      if (key.date == today) {
        doses = await repo.today();
      } else if (key.date.compareTo(today) < 0) {
        final day = DateTime.parse(key.date);
        doses = await repo.history(start: day, end: day);
      } else {
        doses = await repo.upcoming(hours: 336);
      }
      for (final d in doses) {
        final day = d.scheduledDate == null ? today : isoDate(d.scheduledDate!);
        if (d.scheduleId == key.scheduleId && day == key.date) return d;
      }
      return null;
    }, retry: noRetry);
