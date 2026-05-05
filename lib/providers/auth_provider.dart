import 'package:flutter/foundation.dart';
import '../services/youtube_auth_service.dart';
import '../tube_shelf_config.dart';

class AuthProvider extends ChangeNotifier {
  final YouTubeAuthService _authService;
  bool _isLoading = false;
  bool _debugSignedIn = false;
  String? _errorMessage;

  AuthProvider(this._authService);

  bool get isSignedIn =>
      TubeShelfConfig.skipAuth ? _debugSignedIn : _authService.isSignedIn;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get userEmail => TubeShelfConfig.skipAuth
      ? 'debug@example.com'
      : _authService.currentUser?.email;
  String? get userName => TubeShelfConfig.skipAuth
      ? 'Debug User'
      : _authService.currentUser?.displayName;
  String? get userPhoto =>
      TubeShelfConfig.skipAuth ? null : _authService.currentUser?.photoUrl;

  Future<void> init() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    if (!TubeShelfConfig.skipAuth) {
      await _authService.init();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> signIn() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    bool success = false;
    try {
      if (TubeShelfConfig.skipAuth) {
        // Simulate a short delay for debug mode
        await Future.delayed(const Duration(milliseconds: 500));
        _debugSignedIn = true;
        success = true;
      } else {
        success = await _authService.signIn();
        if (!success) {
          _errorMessage = 'Sign in failed. Could not verify YouTube access.';
        }
      }
    } catch (e) {
      final errorStr = e.toString();
      if (errorStr.contains('keychain error')) {
        _errorMessage =
            'Keychain error: Please ensure you have "Signing & Capabilities" configured with a Team in Xcode.';
      } else if (errorStr.contains('canceled') ||
          errorStr.contains('ApiException: 12')) {
        _errorMessage = 'Sign in was canceled.';
      } else if (errorStr.contains('ApiException: 10')) {
        _errorMessage =
            'Google Sign-In configuration error. Please contact support.';
      } else if (errorStr.contains('ApiException: 7')) {
        _errorMessage =
            'Network error. Please check your connection and try again.';
      } else if (errorStr.contains('network_error') ||
          errorStr.contains('NetworkError')) {
        _errorMessage =
            'Network error. Please check your connection and try again.';
      } else {
        _errorMessage = 'Sign in failed. Please try again.';
      }
      success = false;
    }

    _isLoading = false;
    notifyListeners();

    return success;
  }

  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();

    if (TubeShelfConfig.skipAuth) {
      _debugSignedIn = false;
    } else {
      await _authService.signOut();
    }

    _isLoading = false;
    notifyListeners();
  }
}
