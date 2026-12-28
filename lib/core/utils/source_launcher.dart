import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

typedef SourceLauncher = Future<bool> Function(Uri uri);

/// Opens a page in the phone's browser. A provider so tests can observe it.
final sourceLauncherProvider = Provider<SourceLauncher>(
  (_) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// The link as a [Uri] if it is safe to open (https with a host), else null.
Uri? secureSourceUri(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}
