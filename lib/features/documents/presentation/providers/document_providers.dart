import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/no_retry.dart';
import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../data/file_access.dart';
import '../../data/remote_document_repository.dart';
import '../../domain/document.dart';
import '../../domain/document_repository.dart';

final documentRepositoryProvider = Provider<DocumentRepository>(
  (ref) => RemoteDocumentRepository(ref.watch(protectedApiProvider)),
);

final fileAccessProvider = Provider<FileAccess>((_) => DeviceFileAccess());

// All auto-disposed: medical documents are not kept after leaving a screen.
final documentSummaryProvider = FutureProvider.autoDispose<DocumentSummary>(
  (ref) => ref.watch(documentRepositoryProvider).summary(),
  retry: noRetry,
);

final documentsProvider = FutureProvider.autoDispose
    .family<DocumentPage, DocumentFilter>(
      (ref, filter) => ref.watch(documentRepositoryProvider).list(filter),
      retry: noRetry,
    );

final documentProvider = FutureProvider.autoDispose
    .family<HealthDocument, String>(
      (ref, id) => ref.watch(documentRepositoryProvider).get(id),
      retry: noRetry,
    );

/// The file itself, held in memory only and never written to a cache.
final documentBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, String>(
      (ref, id) => ref.watch(documentRepositoryProvider).download(id),
      retry: noRetry,
    );
