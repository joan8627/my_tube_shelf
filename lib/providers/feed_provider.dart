import 'package:flutter/foundation.dart';
import 'package:googleapis/youtube/v3.dart' as yt;
import '../models/channel.dart';
import '../models/video.dart';
import '../services/feed_service.dart';
import '../services/storage_service.dart';

enum SortMode { recent, popularity }

class FeedProvider extends ChangeNotifier {
  final FeedService _feedService;
  final StorageService _storageService;

  Map<String, List<Video>> _videosByGroup = {};
  Set<String> _viewedVideoIds = {};
  bool _hideViewed = false; // Always false as per user request
  bool _isLoading = false;
  String? _error;
  int _loadProgress = 0;
  int _loadTotal = 0;
  SortMode _sortMode = SortMode.recent;
  DateTime? _lastFetchTime;

  /// Duration after which feed should be auto-refreshed
  static const _autoRefreshThreshold = Duration(minutes: 10);

  FeedProvider(this._feedService, this._storageService) {
    _onDataChangedSubscription = _storageService.onDataChanged.listen((_) {
      init(forceCloud: true);
    });
  }

  late final dynamic _onDataChangedSubscription;

  @override
  void dispose() {
    _onDataChangedSubscription.cancel();
    super.dispose();
  }

  Map<String, List<Video>> get videosByGroup => _videosByGroup;
  Set<String> get viewedVideoIds => _viewedVideoIds;
  bool get hideViewed => _hideViewed;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get loadProgress => _loadProgress;
  int get loadTotal => _loadTotal;
  SortMode get sortMode => _sortMode;
  DateTime? get lastFetchTime => _lastFetchTime;

  /// Returns true if feed should be auto-refreshed (last fetch was more than 10 minutes ago)
  bool get shouldAutoRefresh {
    if (_lastFetchTime == null) return false;
    return DateTime.now().difference(_lastFetchTime!) > _autoRefreshThreshold;
  }

  Future<void> init({bool forceCloud = false}) async {
    _viewedVideoIds = await _storageService.loadViewedVideoIds(forceCloud: forceCloud);
    notifyListeners();
  }

  List<Video> getVideosForGroup(String groupId) {
    final videos = _videosByGroup[groupId] ?? [];
    // Feature disabled: always return all videos
    return videos;
  }

  Future<void> markVideoAsViewed(String videoId) async {
    _viewedVideoIds.add(videoId);
    await _storageService.addViewedVideoId(videoId, immediate: true);
    notifyListeners();
  }

  bool isVideoViewed(String videoId) => _viewedVideoIds.contains(videoId);

  void setHideViewed(bool hide) {
    // Disabled feature: ignore requests to hide viewed
    _hideViewed = false;
    notifyListeners();
  }

  Future<void> clearViewedVideos() async {
    _viewedVideoIds.clear();
    await _storageService.saveViewedVideoIds(_viewedVideoIds);
    notifyListeners();
  }

  void setSortMode(SortMode mode) {
    _sortMode = mode;
    // Re-sort all groups
    for (final groupId in _videosByGroup.keys) {
      _videosByGroup[groupId] = _feedService.rankVideos(
        _videosByGroup[groupId]!,
        byPopularity: mode == SortMode.popularity,
      );
    }
    notifyListeners();
  }

  Future<void> loadFeedForGroup({
    required String groupId,
    required List<Channel> channels,
  }) async {
    _isLoading = true;
    _error = null;
    _loadProgress = 0;
    _loadTotal = channels.length;
    notifyListeners();

    try {
      final videos = await _feedService.fetchVideosForChannels(
        channels,
        onProgress: (completed, total) {
          _loadProgress = completed;
          notifyListeners();
        },
        onPartialResults: (partialVideos) {
          // Update UI with partial results as they come in
          _videosByGroup[groupId] = _feedService.rankVideos(
            partialVideos,
            byPopularity: _sortMode == SortMode.popularity,
          );
          notifyListeners();
        },
      );

      _videosByGroup[groupId] = _feedService.rankVideos(
        videos,
        byPopularity: _sortMode == SortMode.popularity,
      );
      _error = null;
      _lastFetchTime = DateTime.now();
    } catch (e) {
      _error = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadAllFeeds({
    required Map<String, List<Channel>> channelsByGroup,
  }) async {
    _isLoading = true;
    _error = null;
    _videosByGroup = {};

    int totalChannels = 0;
    for (final channels in channelsByGroup.values) {
      totalChannels += channels.length;
    }

    _loadProgress = 0;
    _loadTotal = totalChannels;
    notifyListeners();

    int completed = 0;

    for (final entry in channelsByGroup.entries) {
      final groupId = entry.key;
      final channels = entry.value;

      final videos = await _feedService.fetchVideosForChannels(
        channels,
        onProgress: (groupCompleted, groupTotal) {
          _loadProgress = completed + groupCompleted;
          notifyListeners();
        },
      );

      _videosByGroup[groupId] = _feedService.rankVideos(
        videos,
        byPopularity: _sortMode == SortMode.popularity,
      );

      completed += channels.length;
    }

    _isLoading = false;
    notifyListeners();
  }



  void clearCache() {
    _videosByGroup = {};
    notifyListeners();
  }
}
