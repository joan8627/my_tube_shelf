import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:tsc_data_storage/tsc_data_storage.dart';
import '../models/channel.dart';
import '../models/channel_group.dart';
import 'package:tsc_logger/tsc_logger.dart';

class StorageService {
  final LoggingService _logger = LoggingService.getInstance();
  static const String _channelsKey = 'tube_shelf_channels';
  static const String _groupsKey = 'tube_shelf_groups';
  static const String _viewedVideosKey = 'tube_shelf_viewed_videos';
  static const String _onboardingCompletedKey =
      'tube_shelf_onboarding_completed';
  static const String _lastSelectedGroupIdKey = 'tube_shelf_last_group_id';
  static const String _lastUserEmailKey = 'tube_shelf_last_user_email';
  static const String _signedOutKey = 'tube_shelf_signed_out';
  static const String _manualDeletedKey = 'tube_shelf_manual_deleted';
  static const int _maxViewedVideoIdsCount = 10000;

  late SharedPreferences _prefs;
  late DataStorageService _cloudService;

  // In-memory cache
  List<Channel>? _cachedChannels;
  List<ChannelGroup>? _cachedGroups;
  String? _lastCloudSavedChannelsJson;
  String? _lastCloudSavedGroupsJson;

  // Debounce timers
  Timer? _cloudSaveTimer;
  Set<String>? _cachedViewedVideoIds;
  String? _lastCloudSavedViewedVideosJson;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();

    // Initialize cloud storage service (iCloud + Firestore)
    // Even if one fails, we want the app to work locally
    try {
      _cloudService = CloudDataStorageService(
        useICloud: true,
        useFirestore: false, //release tube
      );
      await _cloudService.initialize();

      // Kickstart iCloud sync for new devices/installs
      _logger.i(
        '[StorageService] Checking if kickstart is needed. isSignedOut: $isSignedOut',
      );
      if (!isSignedOut) {
        _logger.i('[StorageService] Triggering iCloud kickstart write...');
        _cloudService
            .saveString('last_sync_trigger', DateTime.now().toIso8601String())
            .then((_) {
              _logger.i('[StorageService] iCloud kickstart write COMPLETED');
            })
            .catchError((e) {
              _logger.e('[StorageService] iCloud kickstart write FAILED: $e');
            });
      }

      // Listen for cloud data changes (e.g. from other devices)
      _cloudService.onDataChanged.listen((_) {
        _logger.i(
          '[StorageService] Cloud data changed externally, clearing in-memory cache',
        );
        _cachedChannels = null;
        _cachedGroups = null;
        _cachedViewedVideoIds = null;
      });
    } catch (e) {
      _logger.e('Error initializing cloud storage: $e');
    }
  }

  // Channels
  Future<List<Channel>> loadChannels({
    String? forUserEmail,
    bool forceCloud = false,
  }) async {
    // If user explicitly signed out on this device, don't load from cloud
    if (isSignedOut) {
        '[StorageService.loadChannels] isSignedOut=true, returning empty',
      );
      return [];
    }

    // Return in-memory cache if available and not forcing cloud
    if (!forceCloud && _cachedChannels != null) {
        '[StorageService.loadChannels] Using in-memory cache (${_cachedChannels!.length} total)',
      );
      if (forUserEmail != null) {
        final filtered = _cachedChannels!
            .where((c) => c.userId == forUserEmail || c.userId == null)
            .toList();
          '[StorageService.loadChannels] Filtered for $forUserEmail: ${filtered.length}',
        );
        return filtered;
      }
      return [];
    }

    String? jsonString;
    if (forceCloud) {
      try {
        jsonString = await _cloudService.readString(_channelsKey);
        if (jsonString != null) {
          await _prefs.setString(_channelsKey, jsonString);
          _lastCloudSavedChannelsJson = jsonString;
        } else {
        }
      } catch (e) {
          '[StorageService.loadChannels] Error loading from cloud: $e',
        );
      }
    }

    // Fallback to local storage if not forcing cloud or cloud hit failed
    if (jsonString == null) {
      jsonString = _prefs.getString(_channelsKey);
      _logger.i(
        '[StorageService.loadChannels] Using local persistent cache: ${jsonString != null ? "${jsonString.length} bytes" : "null"}',
      );
    }

    if (jsonString == null) {
        '[StorageService.loadChannels] No data found, returning empty',
      );
      _cachedChannels = [];
      return [];
    }

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      final allChannels = jsonList.map((j) => Channel.fromJson(j)).toList();
      _cachedChannels = allChannels;
        '[StorageService.loadChannels] Parsed ${allChannels.length} channels from JSON',
      );

      // Filter by user email if provided; return empty if no user context
      if (forUserEmail != null) {
        final filtered = allChannels
            .where((c) => c.userId == forUserEmail || c.userId == null)
            .toList();
          '[StorageService.loadChannels] Filtered for $forUserEmail: ${filtered.length} of ${allChannels.length}',
        );
        return filtered;
      }
      return [];
    } catch (e) {
      _logger.e('[StorageService.loadChannels] Error parsing JSON: $e');
      return [];
    }
  }

  // Load all channels without filtering (for saving back to cloud)
  Future<List<Channel>> loadAllChannels({bool forceCloud = false}) async {
    if (!forceCloud && _cachedChannels != null) {
      return _cachedChannels!;
    }

    String? jsonString;
    if (forceCloud) {
      try {
        jsonString = await _cloudService.readString(_channelsKey);
      } catch (e) {
        _logger.e('Error loading channels from cloud: $e');
      }
    }

    if (jsonString == null) {
      jsonString = _prefs.getString(_channelsKey);
    }

    if (jsonString == null) return [];

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      final channels = jsonList.map((j) => Channel.fromJson(j)).toList();
      _cachedChannels = channels;
      return channels;
    } catch (e) {
      _logger.e('Error parsing channels JSON: $e');
      return [];
    }
  }

  Future<void> saveChannels(
    List<Channel> channels, {
    String? forUserEmail,
    bool immediate = false,
  }) async {
    List<Channel> allChannels;

    if (forUserEmail != null) {
      allChannels = await loadAllChannels();
      final savingChannelIds = channels.map((c) => c.id).toSet();

      allChannels.removeWhere(
        (c) => c.userId == forUserEmail || savingChannelIds.contains(c.id),
      );

      final stampedChannels = channels.map((c) {
        if (c.userId == null) {
          return Channel(
            id: c.id,
            title: c.title,
            userId: forUserEmail,
            description: c.description,
            thumbnailUrl: c.thumbnailUrl,
            customUrl: c.customUrl,
            subscribedAt: c.subscribedAt,
          );
        }
        return c;
      }).toList();

      allChannels.addAll(stampedChannels);
    } else {
      allChannels = channels;
    }

    _cachedChannels = allChannels;
    final jsonList = allChannels.map((c) => c.toJson()).toList();
    final jsonString = json.encode(jsonList);

      '[StorageService.saveChannels] Saving ${allChannels.length} channels (forUserEmail: $forUserEmail)',
    );
    // for (final c in allChannels) {
    //     '[StorageService.saveChannels]   "${c.title}" userId: ${c.userId}',
    //   );
    // }

    // Save locally immediately
    await _prefs.setString(_channelsKey, jsonString);

    // Save to cloud (immediate or debounced)
    if (immediate) {
      _cloudSaveTimer?.cancel();
      await _performCloudSave();
    } else {
      _debounceCloudSave();
    }
  }

  void _debounceCloudSave() {
    _cloudSaveTimer?.cancel();
    _cloudSaveTimer = Timer(const Duration(seconds: 2), () async {
      await _performCloudSave();
    });
  }

  Future<void> _performCloudSave() async {
    // Save channels if changed (use compact JSON for cloud to stay within iCloud KVS limits)
    if (_cachedChannels != null) {
      final cloudJsonString = json.encode(
        _cachedChannels!.map((c) => c.toCloudJson()).toList(),
      );
      if (cloudJsonString != _lastCloudSavedChannelsJson) {
        try {
          await _cloudService.saveString(_channelsKey, cloudJsonString);
          _lastCloudSavedChannelsJson = cloudJsonString;
            '[StorageService] Channels saved to cloud raw: $cloudJsonString',
          );
        } catch (e) {
          _logger.e('[StorageService] Error saving channels to cloud: $e');
        }
      } else {
        _logger.i('[StorageService] Channels unchanged, skipping cloud save');
      }
    }

    // Save groups if changed
    if (_cachedGroups != null) {
      final jsonString = json.encode(
        _cachedGroups!.map((g) => g.toJson()).toList(),
      );
      if (jsonString != _lastCloudSavedGroupsJson) {
          '[StorageService] Saving ${_cachedGroups!.length} groups to cloud (${jsonString.length} bytes)...',
        );
        try {
          await _cloudService.saveString(_groupsKey, jsonString);
          _lastCloudSavedGroupsJson = jsonString;
        } catch (e) {
        }
      } else {
      }
    }

    // Save viewed videos if changed
    if (_cachedViewedVideoIds != null) {
      final jsonString = json.encode(_cachedViewedVideoIds!.toList());
      if (jsonString != _lastCloudSavedViewedVideosJson) {
        try {
          await _cloudService.saveString(_viewedVideosKey, jsonString);
          _lastCloudSavedViewedVideosJson = jsonString;
          _logger.i('[StorageService] Viewed videos saved to cloud');
        } catch (e) {
          _logger.e('[StorageService] Error saving viewed videos to cloud: $e');
        }
      } else {
        _logger.i(
          '[StorageService] Viewed videos unchanged, skipping cloud save',
        );
      }
    }
  }

  // Groups
  Future<List<ChannelGroup>> loadGroups({
    String? forUserEmail,
    bool forceCloud = false,
  }) async {
    // If user explicitly signed out on this device, don't load from cloud
    if (isSignedOut) {
        '[StorageService.loadGroups] isSignedOut=true, returning empty',
      );
      return [];
    }

    // Return in-memory cache if available and not forcing cloud
    if (!forceCloud && _cachedGroups != null) {
        '[StorageService.loadGroups] Using in-memory cache (${_cachedGroups!.length} total)',
      );
      if (forUserEmail != null) {
        final filtered = _cachedGroups!
            .where((g) => g.userId == forUserEmail || g.userId == null)
            .toList();
          '[StorageService.loadGroups] Filtered for $forUserEmail: ${filtered.length}',
        );
        return filtered;
      }
      return [];
    }

    String? jsonString;
    if (forceCloud) {
      try {
        jsonString = await _cloudService.readString(_groupsKey);
        if (jsonString != null) {
            '[StorageService.loadGroups] Cloud returned ${jsonString.length} bytes',
          );
          await _prefs.setString(_groupsKey, jsonString);
          _lastCloudSavedGroupsJson = jsonString;
        } else {
        }
      } catch (e) {
      }
    }

    // Fallback to local storage
    if (jsonString == null) {
      jsonString = _prefs.getString(_groupsKey);
        '[StorageService.loadGroups] Using local persistent cache: ${jsonString != null ? "${jsonString.length} bytes" : "null"}',
      );
    }

    if (jsonString == null) {
      _cachedGroups = [];
      return [];
    }

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      final allGroups = jsonList.map((j) => ChannelGroup.fromJson(j)).toList();
      _cachedGroups = allGroups;
        '[StorageService.loadGroups] Parsed ${allGroups.length} groups from JSON',
      );
      for (final g in allGroups) {
          '[StorageService.loadGroups]   "${g.name}" userId: ${g.userId}',
        );
      }

      // Filter by user email if provided; return empty if no user context
      if (forUserEmail != null) {
        final filtered = allGroups
            .where((g) => g.userId == forUserEmail || g.userId == null)
            .toList();
          '[StorageService.loadGroups] Filtered for $forUserEmail: ${filtered.length} of ${allGroups.length}',
        );
        return filtered;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // Load all groups without filtering (for saving back to cloud)
  Future<List<ChannelGroup>> loadAllGroups({bool forceCloud = false}) async {
    if (!forceCloud && _cachedGroups != null) {
      return _cachedGroups!;
    }

    String? jsonString;
    if (forceCloud) {
      try {
        jsonString = await _cloudService.readString(_groupsKey);
      } catch (e) {
        _logger.e('Error loading groups from cloud: $e');
      }
    }

    if (jsonString == null) {
      jsonString = _prefs.getString(_groupsKey);
    }

    if (jsonString == null) return [];

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      final groups = jsonList.map((j) => ChannelGroup.fromJson(j)).toList();
      _cachedGroups = groups;
      return groups;
    } catch (e) {
      _logger.e('Error parsing groups JSON: $e');
      return [];
    }
  }

  Future<void> saveGroups(
    List<ChannelGroup> groups, {
    String? forUserEmail,
    bool immediate = false,
  }) async {
    List<ChannelGroup> allGroups;

    if (forUserEmail != null) {
      allGroups = await loadAllGroups();
      final savingGroupIds = groups.map((g) => g.id).toSet();
      allGroups.removeWhere(
        (g) => g.userId == forUserEmail || savingGroupIds.contains(g.id),
      );
      allGroups.addAll(groups);
    } else {
      allGroups = groups;
    }

    _cachedGroups = allGroups;
    final jsonList = allGroups.map((g) => g.toJson()).toList();
    final jsonString = json.encode(jsonList);

    // Save locally immediately
    await _prefs.setString(_groupsKey, jsonString);

    // Save to cloud (immediate or debounced)
    if (immediate) {
      _cloudSaveTimer?.cancel();
      await _performCloudSave();
    } else {
      _debounceCloudSave();
    }
  }

  // Viewed Videos
  Future<Set<String>> loadViewedVideoIds({bool forceCloud = false}) async {
    if (!forceCloud && _cachedViewedVideoIds != null) {
      return _cachedViewedVideoIds!;
    }

    String? jsonString;
    if (forceCloud) {
      try {
        jsonString = await _cloudService.readString(_viewedVideosKey);
        if (jsonString != null) {
          await _prefs.setString(_viewedVideosKey, jsonString);
          _lastCloudSavedViewedVideosJson = jsonString;
          _logger.i('[StorageService] Viewed videos loaded from cloud');
        }
      } catch (e) {
        _logger.e('Error loading viewed videos from cloud: $e');
      }
    }

    if (jsonString == null) {
      jsonString = _prefs.getString(_viewedVideosKey);
    }

    if (jsonString == null) {
      _cachedViewedVideoIds = {};
      return {};
    }

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      var viewedIds = jsonList.cast<String>().toSet();

      // Prune if legacy data exceeds current limits
      if (viewedIds.length > _maxViewedVideoIdsCount) {
        _logger.i(
          '[StorageService] Pruning legacy viewed videos (${viewedIds.length} -> $_maxViewedVideoIdsCount)',
        );
        viewedIds = viewedIds
            .toList()
            .reversed
            .take(_maxViewedVideoIdsCount)
            .toSet();
        // Save the pruned version back to avoid re-pruning
        await saveViewedVideoIds(viewedIds);
      }

      _cachedViewedVideoIds = viewedIds;
      return viewedIds;
    } catch (e) {
      _logger.e('Error parsing viewed videos JSON: $e');
      return {};
    }
  }

  Future<void> saveViewedVideoIds(
    Set<String> videoIds, {
    bool immediate = false,
  }) async {
    // Enforce cap: keep the most recently added items
    // (Sets in Dart preserve insertion order since they are LinkedHashSets by default)
    Set<String> cappedIds = videoIds;
    if (videoIds.length > _maxViewedVideoIdsCount) {
      final list = videoIds.toList();
      cappedIds = list.skip(list.length - _maxViewedVideoIdsCount).toSet();
      _logger.i(
        '[StorageService] Capped viewed videos to $_maxViewedVideoIdsCount',
      );
    }

    _cachedViewedVideoIds = cappedIds;
    final jsonString = json.encode(cappedIds.toList());
    await _prefs.setString(_viewedVideosKey, jsonString);

    if (immediate) {
      _cloudSaveTimer?.cancel();
      await _performCloudSave();
    } else {
      _debounceCloudSave();
    }
  }

  Future<void> addViewedVideoId(
    String videoId, {
    bool immediate = false,
  }) async {
    final viewedIds = await loadViewedVideoIds();
    viewedIds.add(videoId);
    await saveViewedVideoIds(viewedIds, immediate: immediate);
  }

  // Onboarding
  bool get isOnboardingCompleted =>
      _prefs.getBool(_onboardingCompletedKey) ?? false;

  Future<void> setOnboardingCompleted() async {
    await _prefs.setBool(_onboardingCompletedKey, true);
  }

  // Last Selected Group
  String? get lastSelectedGroupId => _prefs.getString(_lastSelectedGroupIdKey);

  Future<void> setLastSelectedGroupId(String groupId) async {
    await _prefs.setString(_lastSelectedGroupIdKey, groupId);
  }

  /// Reassigns all channels and groups from one user to another.
  Future<void> reassignUser(String fromUser, String toUser) async {
    _logger.i('[StorageService] Reassigning data from $fromUser to $toUser');

    final allChannels = await loadAllChannels(forceCloud: true);
    final allGroups = await loadAllGroups(forceCloud: true);

    final updatedChannels = allChannels.map((c) {
      if (c.userId == fromUser) {
        return Channel(
          id: c.id,
          title: c.title,
          userId: toUser,
          description: c.description,
          thumbnailUrl: c.thumbnailUrl,
          customUrl: c.customUrl,
          subscribedAt: c.subscribedAt,
        );
      }
      return c;
    }).toList();

    for (final group in allGroups) {
      if (group.userId == fromUser) {
        group.userId = toUser;
      }
    }

    _cachedChannels = updatedChannels;
    _cachedGroups = allGroups;

    final channelsJson = json.encode(
      updatedChannels.map((c) => c.toJson()).toList(),
    );
    final groupsJson = json.encode(allGroups.map((g) => g.toJson()).toList());

    await _prefs.setString(_channelsKey, channelsJson);
    await _prefs.setString(_groupsKey, groupsJson);

    _cloudSaveTimer?.cancel();
    await _performCloudSave();

    _logger.i('[StorageService] Reassignment complete');
  }

  /// Clears all data for the specified user by tombstoning it.
  /// Since iCloud doesn't execute deletions immediately, we "tombstone" the data
  /// by changing the userId to a special value that won't match any real user.
  /// This makes the data effectively invisible without relying on deletion.
  Future<void> clearAllForUser(String userEmail) async {
    _logger.i('[StorageService] Clearing all data for user: $userEmail');

    final tombstoneId = '_cleared_${DateTime.now().millisecondsSinceEpoch}';

    // Load all data (including from cloud to ensure we have latest)
    final allChannels = await loadAllChannels(forceCloud: true);
    final allGroups = await loadAllGroups(forceCloud: true);

    _logger.i(
      '[StorageService] Before tombstone - channels: ${allChannels.length}, groups: ${allGroups.length}',
    );
    _logger.i(
      '[StorageService] User channels: ${allChannels.where((c) => c.userId == userEmail).length}',
    );
    _logger.i(
      '[StorageService] User groups: ${allGroups.where((g) => g.userId == userEmail).length}',
    );

    // Tombstone channels belonging to this user
    final updatedChannels = allChannels.map((c) {
      if (c.userId == userEmail) {
        _logger.i('[StorageService] Tombstoning channel: ${c.title}');
        return Channel(
          id: c.id,
          title: c.title,
          userId: tombstoneId,
          description: c.description,
          thumbnailUrl: c.thumbnailUrl,
          customUrl: c.customUrl,
          subscribedAt: c.subscribedAt,
        );
      }
      return c;
    }).toList();

    // Tombstone groups belonging to this user
    for (final group in allGroups) {
      if (group.userId == userEmail) {
        _logger.i('[StorageService] Tombstoning group: ${group.name}');
        group.userId = tombstoneId;
      }
    }

    // Save tombstoned data (this will sync to iCloud)
    _cachedChannels = updatedChannels;
    _cachedGroups = allGroups;
    final channelsJson = json.encode(
      updatedChannels.map((c) => c.toJson()).toList(),
    );
    final groupsJson = json.encode(allGroups.map((g) => g.toJson()).toList());

    _logger.i('[StorageService] Saving tombstoned data to local storage...');
    await _prefs.setString(_channelsKey, channelsJson);
    await _prefs.setString(_groupsKey, groupsJson);

    // Force immediate cloud save (don't debounce for clear operation)
    _logger.i('[StorageService] Forcing cloud save...');
    _cloudSaveTimer?.cancel();
    await _performCloudSave();

    // Clear local preferences
    _logger.i('[StorageService] Clearing local preferences...');
    await _prefs.remove(_viewedVideosKey);
    await _prefs.remove(_lastSelectedGroupIdKey);
    await _prefs.remove(_lastUserEmailKey);
    await _prefs.remove(_signedOutKey);

    // Clear in-memory cache so next load returns empty for this user
    _cachedChannels = null;
    _cachedGroups = null;
    _cachedViewedVideoIds = null;

    _logger.i(
      '[StorageService] Data cleared (tombstoned) for user: $userEmail',
    );
  }

  Future<void> clearAll() async {
    await _prefs.remove(_channelsKey);
    await _prefs.remove(_groupsKey);
    await _prefs.remove(_viewedVideosKey);
    await _prefs.remove(_lastSelectedGroupIdKey);
    await _prefs.remove(_lastUserEmailKey);
    await _prefs.remove(_signedOutKey);
    _cachedChannels = null;
    _cachedGroups = null;
    _cachedViewedVideoIds = null;
    _lastCloudSavedChannelsJson = null;
    _lastCloudSavedGroupsJson = null;
    _lastCloudSavedViewedVideosJson = null;
  }

  // Clear local data only (doesn't affect iCloud)
  Future<void> clearLocal() async {
    await _prefs.remove(_channelsKey);
    await _prefs.remove(_groupsKey);
    await _prefs.remove(_viewedVideosKey);
    await _prefs.remove(_lastSelectedGroupIdKey);
    _cachedChannels = null;
    _cachedGroups = null;
    _cachedViewedVideoIds = null;
  }

  /// The signed-out flag acts as a global "kill-switch" for storage visibility.
  /// If true, [loadChannels] and [loadGroups] return empty lists immediately.
  /// This ensures that when a user explicitly signs out, no cached data is visible.
  /// It MUST be set to false (cleared) whenever an active session starts,
  /// whether it's via Google Sign-In or Manual Mode.
  bool get isSignedOut => _prefs.getBool(_signedOutKey) ?? false;

  Future<void> setSignedOut(bool value) async {
    if (value) {
      await _prefs.setBool(_signedOutKey, true);
      _cachedChannels = null;
      _cachedGroups = null;
      _cachedViewedVideoIds = null;
    } else {
      _logger.i('[StorageService] Device active (setting storage visible)');
      await _prefs.remove(_signedOutKey);
    }
  }

  // Last User Email (for detecting user switches)
  String? get lastUserEmail => _prefs.getString(_lastUserEmailKey);

  Future<void> setLastUserEmail(String? email) async {
    if (email != null) {
      await _prefs.setString(_lastUserEmailKey, email);
    } else {
      await _prefs.remove(_lastUserEmailKey);
    }
  }

  Stream<void> get onDataChanged => _cloudService.onDataChanged;

  // Manual-mode deleted flag (synced via iCloud)
  // When a device clears manual-mode data, it sets this flag so other devices
  // know to wipe their local state and start fresh.

  Future<bool> isManualDataDeleted() async {
    try {
      final value = await _cloudService.readString(_manualDeletedKey);
      return value == 'true';
    } catch (e) {
      _logger.e('[StorageService] Error reading manual deleted flag: $e');
      return false;
    }
  }

  Future<void> setManualDataDeleted(bool deleted) async {
    try {
      await _cloudService.saveString(_manualDeletedKey, deleted.toString());
      _logger.i('[StorageService] Manual deleted flag set to $deleted');
    } catch (e) {
      _logger.e('[StorageService] Error setting manual deleted flag: $e');
    }
  }

  /// Clears manual-mode user data by overwriting with empty arrays in iCloud.
  /// Unlike [clearAllForUser] which tombstones, this writes empty data so that
  /// other devices see "no channels" rather than stale cached data.
  Future<void> clearManualUserData(String userEmail) async {
    _logger.i('[StorageService] Clearing manual user data for: $userEmail');

    // Load all data to preserve other users' data
    final allChannels = await loadAllChannels(forceCloud: true);
    final allGroups = await loadAllGroups(forceCloud: true);

    // Remove this user's channels and groups
    allChannels.removeWhere((c) => c.userId == userEmail);
    allGroups.removeWhere((g) => g.userId == userEmail);

    // Overwrite with the filtered data (empty if only manual user)
    _cachedChannels = allChannels;
    _cachedGroups = allGroups;

    final channelsJson = json.encode(
      allChannels.map((c) => c.toJson()).toList(),
    );
    final groupsJson = json.encode(allGroups.map((g) => g.toJson()).toList());

    await _prefs.setString(_channelsKey, channelsJson);
    await _prefs.setString(_groupsKey, groupsJson);

    // Clear local-only data
    await _prefs.remove(_viewedVideosKey);
    await _prefs.remove(_lastSelectedGroupIdKey);
    _cachedViewedVideoIds = null;

    // Force immediate cloud save
    _cloudSaveTimer?.cancel();
    await _performCloudSave();

    _logger.i('[StorageService] Manual user data cleared');
  }
}
