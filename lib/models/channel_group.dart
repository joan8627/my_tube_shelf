import 'package:json_annotation/json_annotation.dart';

part 'channel_group.g.dart';

@JsonSerializable()
class ChannelGroup {
  final String id;
  String name;
  String? userId;
  final List<String> channelIds;
  final DateTime createdAt;
  DateTime updatedAt;

  ChannelGroup({
    required this.id,
    required this.name,
    this.userId,
    List<String>? channelIds,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : channelIds = channelIds ?? [],
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  factory ChannelGroup.fromJson(Map<String, dynamic> json) =>
      _$ChannelGroupFromJson(json);
  Map<String, dynamic> toJson() => _$ChannelGroupToJson(this);

  void addChannel(String channelId) {
    if (!channelIds.contains(channelId)) {
      channelIds.add(channelId);
      updatedAt = DateTime.now();
    }
  }

  void removeChannel(String channelId) {
    channelIds.remove(channelId);
    updatedAt = DateTime.now();
  }

  bool containsChannel(String channelId) => channelIds.contains(channelId);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChannelGroup &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
