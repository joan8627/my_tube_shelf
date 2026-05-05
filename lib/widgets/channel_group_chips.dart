import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/channel_group.dart';
import '../providers/subscriptions_provider.dart';

class ChannelGroupChips extends StatelessWidget {
  final List<ChannelGroup> groups;
  final String channelId;

  const ChannelGroupChips({
    super.key,
    required this.groups,
    required this.channelId,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: groups.map((group) {
        return _GroupChip(group: group, channelId: channelId);
      }).toList(),
    );
  }
}

class _GroupChip extends StatelessWidget {
  final ChannelGroup group;
  final String channelId;

  const _GroupChip({required this.group, required this.channelId});

  @override
  Widget build(BuildContext context) {
    return InputChip(
      label: Text(group.name, style: TextStyle(fontSize: 11, color: Colors.grey[300])),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onDeleted: () {
        context.read<SubscriptionsProvider>().removeChannelFromGroup(
          channelId,
          group.id,
        );
      },
      deleteIconColor: Colors.grey,
    );
  }
}
