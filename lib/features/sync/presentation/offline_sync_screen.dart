import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import 'offline_sync_providers.dart';

class OfflineSyncScreen extends ConsumerStatefulWidget {
  const OfflineSyncScreen({super.key});
  @override
  ConsumerState<OfflineSyncScreen> createState() => _OfflineSyncScreenState();
}

class _OfflineSyncScreenState extends ConsumerState<OfflineSyncScreen> {
  bool _loading = true;
  bool _syncing = false;
  int _pending = 0;
  int _rejected = 0;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<String?> _accountId() async =>
      (await ref.read(sessionStorageProvider).read())?.accountId;

  Future<void> _load() async {
    final account = await _accountId();
    if (account == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message =
              'Sign in online once to enable account-scoped offline actions.';
        });
      }
      return;
    }
    final store = ref.read(offlineOperationStoreProvider);
    final pending = await store.count(account);
    final rejected = await store.rejectedCount(account);
    if (mounted) {
      setState(() {
        _pending = pending;
        _rejected = rejected;
        _loading = false;
      });
    }
  }

  Future<void> _sync() async {
    final account = await _accountId();
    if (account == null) return;
    setState(() {
      _syncing = true;
      _message = null;
    });
    try {
      final result = await ref.read(offlineSyncServiceProvider).sync(account);
      if (mounted) {
        setState(() {
          _pending = result.pending;
          _message =
              'Synced ${result.synced}; rejected ${result.rejected}; pending ${result.pending}.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Sync could not finish. Your pending actions remain saved on this device.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _syncing = false);
        await _load();
      }
    }
  }

  Future<void> _retryRejected() async {
    final account = await _accountId();
    if (account == null) return;
    await ref.read(offlineOperationStoreProvider).retryRejected(account);
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Offline sync')),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.cloud_sync_outlined,
                        size: 36,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Pending actions',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '$_pending',
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 8),
                      Text('Rejected actions: $_rejected'),
                      const SizedBox(height: 12),
                      const Text(
                        'Only Taken and Skipped dose actions are queued offline. Snooze and other medical-record changes require a connection.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _syncing ? null : _sync,
                icon: _syncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
                label: Text(_syncing ? 'Syncing…' : 'Sync now'),
              ),
              if (_rejected > 0) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _retryRejected,
                  child: const Text('Move rejected actions back to pending'),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 16),
                Text(_message!),
              ],
            ],
          ),
  );
}
