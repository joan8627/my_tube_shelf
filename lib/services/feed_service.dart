import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import 'package:flutter/foundation.dart';
import '../models/channel.dart';
import '../models/video.dart';

class FeedService {
  final http.Client _client;

  FeedService({http.Client? client}) : _client = client ?? http.Client();

  /// Fetches videos from a channel's RSS feed.
  ///
  /// Note: YouTube RSS feeds have limitations:
  /// - Only returns ~15 most recent videos
  /// - Shorts may be excluded
  /// - Premieres/scheduled videos not included until published
  /// - Only public videos appear
  Future<List<Video>> fetchChannelVideos(Channel channel) async {
    final feedUrl = channel.feedUrl;

    try {
      final response = await _client.get(Uri.parse(feedUrl));

      if (response.statusCode != 200) {
          '[FeedService] FAILED: ${channel.title} - HTTP ${response.statusCode}',
        );
          '[FeedService] Response body preview: ${response.body.substring(0, response.body.length.clamp(0, 500))}',
        );
        return [];
      }

      final document = XmlDocument.parse(response.body);
      final videos = <Video>[];

      // Find all entry elements in the Atom feed
      final entries = document.findAllElements('entry');

      if (entries.isEmpty) {
          '[FeedService] WARNING: No entries found for "${channel.title}"',
        );
      } else {
        //   '[FeedService] Found ${entries.length} videos for "${channel.title}"',
        // );
      }

      for (final entry in entries) {
        final videoId = _extractVideoId(entry);
        if (videoId != null) {
          videos.add(
            Video(
              id: videoId,
              channelId: channel.id,
              title: _getText(entry, 'title') ?? 'Untitled',
              description: _getText(entry, 'media:description'),
              thumbnailUrl: _buildThumbnailUrl(videoId),
              publishedAt: _parseDate(_getText(entry, 'published')),
              channelTitle: channel.title,
              viewCount: _parseViewCount(entry),
            ),
          );
        }
      }

      return videos;
    } catch (e, stackTrace) {
      return [];
    }
  }

  Future<List<Video>> fetchVideosForChannels(
    List<Channel> channels, {
    void Function(int completed, int total)? onProgress,
    void Function(List<Video> videos)? onPartialResults,
  }) async {
    final allVideos = <Video>[];
    int completed = 0;
    final total = channels.length;

    // Fetch in parallel with concurrency limit of 10
    const concurrencyLimit = 10;
    final batches = <List<Channel>>[];

    for (var i = 0; i < channels.length; i += concurrencyLimit) {
      final end = (i + concurrencyLimit < channels.length)
          ? i + concurrencyLimit
          : channels.length;
      batches.add(channels.sublist(i, end));
    }

    for (final batch in batches) {
      final futures = batch.map((channel) => fetchChannelVideos(channel));
      final results = await Future.wait(futures);

      for (final videos in results) {
        allVideos.addAll(videos);
      }

      completed += batch.length;
      onProgress?.call(completed, total);
      onPartialResults?.call(List.from(allVideos));
    }

    return allVideos;
  }

  String? _extractVideoId(XmlElement entry) {
    // Try yt:videoId element first
    final ytVideoId = entry.findElements('yt:videoId').firstOrNull;
    if (ytVideoId != null) {
      return ytVideoId.innerText;
    }

    // Fallback to id element with format yt:video:VIDEO_ID
    final id = _getText(entry, 'id');
    if (id != null) {
      final match = RegExp(r'yt:video:(.+)').firstMatch(id);
      return match?.group(1);
    }
    return null;
  }

  String? _getText(XmlElement element, String tagName) {
    final child = element.findElements(tagName).firstOrNull;
    return child?.innerText;
  }

  DateTime _parseDate(String? dateStr) {
    if (dateStr == null) return DateTime.now();
    try {
      return DateTime.parse(dateStr);
    } catch (e) {
      return DateTime.now();
    }
  }

  String _buildThumbnailUrl(String videoId) {
    return 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg';
  }

  int? _parseViewCount(XmlElement entry) {
    // Try media:statistics element
    final stats =
        entry.findElements('media:statistics').firstOrNull ??
        entry
            .findElements('media:community')
            .firstOrNull
            ?.findElements('media:statistics')
            .firstOrNull;
    if (stats != null) {
      final views = stats.getAttribute('views');
      if (views != null) {
        return int.tryParse(views);
      }
    }
    return null;
  }

  List<Video> rankVideos(List<Video> videos, {bool byPopularity = false}) {
    final sorted = List<Video>.from(videos);

    if (byPopularity) {
      // Rank by popularity score (views / age), then interleave to prevent one channel dominating
      sorted.sort((a, b) => b.popularityScore.compareTo(a.popularityScore));
      return _interleaveVideos(sorted, preserveOrder: true);
    } else {
      // Smart interleaving for recent sort
      // First, sort all by date to establish baseline
      sorted.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
      return _interleaveVideos(sorted, preserveOrder: false);
    }
  }

  /// Interleaves videos from different channels to prevent one channel from dominating.
  ///
  /// [preserveOrder]: If true, maintains the relative order within each batch (for popularity sort).
  /// If false, re-sorts each batch by date (for recent sort).
  List<Video> _interleaveVideos(
    List<Video> source, {
    bool preserveOrder = false,
  }) {
    if (source.isEmpty) return [];

    // Group videos by channel, preserving the order they came in
    final channelsMap = <String, List<Video>>{};
    for (final video in source) {
      channelsMap.putIfAbsent(video.channelId, () => []).add(video);
    }

    final result = <Video>[];
    final activeChannels = channelsMap.values.toList();

    // Sort channels by their top video (first in list after initial sort)
    // This ensures channels with better content appear first
    activeChannels.sort((a, b) {
      if (a.isEmpty || b.isEmpty) return 0;
      if (preserveOrder) {
        // For popularity: sort by popularity score of top video
        return b.first.popularityScore.compareTo(a.first.popularityScore);
      } else {
        // For recent: sort by date of most recent video
        return b.first.publishedAt.compareTo(a.first.publishedAt);
      }
    });

    while (activeChannels.isNotEmpty) {
      final batch = <Video>[];
      final emptyChannels = <List<Video>>[];

      // Take 1-2 videos from each channel per round to ensure good mix
      for (final channelVideos in activeChannels) {
        final takeCount = channelVideos.length > 2 ? 2 : channelVideos.length;
        batch.addAll(channelVideos.sublist(0, takeCount));
        channelVideos.removeRange(0, takeCount);

        if (channelVideos.isEmpty) {
          emptyChannels.add(channelVideos);
        }
      }

      // Remove empty channels from rotation
      for (final empty in emptyChannels) {
        activeChannels.remove(empty);
      }

      if (preserveOrder) {
        // For popularity: keep the popularity order within the batch
        batch.sort((a, b) => b.popularityScore.compareTo(a.popularityScore));
      } else {
        // For recent: sort the batch by date
        batch.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
      }
      result.addAll(batch);
    }

    return result;
  }
}
