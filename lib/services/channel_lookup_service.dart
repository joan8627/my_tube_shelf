import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import '../models/channel.dart';

class ChannelLookupService {
  final http.Client _client;

  ChannelLookupService({http.Client? client})
    : _client = client ?? http.Client();

  /// Parses a YouTube URL and extracts channel info.
  /// Supports formats:
  /// - https://www.youtube.com/channel/UC...
  /// - https://www.youtube.com/@username
  /// - https://www.youtube.com/c/CustomName
  /// - https://www.youtube.com/user/Username
  Future<Channel?> lookupChannel(String input) async {
    final url = input.trim();
    if (url.isEmpty) return null;

    try {
      // Try to extract channel ID directly from URL
      final channelId = _extractChannelId(url);
      if (channelId != null) {
        return await _fetchChannelFromFeed(channelId);
      }

      // For @handle, /c/, or /user/ URLs, we need to fetch the page and extract channel ID
      final resolvedChannelId = await _resolveChannelId(url);
      if (resolvedChannelId != null) {
        return await _fetchChannelFromFeed(resolvedChannelId);
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  String? _extractChannelId(String url) {
    // Match youtube.com/channel/UC...
    final channelMatch = RegExp(
      r'youtube\.com/channel/(UC[\w-]+)',
    ).firstMatch(url);
    if (channelMatch != null) {
      return channelMatch.group(1);
    }
    return null;
  }

  Future<String?> _resolveChannelId(String url) async {
    try {
      // Normalize URL
      String normalizedUrl = url;
      if (!url.startsWith('http')) {
        if (url.startsWith('@')) {
          normalizedUrl = 'https://www.youtube.com/$url';
        } else if (url.startsWith('youtube.com') ||
            url.startsWith('www.youtube.com')) {
          normalizedUrl = 'https://$url';
        } else {
          // Assume it's a handle without @
          normalizedUrl = 'https://www.youtube.com/@$url';
        }
      }

      final response = await _client.get(
        Uri.parse(normalizedUrl),
        headers: {'User-Agent': 'Mozilla/5.0'},
      );

      if (response.statusCode != 200) {
        return null;
      }

      // Look for channel ID in the page HTML
      // Pattern: "channelId":"UC..."
      final channelIdMatch = RegExp(
        r'"channelId":"(UC[\w-]+)"',
      ).firstMatch(response.body);
      if (channelIdMatch != null) {
        return channelIdMatch.group(1);
      }

      // Alternative pattern: /channel/UC...
      final altMatch = RegExp(r'/channel/(UC[\w-]+)').firstMatch(response.body);
      if (altMatch != null) {
        return altMatch.group(1);
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  Future<Channel?> fetchChannelById(String channelId) async {
    return await _fetchChannelFromFeed(channelId);
  }

  Future<Channel?> _fetchChannelFromFeed(String channelId) async {
    final feedUrl =
        'https://www.youtube.com/feeds/videos.xml?channel_id=$channelId';

    try {
      final response = await _client.get(Uri.parse(feedUrl));

      if (response.statusCode != 200) {
        return null;
      }

      final document = XmlDocument.parse(response.body);

      // Get channel title from feed
      final title =
          document.findAllElements('title').firstOrNull?.innerText ??
          'Unknown Channel';

      // Get channel thumbnail from author uri or construct from channel ID
      String? thumbnailUrl;
      final authorUri = document.findAllElements('uri').firstOrNull?.innerText;
      if (authorUri != null && authorUri.contains('/channel/')) {
        // YouTube doesn't expose thumbnail in RSS, but we can try a known pattern
        thumbnailUrl = 'https://yt3.googleusercontent.com/channel/$channelId';
      }

      return Channel(
        id: channelId,
        title: title,
        thumbnailUrl: thumbnailUrl,
        subscribedAt: DateTime.now(),
      );
    } catch (e) {
      return null;
    }
  }
}
