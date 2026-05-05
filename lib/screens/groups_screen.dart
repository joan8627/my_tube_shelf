import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/subscriptions_provider.dart';
import '../models/channel_group.dart';
import '../widgets/cached_thumbnail.dart';
import 'group_detail_screen.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SubscriptionsProvider>();

    return Scaffold(
      body: provider.groups.isEmpty
          ? _buildEmptyState(context, provider)
          : _buildGroupList(context, provider),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showCreateGroupDialog(context, provider),
        child: const Icon(Icons.add),
      ),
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
          const Icon(Icons.folder_open, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('No groups yet', style: TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text(
            'Create groups to organize your subscriptions',
            style: TextStyle(color: Colors.grey[400]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showCreateGroupDialog(context, provider),
            icon: const Icon(Icons.add),
            label: const Text('Create Group'),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupList(BuildContext context, SubscriptionsProvider provider) {
    return RefreshIndicator(
      onRefresh: () => provider.init(forceCloud: true),
      child: Scrollbar(
        controller: _scrollController,
        interactive: true,
        child: ReorderableListView.builder(
          scrollController: _scrollController,
          padding: const EdgeInsets.only(bottom: 80),
          itemCount: provider.groups.length,
          onReorder: (oldIndex, newIndex) {
            provider.reorderGroups(oldIndex, newIndex);
          },
          proxyDecorator: (child, index, animation) {
            return AnimatedBuilder(
              animation: animation,
              builder: (context, child) {
                final elevation = lerpDouble(0, 6, animation.value)!;
                return Material(
                  elevation: elevation,
                  color: Colors.transparent,
                  shadowColor: Colors.black54,
                  child: child,
                );
              },
              child: child,
            );
          },
          itemBuilder: (context, index) {
            final group = provider.groups[index];
            return _GroupCard(
              key: ValueKey(group.id),
              group: group,
              provider: provider,
            );
          },
        ),
      ),
    );
  }

  void _showCreateGroupDialog(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create New Group'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: 'e.g. News, Education, Sports',
            hintStyle: TextStyle(color: Colors.grey[600]),
          ),
          autofocus: true,
          textCapitalization: TextCapitalization.words,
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
                final group = await provider.createGroup(name);
                if (group == null) {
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
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final ChannelGroup group;
  final SubscriptionsProvider provider;

  const _GroupCard({super.key, required this.group, required this.provider});

  @override
  Widget build(BuildContext context) {
    final channels = provider.getChannelsForGroup(group.id);
    final thumbnails = channels.take(4).toList();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => GroupDetailScreen(groupId: group.id),
            ),
          );
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Thumbnail grid
              SizedBox(
                width: 64,
                height: 64,
                child: thumbnails.isEmpty
                    ? Container(
                        decoration: BoxDecoration(
                          color: Colors.grey[800],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.folder, color: Colors.grey),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: _buildThumbnailGrid(thumbnails),
                      ),
              ),
              const SizedBox(width: 16),
              // Group info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${channels.length} channel${channels.length == 1 ? '' : 's'}',
                      style: TextStyle(color: Colors.grey[400], fontSize: 14),
                    ),
                  ],
                ),
              ),
              // Menu
              PopupMenuButton<String>(
                tooltip:
                    '', // Disable tooltip to prevent issues during reorder drag
                onSelected: (value) {
                  switch (value) {
                    case 'add_channels':
                      _showAddChannelsDialog(context, provider);
                      break;
                    case 'rename':
                      _showRenameDialog(context);
                      break;
                    case 'delete':
                      _showDeleteConfirmation(context);
                      break;
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'add_channels',
                    child: Row(
                      children: [
                        Icon(Icons.playlist_add),
                        SizedBox(width: 8),
                        Text('Add Channels'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: [
                        Icon(Icons.edit),
                        SizedBox(width: 8),
                        Text('Rename'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, color: Colors.red),
                        SizedBox(width: 8),
                        Text('Delete', style: TextStyle(color: Colors.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnailGrid(List thumbnails) {
    if (thumbnails.length == 1) {
      return _buildThumbnail(thumbnails[0].thumbnailUrl);
    }

    return GridView.count(
      crossAxisCount: 2,
      physics: const NeverScrollableScrollPhysics(),
      children: thumbnails.take(4).map((channel) {
        return _buildThumbnail(channel.thumbnailUrl);
      }).toList(),
    );
  }

  Widget _buildThumbnail(String? url) {
    return CachedThumbnail(
      imageUrl: url,
      fit: BoxFit.cover,
      errorWidget: Container(color: Colors.grey[800]),
    );
  }

  void _showRenameDialog(BuildContext context) {
    final controller = TextEditingController(text: group.name);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename Group'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Group name'),
          autofocus: true,
          textCapitalization: TextCapitalization.words,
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
                final success = await provider.renameGroup(group.id, name);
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

  void _showDeleteConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Group'),
        content: Text(
          'Are you sure you want to delete "${group.name}"? '
          'This will not delete the channels.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              provider.deleteGroup(group.id);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showAddChannelsDialog(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _AddChannelsToGroupGroupSheet(group: group, provider: provider),
    );
  }
}

class _AddChannelsToGroupGroupSheet extends StatefulWidget {
  final ChannelGroup group;
  final SubscriptionsProvider provider;

  const _AddChannelsToGroupGroupSheet({
    required this.group,
    required this.provider,
  });

  @override
  State<_AddChannelsToGroupGroupSheet> createState() =>
      _AddChannelsToGroupGroupSheetState();
}

class _AddChannelsToGroupGroupSheetState
    extends State<_AddChannelsToGroupGroupSheet> {
  final Set<String> _selectedChannelIds = {};
  bool _onlyUngrouped = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Get all channels that are NOT already in this group
    var availableChannels = widget.provider.channels
        .where((c) => !widget.group.containsChannel(c.id))
        .toList();

    // Apply ungrouped filter
    if (_onlyUngrouped) {
      final allGroupedIds = <String>{};
      for (final g in widget.provider.groups) {
        allGroupedIds.addAll(g.channelIds);
      }
      availableChannels = availableChannels
          .where((c) => !allGroupedIds.contains(c.id))
          .toList();
    }

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      availableChannels = availableChannels
          .where(
            (c) => c.title.toLowerCase().contains(_searchQuery.toLowerCase()),
          )
          .toList();
    }

    // Sort alphabetically
    availableChannels.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.7, // Increased height for search box
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: 8,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add channels to "${widget.group.name}"',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      FilterChip(
                        label: const Text('Only Ungrouped'),
                        selected: _onlyUngrouped,
                        side: _onlyUngrouped
                            ? BorderSide.none
                            : BorderSide(color: Colors.grey[700]!),
                        onSelected: (value) {
                          setState(() {
                            _onlyUngrouped = value;
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search channels...',
                      hintStyle: TextStyle(color: Colors.grey[600]),
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: Theme.of(context).scaffoldBackgroundColor,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 0,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                });
                              },
                            )
                          : null,
                    ),
                    onChanged: (value) {
                      setState(() {
                        _searchQuery = value;
                      });
                    },
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.grey[800]),
            if (availableChannels.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.search_off,
                        size: 48,
                        color: Colors.grey,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _searchQuery.isNotEmpty
                            ? 'No channels match your search'
                            : 'No available channels to add',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: Scrollbar(
                  controller: scrollController,
                  interactive: true,
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: availableChannels.length,
                    itemBuilder: (context, index) {
                      final channel = availableChannels[index];
                      final isSelected = _selectedChannelIds.contains(channel.id);

                      return CheckboxListTile(
                        secondary: CachedAvatar(
                          imageUrl: channel.thumbnailUrl,
                          fallbackText: channel.title,
                        ),
                        title: Text(
                          channel.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        value: isSelected,
                        onChanged: (value) {
                          setState(() {
                            if (value == true) {
                              _selectedChannelIds.add(channel.id);
                            } else {
                              _selectedChannelIds.remove(channel.id);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _selectedChannelIds.isEmpty
                      ? null
                      : () async {
                          await widget.provider.addChannelsToGroup(
                            _selectedChannelIds.toList(),
                            widget.group.id,
                          );
                          if (context.mounted) Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Added ${_selectedChannelIds.length} ${_selectedChannelIds.length == 1 ? 'channel' : 'channels'} to "${widget.group.name}"',
                              ),
                            ),
                          );
                        },
                  child: Text('Add ${_selectedChannelIds.length} ${_selectedChannelIds.length == 1 ? 'Channel' : 'Channels'}'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
