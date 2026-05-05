import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../models/channel.dart';
import '../models/channel_group.dart';
import '../services/subscription_service.dart';
import '../services/storage_service.dart';
import '../services/mock_data_service.dart';
import '../tube_shelf_config.dart';
import '../services/channel_lookup_service.dart';

import 'package:tsc_logger/tsc_logger.dart';

enum SubscriptionFilter { all, ungrouped }

class SubscriptionsProvider extends ChangeNotifier {
  final LoggingService _logger = LoggingService.getInstance();
  final SubscriptionService _subscriptionService;
  final StorageService _storageService;
  final _uuid = const Uuid();
  final _lookupService = ChannelLookupService();

  List<Channel> _channels = [];
  List<ChannelGroup> _groups = [];
  bool _isLoading = false;
  String? _error;
  SubscriptionFilter _filter = SubscriptionFilter.all;
  String _searchQuery = '';

  String? _currentUserEmail;
  bool _isAuthError = false;

  /// The fixed identity used by all manual-mode (non-signed-in) users.
  /// Using a deterministic ID ensures data syncs across devices via iCloud.
  static const String manualUserId = '_manual_';

  /// Generate a unique anonymous user identity.
  /// Used only when a fresh, isolated identity is needed (e.g. after clearing data
  /// for a signed-in user). For manual mode, prefer [manualUserId].
  static String generateAnonUser() =>
      '_anon_${DateTime.now().millisecondsSinceEpoch}';

  /// Check if a user identity is an anonymous (non-signed-in) user.
  static bool isAnonUser(String? email) =>
      email != null && (email.startsWith('_anon_') || email == '_manual_');

  SubscriptionsProvider(this._subscriptionService, this._storageService) {
    _onDataChangedSubscription = _storageService.onDataChanged.listen((_) {
      _logger.i(
        '[SubsProvider] Cloud data changed, re-initializing from cloud...',
      );
      _handleCloudDataChanged();
    });
  }

  Future<void> _handleCloudDataChanged() async {
    // For manual-mode users, check if another device set the deleted flag.
    if (isAnonUser(_currentUserEmail)) {
      final deleted = await _storageService.isManualDataDeleted();
      if (deleted) {
        _logger.i(
          '[SubsProvider] Manual data deleted flag detected, clearing local state...',
        );
        // Overwrite local state with empty data
        _channels = [];
        _groups = [];
        await _storageService.saveChannels([], forUserEmail: _currentUserEmail);
        await _storageService.saveGroups([], forUserEmail: _currentUserEmail);
        // Reset the flag so this device is ready for new content
        await _storageService.setManualDataDeleted(false);
        notifyListeners();
        return;
      }
    }
    init(forceCloud: true);
  }

  late final dynamic _onDataChangedSubscription;

  @override
  void dispose() {
    _onDataChangedSubscription.cancel();
    super.dispose();
  }

  List<Channel> get channels => _channels;
  String? get currentUserEmail => _currentUserEmail;

  void setCurrentUserEmail(String? email) {
    _currentUserEmail = email;
    _storageService.setLastUserEmail(email);
  }

  List<ChannelGroup> get groups => _groups;
  bool get isLoading => _isLoading;
  String? get error => _error;
  SubscriptionFilter get filter => _filter;
  String get searchQuery => _searchQuery;
  bool get isAuthError => _isAuthError;

  List<Channel> get filteredChannels {
    var filtered = _channels;

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered
          .where((c) => c.title.toLowerCase().contains(query))
          .toList();
    }

    // Apply group filter
    if (_filter == SubscriptionFilter.ungrouped) {
      final groupedChannelIds = <String>{};
      for (final group in _groups) {
        groupedChannelIds.addAll(group.channelIds);
      }
      filtered = filtered
          .where((c) => !groupedChannelIds.contains(c.id))
          .toList();
    }

    return filtered;
  }

  int get ungroupedCount {
    final groupedChannelIds = <String>{};
    for (final group in _groups) {
      groupedChannelIds.addAll(group.channelIds);
    }
    return _channels.where((c) => !groupedChannelIds.contains(c.id)).length;
  }

  // Selection state
  final Set<String> _selectedChannelIds = {};
  bool _isSelectionMode = false;

  Set<String> get selectedChannelIds => _selectedChannelIds;
  bool get isSelectionMode =>
      _isSelectionMode || _selectedChannelIds.isNotEmpty;

  void enterSelectionMode() {
    _isSelectionMode = true;
    notifyListeners();
  }

  void exitSelectionMode() {
    _isSelectionMode = false;
    _selectedChannelIds.clear();
    notifyListeners();
  }

  void toggleChannelSelection(String channelId) {
    if (_selectedChannelIds.contains(channelId)) {
      _selectedChannelIds.remove(channelId);
    } else {
      _selectedChannelIds.add(channelId);
    }
    notifyListeners();
  }

  void clearSelection() {
    exitSelectionMode();
  }

  void selectAll() {
    _selectedChannelIds.addAll(filteredChannels.map((c) => c.id));
    notifyListeners();
  }

  Future<void> addChannelsToGroup(
    List<String> channelIds,
    String groupId,
  ) async {
    final group = _groups.firstWhere((g) => g.id == groupId);
    bool changed = false;
    for (final channelId in channelIds) {
      if (!group.channelIds.contains(channelId)) {
        group.addChannel(channelId);
        changed = true;
      }
    }
    if (changed) {
      group.updatedAt = DateTime.now();
      await _storageService.saveGroups(
        _groups,
        forUserEmail: _currentUserEmail,
      );
      notifyListeners();
    }
  }

  Future<void> init({bool forceCloud = false}) async {
    _currentUserEmail ??= _storageService.lastUserEmail;
    if (_currentUserEmail == null) {
      _currentUserEmail = generateAnonUser();
      setCurrentUserEmail(_currentUserEmail);
    }
      '[SubsProvider.init] Starting, currentUserEmail: $_currentUserEmail, forceCloud: $forceCloud',
    );
    _isLoading = true;
    notifyListeners();

    try {
      _channels = await _storageService.loadChannels(
        forUserEmail: _currentUserEmail,
        forceCloud: forceCloud,
      );

      // If local is empty and we didn't force cloud, try cloud
      if (_channels.isEmpty && !forceCloud) {
        _channels = await _storageService.loadChannels(
          forUserEmail: _currentUserEmail,
          forceCloud: true,
        );
          '[SubsProvider.init] After cloud retry: ${_channels.length} channels',
        );
      }

      // Load groups filtered by current user email
      _groups = await _storageService.loadGroups(
        forUserEmail: _currentUserEmail,
        forceCloud: forceCloud,
      );
        '[SubsProvider.init] Loaded ${_groups.length} groups for user $_currentUserEmail',
      );

      // If local is empty and we didn't force cloud, try cloud
      if (_groups.isEmpty && !forceCloud) {
        _groups = await _storageService.loadGroups(
          forUserEmail: _currentUserEmail,
          forceCloud: true,
        );
          '[SubsProvider.init] After cloud retry: ${_groups.length} groups',
        );
      }

      // Deduplicate groups with same name (merge channels, keep newer)
      final deduped = _deduplicateGroups(_groups);
      if (deduped.length != _groups.length) {
          '[SubsProvider.init] Deduplicated ${_groups.length} -> ${deduped.length} groups',
        );
        _groups = deduped;
        await _storageService.saveGroups(
          _groups,
          forUserEmail: _currentUserEmail,
        );
      }

      _error = null;
    } catch (e) {
      _error = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Merge groups with duplicate names (case-insensitive).
  /// Keeps the most recently updated group and merges channel IDs.
  List<ChannelGroup> _deduplicateGroups(List<ChannelGroup> groups) {
    final Map<String, ChannelGroup> seen = {};

    for (final group in groups) {
      final key = '${group.userId ?? ''}::${group.name.toLowerCase()}';
      if (seen.containsKey(key)) {
        final existing = seen[key]!;
        // Merge channel IDs into the newer group
        final merged = existing.updatedAt.isAfter(group.updatedAt)
            ? existing
            : group;
        final other = merged == existing ? group : existing;

        // Add channels from the other group
        for (final channelId in other.channelIds) {
          if (!merged.channelIds.contains(channelId)) {
            merged.channelIds.add(channelId);
          }
        }
        seen[key] = merged;
      } else {
        seen[key] = group;
      }
    }

    return seen.values.toList();
  }

  void clear() {
      '[SubsProvider.clear] Clearing state, keeping email: $_currentUserEmail',
    );
    _channels = [];
    _groups = [];
    setCurrentUserEmail(null);
    _isLoading = false;
    _error = null;
    _selectedChannelIds.clear();
    _isSelectionMode = false;
    notifyListeners();
  }

  Future<void> fetchSubscriptions() async {
      '[SubsProvider.fetchSubscriptions] Starting, isLoading: $_isLoading',
    );
    if (_isLoading) {
        '[SubsProvider.fetchSubscriptions] Already loading, returning early',
      );
      return;
    }
    _isLoading = true;
    _error = null;
    _isAuthError = false;
    notifyListeners();

    try {
      if (TubeShelfConfig.debugMode) {
        // In debug mode, use sample channels
          '[SubsProvider.fetchSubscriptions] Debug mode, using mock data',
        );
        await Future.delayed(const Duration(milliseconds: 300));
        _channels = MockDataService.mockChannels;
      } else {
          '[SubsProvider.fetchSubscriptions] Fetching from YouTube...',
        );
        _channels = await _subscriptionService.fetchSubscriptions();
      }
        '[SubsProvider.fetchSubscriptions] Fetched ${_channels.length} channels',
      );
      await _storageService.saveChannels(
        _channels,
        forUserEmail: _currentUserEmail,
        immediate: true, // Save to cloud immediately after YouTube fetch
      );
      _error = null;
      _isAuthError = false;
    } on AuthenticationException catch (e) {
      _isAuthError = true;
      _error = e.toString();
    } catch (e) {
      _error = e.toString();
      _isAuthError = false;
    }

    _isLoading = false;
    notifyListeners();
  }

  void setFilter(SubscriptionFilter filter) {
    _filter = filter;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  // Group management

  /// Check if a group name already exists (case-insensitive)
  bool groupNameExists(String name, {String? excludeGroupId}) {
    final normalizedName = name.trim().toLowerCase();
    return _groups.any(
      (g) => g.name.toLowerCase() == normalizedName && g.id != excludeGroupId,
    );
  }

  /// Creates a new group. Returns null if name already exists.
  Future<ChannelGroup?> createGroup(String name) async {
    if (groupNameExists(name)) {
      return null;
    }
    final group = ChannelGroup(
      id: _uuid.v4(),
      name: name.trim(),
      userId: _currentUserEmail,
    );
    _groups.add(group);
    await _storageService.saveGroups(_groups, forUserEmail: _currentUserEmail);
    notifyListeners();
    return group;
  }

  /// Renames a group. Returns false if name already exists.
  Future<bool> renameGroup(String groupId, String newName) async {
    if (groupNameExists(newName, excludeGroupId: groupId)) {
      return false;
    }
    final index = _groups.indexWhere((g) => g.id == groupId);
    if (index != -1) {
      _groups[index].name = newName.trim();
      _groups[index].updatedAt = DateTime.now();
      await _storageService.saveGroups(
        _groups,
        forUserEmail: _currentUserEmail,
      );
      notifyListeners();
      return true;
    }
    return false;
  }

  Future<void> deleteGroup(String groupId) async {
    _groups.removeWhere((g) => g.id == groupId);
    await _storageService.saveGroups(_groups, forUserEmail: _currentUserEmail);
    notifyListeners();
  }

  Future<void> reorderGroups(int oldIndex, int newIndex) async {
    // ReorderableListView passes newIndex as if the item is still in the list
    // So we need to adjust when moving down
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    final group = _groups.removeAt(oldIndex);
    _groups.insert(newIndex, group);
    await _storageService.saveGroups(_groups, forUserEmail: _currentUserEmail);
    notifyListeners();
  }

  Future<void> addChannelToGroup(String channelId, String groupId) async {
    final group = _groups.firstWhere((g) => g.id == groupId);
    group.addChannel(channelId);
    await _storageService.saveGroups(_groups, forUserEmail: _currentUserEmail);
    notifyListeners();
  }

  Future<void> removeChannelFromGroup(String channelId, String groupId) async {
    final group = _groups.firstWhere((g) => g.id == groupId);
    group.removeChannel(channelId);
    await _storageService.saveGroups(_groups, forUserEmail: _currentUserEmail);
    notifyListeners();
  }

  List<ChannelGroup> getGroupsForChannel(String channelId) {
    return _groups.where((g) => g.containsChannel(channelId)).toList();
  }

  List<Channel> getChannelsForGroup(String groupId) {
    final group = _groups.firstWhere(
      (g) => g.id == groupId,
      orElse: () => ChannelGroup(id: '', name: ''),
    );
    return _channels.where((c) => group.channelIds.contains(c.id)).toList();
  }

  bool isChannelInGroup(String channelId, String groupId) {
    final group = _groups.firstWhere(
      (g) => g.id == groupId,
      orElse: () => ChannelGroup(id: '', name: ''),
    );
    return group.containsChannel(channelId);
  }

  Future<void> toggleChannelInGroup(String channelId, String groupId) async {
    if (isChannelInGroup(channelId, groupId)) {
      await removeChannelFromGroup(channelId, groupId);
    } else {
      await addChannelToGroup(channelId, groupId);
    }
  }

  /// Reset to sample channels (debug only)
  Future<void> resetToSampleData() async {
    if (!TubeShelfConfig.debugMode) return;

    _channels = MockDataService.mockChannels;
    _groups = MockDataService.mockGroups;
    await _storageService.saveChannels(
      _channels,
      forUserEmail: _currentUserEmail,
    );
    await _storageService.saveGroups(_groups, forUserEmail: _currentUserEmail);
    notifyListeners();
  }

  /// Refreshes titles for channels where the title is just the ID (common after import).
  Future<void> refreshMissingTitles() async {
    final channelsToFix = _channels.where((c) => c.title == c.id).toList();
    if (channelsToFix.isEmpty) return;

      '[SubsProvider] Refreshing titles for ${channelsToFix.length} channels...',
    );

    bool changed = false;
    for (final channelToFix in channelsToFix) {
      try {
        final fresh = await _lookupService.fetchChannelById(channelToFix.id);
        if (fresh != null && fresh.title != fresh.id) {
          final index = _channels.indexWhere((c) => c.id == channelToFix.id);
          if (index != -1) {
            // Keep existing fields if fresh is missing them, but update title and thumbnail
            _channels[index] = Channel(
              id: channelToFix.id,
              title: fresh.title,
              userId: channelToFix.userId,
              thumbnailUrl: fresh.thumbnailUrl ?? channelToFix.thumbnailUrl,
              description: fresh.description ?? channelToFix.description,
              customUrl: fresh.customUrl ?? channelToFix.customUrl,
              subscribedAt: channelToFix.subscribedAt ?? fresh.subscribedAt,
            );
            changed = true;
          }
        }
      } catch (e) {
          '[SubsProvider] Error refreshing channel ${channelToFix.id}: $e',
        );
      }
    }

    if (changed) {
      await _storageService.saveChannels(
        _channels,
        forUserEmail: _currentUserEmail,
      );
      notifyListeners();
    }
  }

  /// Parse PocketTube JSON format into channels and groups.
  static PocketTubeParseResult parsePocketTubeData(Map<String, dynamic> data) {
    const uuid = Uuid();
    final channels = <Channel>[];
    final groups = <ChannelGroup>[];
    final seenChannelIds = <String>{};

    // Extract channel metadata if present (our enhancement)
    final channelMetadata = data['ysc_channels'] as Map<String, dynamic>? ?? {};

    // Keys to ignore (PocketTube metadata)
    const metadataKeys = {
      'ysc_collection',
      'ysc_deck',
      'ysc_meta',
      'ysc_popup',
      'ysc_settings',
      'ysc_channels', // Our added key
    };

    for (final entry in data.entries) {
      final key = entry.key;
      final value = entry.value;

      if (metadataKeys.contains(key)) continue;

      if (value is List) {
        final channelIds = <String>[];
        for (final item in value) {
          if (item is String) {
            final channelId = item;
            channelIds.add(channelId);

            if (!seenChannelIds.contains(channelId)) {
              seenChannelIds.add(channelId);

              // Use metadata if available
              final meta = channelMetadata[channelId] as Map<String, dynamic>?;
              channels.add(
                Channel(
                  id: channelId,
                  title: meta?['title'] as String? ?? channelId,
                  thumbnailUrl: meta?['thumbnailUrl'] as String?,
                ),
              );
            }
          }
        }

        if (channelIds.isNotEmpty) {
          groups.add(
            ChannelGroup(id: uuid.v4(), name: key, channelIds: channelIds),
          );
        }
      }
    }

    return PocketTubeParseResult(channels: channels, groups: groups);
  }
}

class PocketTubeParseResult {
  final List<Channel> channels;
  final List<ChannelGroup> groups;

  PocketTubeParseResult({required this.channels, required this.groups});
}
