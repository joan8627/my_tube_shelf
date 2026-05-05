import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/youtube/v3.dart' as yt;
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';

class YouTubeAuthService {
  static final YouTubeAuthService _instance = YouTubeAuthService._internal();
  factory YouTubeAuthService() => _instance;
  YouTubeAuthService._internal();

  // iOS/macOS client ID from Google Cloud Console
  // TODO: Replace with your own Google OAuth Client ID
  // See: https://console.cloud.google.com/apis/credentials
  static const String _appleClientId =
      'YOUR_IOS_CLIENT_ID.apps.googleusercontent.com';

  // Android client ID from Google Cloud Console
  // Note: On Android, google_sign_in uses the client ID configured via google-services.json
  // and SHA-1 fingerprint, but we need serverClientId for backend auth
  // TODO: Replace with your own Google OAuth Client ID
  static const String _androidServerClientId =
      'YOUR_ANDROID_CLIENT_ID.apps.googleusercontent.com';

  late final GoogleSignIn _googleSignIn;
  bool _initialized = false;
  bool _hasValidYouTubeAccess = false;

  GoogleSignInAccount? _currentUser;
  yt.YouTubeApi? _youtubeApi;

  GoogleSignInAccount? get currentUser => _currentUser;
  bool get isSignedIn => _currentUser != null && _hasValidYouTubeAccess;
  yt.YouTubeApi? get youtubeApi => _youtubeApi;

  void _ensureInitialized() {
    if (!_initialized) {
      // On Android, don't pass clientId - it uses google-services.json config
      // On iOS/macOS, we need to pass the clientId explicitly
      final isAndroid = !kIsWeb && Platform.isAndroid;

      _googleSignIn = GoogleSignIn(
        clientId: isAndroid ? null : _appleClientId,
        serverClientId: isAndroid ? _androidServerClientId : null,
        scopes: ['email', 'https://www.googleapis.com/auth/youtube.readonly'],
      );
      _initialized = true;
    }
  }

  Future<void> init() async {
    _ensureInitialized();

    _googleSignIn.onCurrentUserChanged.listen((account) {
      _currentUser = account;
    });

    // Try silent sign in
    try {
      final account = await _googleSignIn.signInSilently();

      if (account != null) {
        _currentUser = account;
        await _initYouTubeApi();

        // Verify we actually have YouTube access
        _hasValidYouTubeAccess = await _verifyAccess();

        if (!_hasValidYouTubeAccess) {
        }
      }
    } catch (e, stack) {
    }
  }

  Future<bool> signIn() async {
    _ensureInitialized();

    try {

      // Disconnect to clear any cached tokens with wrong scopes
      try {
        await _googleSignIn.disconnect();
      } catch (e) {
      }

      _currentUser = await _googleSignIn.signIn();

      if (_currentUser != null) {
        await _initYouTubeApi();

        // Verify we can actually access the API
        _hasValidYouTubeAccess = await _verifyAccess();

        if (_hasValidYouTubeAccess) {
          return true;
        } else {
          return false;
        }
      }
      return false;
    } catch (e, stack) {
      rethrow;
    }
  }

  Future<void> signOut() async {
    _ensureInitialized();

    try {
      await _googleSignIn.disconnect();
    } catch (e, stack) {
    }

    _currentUser = null;
    _youtubeApi = null;
    _hasValidYouTubeAccess = false;
  }

  Future<void> _initYouTubeApi() async {
    try {
      final httpClient = await _googleSignIn.authenticatedClient();
      if (httpClient != null) {
        _youtubeApi = yt.YouTubeApi(httpClient);
      } else {
      }
    } catch (e, stack) {
    }
  }

  /// Verify we can actually access the YouTube API with current credentials
  Future<bool> _verifyAccess() async {
    if (_youtubeApi == null) {
      return false;
    }

    try {
      // Try to fetch just 1 subscription to verify access
      final response = await _youtubeApi!.subscriptions.list(
        ['id'],
        mine: true,
        maxResults: 1,
      );
        'YouTube API test call succeeded, items: ${response.items?.length ?? 0}',
      );
      return true;
    } catch (e) {
      return false;
    }
  }
}
