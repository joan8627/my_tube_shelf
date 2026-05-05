import 'package:flutter/foundation.dart';
import '../models/channel.dart';
import 'youtube_auth_service.dart';

class AuthenticationException implements Exception {
  final String message;
  AuthenticationException(this.message);
  @override
  String toString() => message;
}


class SubscriptionService {
  final YouTubeAuthService _authService;

  SubscriptionService(this._authService);

  Future<List<Channel>> fetchSubscriptions() async {
    final api = _authService.youtubeApi;
    if (api == null) {
      throw AuthenticationException('Not authenticated');
    }

    final List<Channel> channels = [];
    String? pageToken;

    do {
      final response = await api.subscriptions.list(
        ['snippet'],
        mine: true,
        maxResults: 50,
        pageToken: pageToken,
      );

      if (response.items != null) {
        for (final sub in response.items!) {
          final snippet = sub.snippet;
          if (snippet != null && snippet.resourceId?.channelId != null) {
            channels.add(
              Channel(
                id: snippet.resourceId!.channelId!,
                title: snippet.title ?? 'Unknown Channel',
                description: snippet.description,
                thumbnailUrl:
                    snippet.thumbnails?.default_?.url ??
                    snippet.thumbnails?.medium?.url ??
                    snippet.thumbnails?.high?.url,
                subscribedAt: snippet.publishedAt,
              ),
            );
          }
        }
      }

      pageToken = response.nextPageToken;
    } while (pageToken != null);

    return channels;
  }
}
