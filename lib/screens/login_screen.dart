import 'dart:convert';
import 'dart:io' show File, Platform;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../models/channel.dart';
import '../models/channel_group.dart';
import '../providers/auth_provider.dart';
import '../providers/subscriptions_provider.dart';
import '../services/storage_service.dart';
import '../tube_shelf_config.dart';
import '../widgets/user_switch_dialog.dart';
import 'add_channels_screen.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    'assets/app_icon.png',
                    width: 80,
                    height: 80,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'MyTubeShelf',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Organize your YouTube subscriptions\ninto custom groups',
                style: TextStyle(fontSize: 16, color: Colors.grey[400]),
                textAlign: TextAlign.center,
              ),
              if (TubeShelfConfig.debugMode) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange),
                  ),
                  child: const Text(
                    'Debug Mode: Using mock data\nNo YouTube account required',
                    style: TextStyle(fontSize: 12, color: Colors.orange),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              if (authProvider.errorMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.red.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.red,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          authProvider.errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 48),
              if (authProvider.isLoading)
                const Center(child: CircularProgressIndicator())
              else
                ElevatedButton.icon(
                  onPressed: () => _signIn(context),
                  icon: Icon(
                    TubeShelfConfig.debugMode ? Icons.play_arrow : Icons.login,
                  ),
                  label: Text(
                    TubeShelfConfig.debugMode
                        ? 'Enter Demo Mode'
                        : 'Connect YouTube',
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              if (!TubeShelfConfig.debugMode) ...[
                const SizedBox(height: 24),
                Text(
                  Platform.isMacOS
                      ? 'Your credentials are stored securely in your device\'s keychain,\n'
                            'not within the app. You may see a system prompt to allow this.\n\n'
                            'We only read your subscriptions. No posting or modifications.'
                      : 'We only read your subscriptions. No posting or modifications.',
                  style: TextStyle(fontSize: 14, color: Colors.grey[400]),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Center(
                  child: GestureDetector(
                    onTap: () => _addChannelsManually(context),
                    child: Text(
                      'Add channels manually (No login)',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[500],
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: GestureDetector(
                    onTap: () => _importFromPocketTube(context),
                    child: Text(
                      'Import from PocketTube via JSON file (No login)',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[500],
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signIn(BuildContext context) async {
    final authProvider = context.read<AuthProvider>();
    final subscriptionsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();

    final success = await authProvider.signIn();
    if (!success || !context.mounted) return;

    // Clear signed out flag since user is signing in
    await storageService.setSignedOut(false);

    final newUserEmail = authProvider.userEmail;
    final lastUserEmail = storageService.lastUserEmail;
    final groups = subscriptionsProvider.groups;

    for (final g in groups) {
    }

    // Check if there are groups from a different user
    final hasGroupsFromOtherUser =
        groups.isNotEmpty && groups.any((g) => g.userId != newUserEmail);

    // Check if signing in with a different account than last time
    final isDifferentUser =
        lastUserEmail != null &&
        !SubscriptionsProvider.isAnonUser(lastUserEmail) &&
        lastUserEmail != newUserEmail;


    // Show dialog if different user detected
    if (hasGroupsFromOtherUser || isDifferentUser) {
      final previousUser =
          lastUserEmail ??
          subscriptionsProvider.groups
              .firstWhere(
                (g) => g.userId != null && g.userId != newUserEmail,
                orElse: () => subscriptionsProvider.groups.first,
              )
              .userId ??
          'another account';

      final action = await showDialog<UserSwitchAction>(
        context: context,
        barrierDismissible: false,
        builder: (_) => UserSwitchDialog(
          previousUser: previousUser,
          newUser: newUserEmail ?? 'Unknown',
        ),
      );

      if (!context.mounted) return;

      if (action == null || action == UserSwitchAction.cancel) {
        await authProvider.signOut();
        return;
      }

      if (action == UserSwitchAction.replace) {
        await storageService.clearAll();
        subscriptionsProvider.clear();
      }
      // For merge: keep existing groups, just fetch new subscriptions
    }

    subscriptionsProvider.setCurrentUserEmail(newUserEmail);
    // Fetch channels from YouTube and groups from cloud on login
    await subscriptionsProvider.init(forceCloud: true);
    await subscriptionsProvider.fetchSubscriptions();
  }

  Future<void> _addChannelsManually(BuildContext context) async {
    final subscriptionsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();

    // Manual mode always uses the fixed _manual_ identity so all devices
    // on the same iCloud account share the same data.
    await storageService.setSignedOut(false);
    const userEmail = SubscriptionsProvider.manualUserId;
    subscriptionsProvider.setCurrentUserEmail(userEmail);

    // If another device cleared data, the deleted flag will be set.
    // Acknowledge it by resetting the flag so this device starts fresh.
    final isDeleted = await storageService.isManualDataDeleted();
    if (isDeleted) {
      await storageService.setManualDataDeleted(false);
    }

    // Check if channels already exist for this user
    var existingChannels = await storageService.loadChannels(
      forUserEmail: userEmail,
      forceCloud: true,
    );
      '[ManualMode] existingChannels count: ${existingChannels.length}',
    );

    // Debug: check what's actually in cloud storage
    final allChannels = await storageService.loadAllChannels(forceCloud: true);
    for (final c in allChannels) {
    }

    if (!context.mounted) return;

    if (existingChannels.isNotEmpty) {
      // Channels exist - load them and let AppRoot show HomeScreen
        '[ManualMode] Found channels, calling init(forceCloud: true)...',
      );
      await subscriptionsProvider.init(forceCloud: true);
    } else {
      // No channels - show AddChannelsScreen
      final result = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const AddChannelsScreen()),
      );

      // If channels were added, we need to trigger a rebuild
      // The main.dart AppRoot will detect channels exist and show HomeScreen
      if (result == true && context.mounted) {
        // Reload subscriptions to trigger UI update
        context.read<SubscriptionsProvider>().init();
      }
    }
  }

  Future<void> _importFromPocketTube(BuildContext context) async {
    final subscriptionsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();

    // Pick JSON file
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );

    if (result == null || result.files.isEmpty) return;

    final filePath = result.files.single.path;
    if (filePath == null) return;

    if (!context.mounted) return;

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final file = File(filePath);
      final jsonString = await file.readAsString();
      final Map<String, dynamic> data = json.decode(jsonString);

      // Parse channels and groups from PocketTube format
      final parseResult = SubscriptionsProvider.parsePocketTubeData(data);
      final channels = parseResult.channels;
      final groups = parseResult.groups;

      if (channels.isEmpty) {
        if (context.mounted) {
          Navigator.pop(context); // Dismiss loading
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No channels found in file')),
          );
        }
        return;
      }

      // Manual mode always uses the fixed _manual_ identity
      await storageService.setSignedOut(false);
      const userEmail = SubscriptionsProvider.manualUserId;
      subscriptionsProvider.setCurrentUserEmail(userEmail);

      // Acknowledge any pending deleted flag
      if (await storageService.isManualDataDeleted()) {
        await storageService.setManualDataDeleted(false);
      }

      // Save imported data stamped with current user (immediate so iCloud is
      // updated before AppRoot triggers init(forceCloud: true))
      await storageService.saveChannels(
        channels,
        forUserEmail: userEmail,
        immediate: true,
      );
      await storageService.saveGroups(
        groups,
        forUserEmail: userEmail,
        immediate: true,
      );

      // Initialize provider to load the imported data
      await subscriptionsProvider.init(forceCloud: false);

      // Kick off background refresh for missing titles
      subscriptionsProvider.refreshMissingTitles();

      if (context.mounted) {
        Navigator.pop(context); // Dismiss loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${channels.length} channels and ${groups.length} groups',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // Dismiss loading
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error importing file: $e')));
      }
    }
  }
}
