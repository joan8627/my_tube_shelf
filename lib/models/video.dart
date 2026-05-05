import 'package:json_annotation/json_annotation.dart';

part 'video.g.dart';

@JsonSerializable()
class Video {
  final String id;
  final String channelId;
  final String title;
  final String? description;
  final String? thumbnailUrl;
  final DateTime publishedAt;
  final String channelTitle;
  final int? viewCount;
  final int? likeCount;

  /// Duration in seconds. Note: YouTube RSS feeds don't provide duration,
  /// so this will be null unless fetched from YouTube Data API.
  final int? durationSeconds;

  Video({
    required this.id,
    required this.channelId,
    required this.title,
    this.description,
    this.thumbnailUrl,
    required this.publishedAt,
    required this.channelTitle,
    this.viewCount,
    this.likeCount,
    this.durationSeconds,
  });

  /// Formats duration as MM:SS or H:MM:SS
  String? get formattedDuration {
    if (durationSeconds == null) return null;
    final duration = Duration(seconds: durationSeconds!);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString()}:${seconds.toString().padLeft(2, '0')}';
  }

  factory Video.fromJson(Map<String, dynamic> json) => _$VideoFromJson(json);
  Map<String, dynamic> toJson() => _$VideoToJson(this);

  String get videoUrl => 'https://www.youtube.com/watch?v=$id';

  double get popularityScore {
    final ageInDays = DateTime.now().difference(publishedAt).inHours / 24.0;
    final views = viewCount ?? 0;
    final likes = likeCount ?? 0;

    // Base score is primarily views, with likes as a bonus
    // Likes are weighted higher since they indicate active engagement
    final engagementScore = views + (likes * 10);

    // Apply a gentle recency boost using logarithmic decay
    // This gives newer videos a small advantage without dominating
    // A 1-day old video gets ~2x boost, 7-day gets ~1.5x, 30-day gets ~1.2x
    final recencyMultiplier = 1 + (1 / (1 + ageInDays * 0.3));

    return engagementScore * recencyMultiplier;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Video && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
