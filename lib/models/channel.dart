import 'package:json_annotation/json_annotation.dart';

part 'channel.g.dart';

@JsonSerializable()
class Channel {
  final String id;
  final String title;
  final String? userId;
  final String? description;
  final String? thumbnailUrl;
  final String? customUrl;
  final DateTime? subscribedAt;

  Channel({
    required this.id,
    required this.title,
    this.userId,
    this.description,
    this.thumbnailUrl,
    this.customUrl,
    this.subscribedAt,
  });

  factory Channel.fromJson(Map<String, dynamic> json) =>
      _$ChannelFromJson(json);
  Map<String, dynamic> toJson() => _$ChannelToJson(this);

  /// Compact JSON for cloud storage (iCloud KVS has a 1MB per-key limit).
  /// Omits description, customUrl, and subscribedAt to reduce payload size.
  Map<String, dynamic> toCloudJson() => {
    'id': id,
    'title': title,
    if (userId != null) 'userId': userId,
    if (thumbnailUrl != null) 'thumbnailUrl': thumbnailUrl,
  };

  String get channelUrl => customUrl != null
      ? 'https://www.youtube.com/$customUrl'
      : 'https://www.youtube.com/channel/$id';

  String get feedUrl =>
      'https://www.youtube.com/feeds/videos.xml?channel_id=$id';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Channel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
