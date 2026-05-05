import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/subscriptions_provider.dart';
import '../models/channel.dart';
import '../widgets/add_to_group_sheet.dart';
import '../widgets/cached_thumbnail.dart';

class GroupDetailScreen extends StatefulWidget {
  final String groupId;

  const GroupDetailScreen({super.key, required this.groupId});

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SubscriptionsProvider>();
    final group = provider.groups.firstWhere(
      (g) => g.id == widget.groupId,
      orElse: () => throw Exception('Group not found'),
    );
    final channels = provider.getChannelsForGroup(widget.groupId);

    return Scaffold(
      appBar: AppBar(
        title: Text(group.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () => _showRenameDialog(context, provider),
          ),
          IconButton(
            icon: const Icon(Icons.add_to_photos),
            onPressed: () => _showAddChannelsSheet(context, provider),
          ),
        ],
      ),
      body: channels.isEmpty
          ? _buildEmptyState(context, provider)
          : _buildChannelList(context, provider, channels),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.subscriptions, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text(
            'No channels in this group',
            style: TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showAddChannelsSheet(context, provider),
            icon: const Icon(Icons.add),
            label: const Text('Add Channels'),
          ),
        ],
      ),
    );
  }

  Widget _buildChannelList(
    BuildContext context,
    SubscriptionsProvider provider,
    List<Channel> channels,
  ) {
    return Scrollbar(
      controller: _scrollController,
      interactive: true,
      child: ListView.builder(
        controller: _scrollController,
        itemCount: channels.length,
        itemBuilder: (context, index) {
          final channel = channels[index];
          return ListTile(
            leading: CachedAvatar(
              imageUrl: channel.thumbnailUrl,
              fallbackText: channel.title,
            ),
            title: Text(channel.title),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.play_circle_outline),
                  tooltip: 'Open in YouTube',
                  onPressed: () async {
                    final uri = Uri.parse(channel.channelUrl);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.drive_file_move_outline),
                  tooltip: 'Move/Add to Group',
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (context) =>
                          AddToGroupSheet(channel: channel, provider: provider),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  color: Colors.red,
                  tooltip: 'Remove from this group',
                  onPressed: () {
                    provider.removeChannelFromGroup(channel.id, widget.groupId);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showRenameDialog(BuildContext context, SubscriptionsProvider provider) {
    final group = provider.groups.firstWhere((g) => g.id == widget.groupId);
    final controller = TextEditingController(text: group.name);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename Group'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Group name'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                final success = await provider.renameGroup(widget.groupId, name);
                if (!success) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('A group with this name already exists'),
                      ),
                    );
                  }
                  return;
                }
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _showAddChannelsSheet(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _AddChannelsSheet(groupId: widget.groupId, provider: provider),
    );
  }
}

class _AddChannelsSheet extends StatefulWidget {
  final String groupId;
  final SubscriptionsProvider provider;

  const _AddChannelsSheet({required this.groupId, required this.provider});

  @override
  State<_AddChannelsSheet> createState() => _AddChannelsSheetState();
}

class _AddChannelsSheetState extends State<_AddChannelsSheet> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final allChannels = widget.provider.channels;
    final filteredChannels = _searchQuery.isEmpty
        ? allChannels
        : allChannels
              .where(
                (c) =>
                    c.title.toLowerCase().contains(_searchQuery.toLowerCase()),
              )
              .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search channels...',
                  hintStyle: TextStyle(color: Colors.grey[600]),
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (value) => setState(() => _searchQuery = value),
              ),
            ),
            Expanded(
              child: Scrollbar(
                controller: scrollController,
                interactive: true,
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: filteredChannels.length,
                  itemBuilder: (context, index) {
                    final channel = filteredChannels[index];
                    final isInGroup = widget.provider.isChannelInGroup(
                      channel.id,
                      widget.groupId,
                    );

                    return CheckboxListTile(
                      secondary: CachedAvatar(
                        imageUrl: channel.thumbnailUrl,
                        fallbackText: channel.title,
                      ),
                      title: Text(channel.title),
                      value: isInGroup,
                      onChanged: (value) {
                        widget.provider.toggleChannelInGroup(
                          channel.id,
                          widget.groupId,
                        );
                        setState(() {});
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
