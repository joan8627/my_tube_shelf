class TubeShelfConfig {
  /// Enable debug mode to bypass Google Sign-In
  /// Set to false for production builds
  static const bool debugMode = false;

  /// When true, skips authentication and uses sample channels
  static const bool skipAuth = false;

  /// App version - update this when releasing new versions
  static const String buildVersion = '1.0.3'; // release tube

  /// iOS/macOS bundle identifier
  // TODO: Replace with your own bundle identifier
  static const String bundleId = 'com.yourcompany.tubeshelf';
}
