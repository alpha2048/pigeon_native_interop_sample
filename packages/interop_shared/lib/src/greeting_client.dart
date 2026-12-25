/// The native operations each sample app provides through its Pigeon API.
///
/// Every app wraps its generated Pigeon class in an implementation, so the
/// shared UI does not depend on a specific Pigeon version or transport.
abstract interface class GreetingClient {
  /// Reads the saved value natively, with the OS name and version (the API
  /// level on Android).
  Future<String> getGreeting();

  /// Saves [value] with a synchronous host API.
  Future<void> saveDataSync(String value);

  /// Saves [value] with an `@async` host API.
  Future<void> saveDataAsync(String value);
}
