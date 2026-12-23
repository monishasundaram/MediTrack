/// Riverpod 3 silently RETRIES a failed provider (up to 10 times, with growing
/// delays) and keeps showing the loading spinner meanwhile. For a health app
/// the user should see "no connection" immediately and tap "Try again", so
/// every data provider passes this as `retry:`.
Duration? noRetry(int retryCount, Object error) => null;
