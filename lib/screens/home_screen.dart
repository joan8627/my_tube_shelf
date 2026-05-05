import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tsc_app_update/tsc_app_update.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import '../models/channel.dart';
import '../models/channel_group.dart';
import '../providers/auth_provider.dart';
import '../providers/subscriptions_provider.dart';
import '../providers/feed_provider.dart';
import '../services/storage_service.dart';
import '../tube_shelf_config.dart';
import '../widgets/cached_thumbnail.dart';
import '../widgets/onboarding_dialog.dart';
import 'package:tsc_logger/tsc_logger.dart';
import 'add_channels_screen.dart';
import 'subscriptions_screen.dart';
import 'groups_screen.dart';
import 'feed_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  bool _initialCheckDone = false;
  int _secretTapCount = 0;
  DateTime? _lastSecretTap;

  final _screens = const [FeedScreen(), SubscriptionsScreen(), GroupsScreen()];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialCheckDone) {
      _initialCheckDone = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkOnboarding();
        _checkInitialTab();
      });
    }
  }

  void _checkOnboarding() {
    final storageService = context.read<StorageService>();
    final isManualMode = SubscriptionsProvider.isAnonUser(
      storageService.lastUserEmail,
    );

    // Skip onboarding for manual mode users
    if (isManualMode || storageService.isOnboardingCompleted) {
      _checkForAppUpdate();
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => OnboardingDialog(
        onDismiss: () {
          storageService.setOnboardingCompleted();
          Navigator.of(context).pop();
          // Check for updates after onboarding is dismissed
          _checkForAppUpdate();
        },
      ),
    );
  }

  void _checkForAppUpdate() {
    if (!mounted) return;
    AppUpdateService.checkForUpdate(
      context,
      bundleId: TubeShelfConfig.bundleId,
      buildVersion: TubeShelfConfig.buildVersion,
    );
  }

  void _checkInitialTab() {
    final subsProvider = context.read<SubscriptionsProvider>();

    // If no channels or all groups are empty, switch to subscriptions tab
    final hasNoChannels = subsProvider.channels.isEmpty;
    final allGroupsEmpty =
        subsProvider.groups.isEmpty ||
        subsProvider.groups.every((g) => g.channelIds.isEmpty);

    if (hasNoChannels || allGroupsEmpty) {
      setState(() => _currentIndex = 1); // Subscriptions tab

      // Auto-fetch subscriptions if empty
      if (hasNoChannels && !subsProvider.isLoading) {
        subsProvider.fetchSubscriptions();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subsProvider = context.watch<SubscriptionsProvider>();

    return Scaffold(
      body: SafeArea(child: _screens[_currentIndex]),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          if (index == 3) {
            // Account tab - show menu instead of navigating
            _showAccountMenu(context);
          } else {
            setState(() => _currentIndex = index);
          }
        },
        type: BottomNavigationBarType.fixed,
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Feed'),
          BottomNavigationBarItem(
            icon: Badge(
              isLabelVisible: subsProvider.ungroupedCount > 0,
              label: Text('${subsProvider.ungroupedCount}'),
              child: const Icon(Icons.subscriptions),
            ),
            label: 'Subscriptions',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.folder),
            label: 'Groups',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.account_circle),
            label: 'Account',
          ),
        ],
      ),
    );
  }

  void _showAccountMenu(BuildContext context) {
    final authProvider = context.read<AuthProvider>();
    final subsProvider = context.read<SubscriptionsProvider>();
    final feedProvider = context.read<FeedProvider>();
    final storageService = context.read<StorageService>();

    final isManualMode = !authProvider.isSignedIn;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () {
                  final now = DateTime.now();
                  if (_lastSecretTap != null &&
                      now.difference(_lastSecretTap!).inMilliseconds > 1000) {
                    _secretTapCount = 0;
                  }
                  _lastSecretTap = now;
                  _secretTapCount++;
                  if (_secretTapCount >= 5) {
                    _secretTapCount = 0;
                    Navigator.pop(context);
                    _showSecretMenu(this.context);
                  }
                },
                child: isManualMode
                    ? ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: const Text('Not currently signed in'),
                        subtitle: Text(
                          'Existing groups will still load',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      )
                    : ListTile(
                        leading: CachedAvatar(
                          imageUrl: authProvider.userPhoto,
                          fallbackText: authProvider.userName,
                        ),
                        title: Text(authProvider.userName ?? 'User'),
                        subtitle: Text(
                          authProvider.userEmail ?? '',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ),
              ),
              Divider(color: Colors.grey[800]),
              // if (isManualMode)
              //   ListTile(
              //     leading: const Icon(Icons.add_link),
              //     title: const Text('Add More Channels'),
              //     onTap: () {
              //       Navigator.pop(context);
              //       _navigateToAddChannels(context);
              //     },
              //   ),
              if (isManualMode) ...[
                ListTile(
                  leading: const Icon(Icons.login),
                  title: const Text('Connect YouTube Account'),
                  subtitle: Text(
                    'Import all your subscriptions',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _connectYouTubeAccount(this.context);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.file_upload),
                  title: const Text('Import from PocketTube'),
                  subtitle: Text(
                    'Select your PocketTube export file',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _importFromPocketTube(this.context);
                  },
                ),
              ],
              if (!isManualMode)
                ListTile(
                  leading: const Icon(Icons.refresh),
                  title: const Text('Refresh Subscriptions'),
                  subtitle: Text(
                    'Update after adding or removing channels',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  onTap: subsProvider.isLoading
                      ? null
                      : () {
                          Navigator.pop(context);
                          subsProvider.fetchSubscriptions();
                        },
                ),
              if (TubeShelfConfig.debugMode) ...[
                ListTile(
                  leading: const Icon(Icons.restore, color: Colors.orange),
                  title: const Text('Reset to Sample Data'),
                  subtitle: Text(
                    'Debug: Restore sample channels & groups',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    await subsProvider.resetToSampleData();
                    feedProvider.clearCache();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Reset to sample data')),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_sweep, color: Colors.orange),
                  title: const Text('Clear Feed Cache'),
                  subtitle: Text(
                    'Debug: Force reload videos',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    feedProvider.clearCache();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Feed cache cleared')),
                    );
                  },
                ),
                Divider(color: Colors.grey[800]),
              ],
              if (!isManualMode)
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  onTap: () async {
                    Navigator.pop(context);
                    await storageService.clearLocal();
                    await storageService.setSignedOut(true);
                    subsProvider.clear();
                    feedProvider.clearCache();
                    await authProvider.signOut();
                  },
                ),
              Divider(color: Colors.grey[800]),
              ListTile(
                leading: const Icon(Icons.file_download),
                title: const Text('Export Groups'),
                subtitle: Text(
                  'PocketTube-compatible JSON export',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _exportData(this.context, subsProvider);
                },
              ),
              Divider(color: Colors.grey[800]),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: Text(
                  isManualMode
                      ? 'Clear All Data'
                      : 'Reset groups and local cache',
                ),
                onTap: () async {
                  Navigator.pop(context);
                    '[ClearAllData] Bottom sheet closed, calling _clearAllData',
                  );
                  await _clearAllData(this.context);
                },
              ),
              Divider(color: Colors.grey[800]),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Builder(
                  builder: (context) {
                    final screenWidth = MediaQuery.of(context).size.width;
                    final isWide = screenWidth >= 450;
                    final videoAvailabilityButton = TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _showVideoAvailabilityDialog(this.context);
                      },
                      child: const Text(
                        'Video Availability',
                        style: TextStyle(fontSize: 12),
                      ),
                    );
                    final privacyButton = TextButton(
                      onPressed: () {
                        final url = Uri.parse(
                          'https://yourcompany.com/mytubeshelf#privacy',
                        );
                        launchUrl(url, mode: LaunchMode.externalApplication);
                      },
                      child: const Text(
                        'Privacy Policy',
                        style: TextStyle(fontSize: 12),
                      ),
                    );
                    final supportButton = TextButton(
                      onPressed: () {
                        final url = Uri.parse(
                          'mailto:mytubeshelf@yourcompany.com',
                        );
                        launchUrl(url);
                      },
                      child: const Text(
                        'Support',
                        style: TextStyle(fontSize: 12),
                      ),
                    );
                    const dot = Text(
                      ' • ',
                      style: TextStyle(color: Colors.grey),
                    );

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isWide)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              videoAvailabilityButton,
                              dot,
                              privacyButton,
                              dot,
                              supportButton,
                            ],
                          )
                        else ...[
                          videoAvailabilityButton,
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [privacyButton, dot, supportButton],
                          ),
                        ],
                        Text(
                          'v${TubeShelfConfig.buildVersion}',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showVideoAvailabilityDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This app shows videos using YouTube\'s public RSS feeds.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Because of that, some content isn\'t available here:',
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildBulletPoint(
                        'Only the ~15 most recent videos per channel',
                      ),
                      const SizedBox(height: 8),
                      _buildBulletPoint('No live streams or paid videos'),
                      const SizedBox(height: 8),
                      _buildBulletPoint(
                        'No access to your YouTube watch history (Only in-app views are known)',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'You don\'t need to stay signed in with YouTube, and we don\'t access your account - this is the tradeoff for better privacy and simpler access.',
                  style: TextStyle(color: Colors.grey[300]),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Got it'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBulletPoint(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('• ', style: TextStyle(color: Colors.grey[400])),
        Expanded(
          child: Text(text, style: TextStyle(color: Colors.grey[400])),
        ),
      ],
    );
  }

  void _showSecretMenu(BuildContext context) {
    final subsProvider = context.read<SubscriptionsProvider>();
    final authProvider = context.read<AuthProvider>();

    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Developer Tools',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            Divider(height: 1, color: Colors.grey[800]),
            ListTile(
              leading: const Icon(Icons.file_download),
              title: const Text('Export Data'),
              subtitle: const Text('Save channels & groups to JSON file'),
              onTap: () {
                Navigator.pop(context);
                _exportData(context, subsProvider);
              },
            ),
            if (authProvider.isSignedIn)
              ListTile(
                leading: const Icon(Icons.person_add),
                title: const Text('Claim Unclaimed Groups'),
                subtitle: Text(
                  'Assign groups with no owner to ${authProvider.userEmail}',
                ),
                onTap: () {
                  Navigator.pop(context);
                  _claimUnclaimedGroups(context);
                },
              ),
            ListTile(
              leading: const Icon(Icons.list_alt),
              title: const Text('View System Logs'),
              subtitle: const Text('Inspect app logs and sync status'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const OperationsViewerScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.cloud_upload),
              title: const Text('Force Sync to Cloud'),
              subtitle: const Text('Save all channels & groups to iCloud now'),
              onTap: () {
                Navigator.pop(context);
                _forceSyncToCloud(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _forceSyncToCloud(BuildContext context) async {
    final subsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();
    final userEmail = subsProvider.currentUserEmail;

      '[ForceSyncToCloud] Channels: ${subsProvider.channels.length}, Groups: ${subsProvider.groups.length}',
    );

    try {
      // Save channels immediately to cloud
      await storageService.saveChannels(
        subsProvider.channels,
        forUserEmail: userEmail,
        immediate: true,
      );

      // Save groups immediately to cloud
      await storageService.saveGroups(
        subsProvider.groups,
        forUserEmail: userEmail,
        immediate: true,
      );

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Synced ${subsProvider.channels.length} channels and ${subsProvider.groups.length} groups to cloud',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Sync failed: $e')));
      }
    }
  }

  Future<void> _exportData(
    BuildContext context,
    SubscriptionsProvider subsProvider,
  ) async {
    try {
      final Map<String, dynamic> data = {};

      // Group data: GroupName -> List of ChannelIDs
      for (final group in subsProvider.groups) {
        data[group.name] = group.channelIds.toList();
      }

      // Metadata enhancement: ID -> {title, thumbnailUrl}
      final Map<String, dynamic> channelMeta = {};
      for (final channel in subsProvider.channels) {
        channelMeta[channel.id] = {
          'title': channel.title,
          'thumbnailUrl': channel.thumbnailUrl,
        };
      }
      data['ysc_channels'] = channelMeta;
      data['ysc_meta'] = {
        'exportedAt': DateTime.now().toIso8601String(),
        'app': 'MyTubeShelf',
      };

      final jsonString = const JsonEncoder.withIndent('  ').convert(data);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'mytubeshelf_export_$timestamp.json';

      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/$fileName');
      await file.writeAsString(jsonString);

      // Get the render box for iPad share popover positioning
      final box = context.findRenderObject() as RenderBox?;
      final sharePositionOrigin = box != null
          ? box.localToGlobal(Offset.zero) & box.size
          : const Rect.fromLTWH(0, 0, 100, 100);

      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'MyTubeShelf Export',
        sharePositionOrigin: sharePositionOrigin,
      );

      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Data exported')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
  }

  void _navigateToAddChannels(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddChannelsScreen()),
    );
  }

  Future<void> _claimUnclaimedGroups(BuildContext context) async {
    final authProvider = context.read<AuthProvider>();
    final subsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();

    if (!authProvider.isSignedIn || authProvider.userEmail == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Must be signed in to claim groups')),
      );
      return;
    }

    final userEmail = authProvider.userEmail!;

    // Load all groups/channels from cloud to find claimable items
    final allGroups = await storageService.loadAllGroups(forceCloud: true);
    final allChannels = await storageService.loadAllChannels(forceCloud: true);
      '[ClaimGroups] Total channels in storage: ${allChannels.length}',
    );

    // Claim groups with null userId or _cleared_* tombstone userId
    int claimedGroupsCount = 0;
    for (final group in allGroups) {
      if (group.userId == null ||
          (group.userId != null && group.userId!.startsWith('_cleared_'))) {
          '[ClaimGroups] Claiming group "${group.name}" (was userId: ${group.userId})',
        );
        group.userId = userEmail;
        claimedGroupsCount++;
      }
    }

    // Claim channels with null userId or _cleared_* tombstone userId
    int claimedChannelsCount = 0;
    final updatedChannels = allChannels.map((c) {
      if (c.userId == null ||
          (c.userId != null && c.userId!.startsWith('_cleared_'))) {
          '[ClaimGroups] Claiming channel "${c.title}" (was userId: ${c.userId})',
        );
        claimedChannelsCount++;
        return Channel(
          id: c.id,
          title: c.title,
          userId: userEmail,
          description: c.description,
          thumbnailUrl: c.thumbnailUrl,
          customUrl: c.customUrl,
          subscribedAt: c.subscribedAt,
        );
      }
      return c;
    }).toList();

    if (claimedGroupsCount > 0 || claimedChannelsCount > 0) {
        '[ClaimGroups] Saving $claimedGroupsCount claimed groups and $claimedChannelsCount claimed channels...',
      );
      // Save the full list directly (not filtered by user) since we already
      // have all items with corrected userIds.
      await storageService.saveGroups(allGroups, immediate: true);
      await storageService.saveChannels(updatedChannels, immediate: true);
      subsProvider.setCurrentUserEmail(userEmail);
      await subsProvider.init(forceCloud: true);
    } else {
        '[ClaimGroups] No unclaimed or cleared groups/channels found.',
      );
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Claimed $claimedGroupsCount groups and $claimedChannelsCount channels for $userEmail',
          ),
        ),
      );
    }
  }

  Future<void> _connectYouTubeAccount(BuildContext context) async {
    // Capture all providers BEFORE async gap to avoid context issues
    final authProvider = context.read<AuthProvider>();
    final subsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();
    final feedProvider = context.read<FeedProvider>();

    // Warn if there are existing groups that will be bound to the YouTube account
    if (subsProvider.groups.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Link existing groups?'),
          content: Text(
            'Your ${subsProvider.groups.length} group(s) will be linked to your YouTube account.\n\n'
            'If you want a fresh start instead, cancel and clear your data first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (proceed != true || !context.mounted) return;
    }

    final success = await authProvider.signIn();
    if (!success) {
      return;
    }
    // Note: We don't check context.mounted here because we already captured
    // the providers above. We'll check mounted only before setState.

      '[ConnectYouTube] Current channels: ${subsProvider.channels.length}',
    );
      '[ConnectYouTube] Current groups: ${subsProvider.groups.length}',
    );
      '[ConnectYouTube] isLoading before clear: ${subsProvider.isLoading}',
    );

    // Reassign existing anon/manual data to the new Google email
    final oldUser = subsProvider.currentUserEmail;
    final newEmail = authProvider.userEmail;
    if (oldUser != null &&
        newEmail != null &&
        SubscriptionsProvider.isAnonUser(oldUser)) {
        '[ConnectYouTube] Reassigning data from $oldUser to $newEmail',
      );
      await storageService.reassignUser(oldUser, newEmail);
    }

    // Clear local data first so we don't mix users
    await storageService.clearLocal();

    // Clear signed out flag
    await storageService.setSignedOut(false);
    feedProvider.clearCache();

    // Clear provider state first
    subsProvider.clear();

    // Set new user email AFTER clear (clear doesn't reset email)
    subsProvider.setCurrentUserEmail(newEmail);
      '[ConnectYouTube] Provider currentUserEmail: ${subsProvider.currentUserEmail}',
    );

    // Reload data for this user (groups filtered by user email from iCloud)
    await subsProvider.init();
      '[ConnectYouTube] After init - channels: ${subsProvider.channels.length}, groups: ${subsProvider.groups.length}, isLoading: ${subsProvider.isLoading}',
    );

    // Fetch YouTube subscriptions
    await subsProvider.fetchSubscriptions();
      '[ConnectYouTube] After fetch - channels: ${subsProvider.channels.length}, groups: ${subsProvider.groups.length}',
    );

    // Switch to Subscriptions tab
    if (mounted) {
      setState(() {
        _currentIndex = 1;
      });
    }
  }

  Future<void> _clearAllData(BuildContext context) async {
    final subsProvider = context.read<SubscriptionsProvider>();
    final userEmail =
        subsProvider.currentUserEmail ??
        context.read<StorageService>().lastUserEmail;
    final isManualMode = SubscriptionsProvider.isAnonUser(userEmail);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isManualMode ? 'Clear All Data?' : 'Clear Data?'),
        content: Text(
          isManualMode
              ? 'Clear groups and channels added in this app? This cannot be undone.'
              : 'This will reset your groups and local cache. Your YouTube subscriptions can be re-fetched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final feedProvider = context.read<FeedProvider>();
    final storageService = context.read<StorageService>();

      '[ClearAllData] Before clear - channels: ${subsProvider.channels.length}, groups: ${subsProvider.groups.length}',
    );

    if (userEmail != null && isManualMode) {
      // Manual mode: overwrite cloud data with empty arrays (don't tombstone)
      // and set the deleted flag so other devices know to clear too.
      await storageService.clearManualUserData(userEmail);
      await storageService.setManualDataDeleted(true);
    } else if (userEmail != null) {
      // Signed-in user: tombstone their data
      await storageService.clearAllForUser(userEmail);
    } else {
      // Fallback to local-only clear if no user context
      await storageService.clearAll();
    }

    feedProvider.clearCache();

    // Clear provider state and assign a fresh identity
    subsProvider.clear();
    if (isManualMode) {
      // Stay on the fixed manual ID so the user can add channels again
      subsProvider.setCurrentUserEmail(SubscriptionsProvider.manualUserId);
    } else {
      final newAnonUser = SubscriptionsProvider.generateAnonUser();
      subsProvider.setCurrentUserEmail(newAnonUser);
    }
      '[ClearAllData] After provider clear - channels: ${subsProvider.channels.length}, groups: ${subsProvider.groups.length}',
    );

    // Reinitialize provider to reload from storage (should be empty for new anon user)
      '[ClearAllData] Reinitializing provider with forceCloud: true...',
    );
    await subsProvider.init(forceCloud: true);
      '[ClearAllData] After init - channels: ${subsProvider.channels.length}, groups: ${subsProvider.groups.length}',
    );

    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('All data cleared')));
      setState(() {
        _currentIndex = 1; // Switch to subscriptions tab
      });
    }
  }

  Future<void> _importFromPocketTube(BuildContext context) async {
    final subscriptionsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();
    final feedProvider = context.read<FeedProvider>();

    // Warn if there's existing data that will be merged
    if (subscriptionsProvider.groups.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Merge with existing data?'),
          content: Text(
            'You already have ${subscriptionsProvider.groups.length} group(s). '
            'Imported data will be merged with your existing groups and channels.\n\n'
            'If you want a fresh start instead, cancel and clear your data first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Merge & Import'),
            ),
          ],
        ),
      );
      if (proceed != true || !context.mounted) return;
    }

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

      // Ensure user has an identity for imported data
      await storageService.setSignedOut(false);
      var userEmail = subscriptionsProvider.currentUserEmail;
      if (userEmail == null) {
        userEmail = SubscriptionsProvider.manualUserId;
        subscriptionsProvider.setCurrentUserEmail(userEmail);
      }

      // Save imported data stamped with current user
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

      // Clear feed cache since channels changed
      feedProvider.clearCache();

      // Initialize provider to load the imported data
      await subscriptionsProvider.init(forceCloud: false);

      // Kick off background refresh for missing titles/thumbs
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
