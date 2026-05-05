import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'services/youtube_auth_service.dart';
import 'services/subscription_service.dart';
import 'services/feed_service.dart';
import 'services/storage_service.dart';
import 'providers/auth_provider.dart';
import 'providers/subscriptions_provider.dart';
import 'providers/feed_provider.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'theme/app_theme.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

/// Workaround for iPadOS 26.1 bug where overlays close immediately
/// when triggered from buttons in the upper screen area.
/// See: https://github.com/flutter/flutter/issues/177992
class FilteringFlutterBinding extends WidgetsFlutterBinding {
  @override
  void handlePointerEvent(PointerEvent event) {
    if (event.position == Offset.zero) {
      return;
    }
    super.handlePointerEvent(event);
  }
}

void main() async {
  final widgetsBinding = FilteringFlutterBinding();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Initialize services
  final storageService = StorageService();
  await storageService.init();

  final authService = YouTubeAuthService();

  runApp(
    TubeShelfApp(storageService: storageService, authService: authService),
  );

  // No longer need native splash after first frame
  FlutterNativeSplash.remove();
}

class TubeShelfApp extends StatelessWidget {
  final StorageService storageService;
  final YouTubeAuthService authService;

  const TubeShelfApp({
    super.key,
    required this.storageService,
    required this.authService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<StorageService>.value(value: storageService),
        Provider<YouTubeAuthService>.value(value: authService),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(authService)..init(),
        ),
        ChangeNotifierProvider(
          create: (_) => SubscriptionsProvider(
            SubscriptionService(authService),
            storageService,
          )..init(),
        ),
        ChangeNotifierProvider(
          create: (_) => FeedProvider(FeedService(), storageService)..init(),
        ),
      ],
      child: MaterialApp(
        title: 'MyTubeShelf',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        home: const AppRoot(),
      ),
    );
  }
}

class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  bool _userEmailSynced = false;

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final subsProvider = context.watch<SubscriptionsProvider>();

    if (authProvider.isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Image(
            image: AssetImage('assets/app_icon.png'),
            width: 200,
            height: 200,
          ),
        ),
      );
    }

    // Show home if signed in OR if user has manually added channels
    final hasManualChannels =
        subsProvider.channels.isNotEmpty && !authProvider.isSignedIn;

    if (authProvider.isSignedIn || hasManualChannels) {
      // Sync user email and force a cloud reload when transitioning to HomeScreen
      if (!_userEmailSynced) {
        _userEmailSynced = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final subs = context.read<SubscriptionsProvider>();
          final storage = context.read<StorageService>();
          if (authProvider.isSignedIn) {
            // Clear signed-out flag — silent sign-in succeeded, so the
            // previous explicit sign-out no longer applies.
            await storage.setSignedOut(false);
            subs.setCurrentUserEmail(authProvider.userEmail);
          }
          // Ensure groups/channels are loaded from cloud (the LoginScreen
          // sign-in flow may still be running when AppRoot transitions here)
          subs.init(forceCloud: true);
        });
      }
      return const HomeScreen();
    }

    _userEmailSynced = false;
    return const LoginScreen();
  }
}
