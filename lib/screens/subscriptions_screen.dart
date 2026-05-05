import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/auth_provider.dart';
import '../providers/subscriptions_provider.dart';
import '../models/channel.dart';
import '../widgets/channel_group_chips.dart';
import '../widgets/add_to_group_sheet.dart';
import '../widgets/cached_thumbnail.dart';
import 'add_channels_screen.dart';

class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SubscriptionsProvider>();
    final authProvider = context.watch<AuthProvider>();
    final isSelectionMode = provider.isSelectionMode;
    final isManualMode = !authProvider.isSignedIn;

    return Stack(
      children: [
        Column(
          children: [
            // Selection Mode Header or Search Bar
            if (isSelectionMode)
              Container(
                color: Theme.of(context).primaryColor.withOpacity(0.1),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: provider.clearSelection,
                      tooltip: 'Cancel selection',
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${provider.selectedChannelIds.length} selected',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    ElevatedButton.icon(
                      onPressed: () =>
                          _showBulkAddToGroupDialog(context, provider),
                      icon: const Icon(Icons.add),
                      label: const Text('Add to Group'),
                    ),
                  ],
                ),
              )
            else
              // Search and filter bar
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search (Long press to select)',
                          hintStyle: TextStyle(color: Colors.grey[600]),
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _searchController.clear();
                                    provider.setSearchQuery('');
                                  },
                                )
                              : null,
                        ),
                        onChanged: provider.setSearchQuery,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: provider.enterSelectionMode,
                      child: const Text('Multi-select'),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text('Ungrouped (${provider.ungroupedCount})'),
                      selected: provider.filter == SubscriptionFilter.ungrouped,
                      side: provider.filter == SubscriptionFilter.ungrouped
                          ? BorderSide.none
                          : BorderSide(color: Colors.grey[700]!),
                      onSelected: (selected) {
                        provider.setFilter(
                          selected
                              ? SubscriptionFilter.ungrouped
                              : SubscriptionFilter.all,
                        );
                      },
                    ),
                  ],
                ),
              ),

            // Channel list
            Expanded(child: _buildChannelList(context, provider)),
          ],
        ),
        if (isManualMode)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton(
              onPressed: () => _navigateToAddChannels(context),
              tooltip: 'Edit channels',
              child: const Icon(Icons.edit),
            ),
          ),
      ],
    );
  }

  Future<void> _navigateToAddChannels(BuildContext context) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddChannelsScreen()),
    );
    if (result == true && context.mounted) {
      context.read<SubscriptionsProvider>().init();
    }
  }

  Widget _buildChannelList(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null) {
      final isAuthError = provider.isAuthError;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isAuthError ? Icons.lock_outline : Icons.error_outline,
              size: 48,
              color: isAuthError ? Colors.orange : Colors.red,
            ),
            const SizedBox(height: 16),
            Text(
              isAuthError
                  ? 'Your session has expired.'
                  : 'Error: ${provider.error}',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (isAuthError)
              ElevatedButton.icon(
                onPressed: () async {
                  final success = await context.read<AuthProvider>().signIn();
                  if (success) {
                    provider.fetchSubscriptions();
                  }
                },
                icon: const Icon(Icons.login),
                label: const Text('Sign In again'),
              )
            else
              ElevatedButton(
                onPressed: provider.fetchSubscriptions,
                child: const Text('Retry'),
              ),
          ],
        ),
      );
    }

    final channels = provider.filteredChannels;

    if (channels.isEmpty) {
      if (provider.channels.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.subscriptions, size: 48, color: Colors.grey),
              const SizedBox(height: 16),
              const Text('No subscriptions yet'),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: provider.fetchSubscriptions,
                child: const Text('Fetch/Refresh Subscriptions'),
              ),
              const SizedBox(height: 16),
              const Text(
                'Add/remove channels on YouTube? Refresh here.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      }
      return const Center(child: Text('No channels match your filter'));
    }

    return RefreshIndicator(
      onRefresh: () => provider.fetchSubscriptions(),
      child: Scrollbar(
        controller: _scrollController,
        interactive: true,
        child: ListView.builder(
          controller: _scrollController,
          itemCount: channels.length,
          itemBuilder: (context, index) {
            return _ChannelListTile(channel: channels[index]);
          },
        ),
      ),
    );
  }

  void _showBulkAddToGroupDialog(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => _BulkAddToGroupSheet(provider: provider),
    );
  }
}

class _ChannelListTile extends StatelessWidget {
  final Channel channel;

  const _ChannelListTile({required this.channel});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SubscriptionsProvider>();
    final groups = provider.getGroupsForChannel(channel.id);
    final isSelectionMode = provider.isSelectionMode;
    final isSelected = provider.selectedChannelIds.contains(channel.id);

    void toggleSelection() {
      provider.toggleChannelSelection(channel.id);
    }

    return ListTile(
      leading: isSelectionMode
          ? Checkbox(value: isSelected, onChanged: (_) => toggleSelection())
          : CachedAvatar(
              imageUrl: channel.thumbnailUrl,
              fallbackText: channel.title,
            ),
      title: Text(channel.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: groups.isEmpty
          ? const Text('Not in any group', style: TextStyle(color: Colors.grey))
          : ChannelGroupChips(groups: groups, channelId: channel.id),
      trailing: isSelectionMode
          ? null
          : IconButton(
              icon: const Icon(Icons.add),
              onPressed: () => _showAddToGroupDialog(context, provider),
              tooltip: 'Add to group',
            ),
      onTap: isSelectionMode
          ? toggleSelection
          : () => _showChannelDetails(context, provider),
      onLongPress: isSelectionMode ? null : toggleSelection,
      selected: isSelected,
    );
  }

  void _showAddToGroupDialog(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          AddToGroupSheet(channel: channel, provider: provider),
    );
  }

  void _showChannelDetails(
    BuildContext context,
    SubscriptionsProvider provider,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _ChannelDetailsSheet(channel: channel, provider: provider),
    );
  }
}

class _ChannelDetailsSheet extends StatelessWidget {
  final Channel channel;
  final SubscriptionsProvider provider;

  const _ChannelDetailsSheet({required this.channel, required this.provider});

  @override
  Widget build(BuildContext context) {
    final groups = provider.getGroupsForChannel(channel.id);

    return DraggableScrollableSheet(
      initialChildSize: 0.4,
      minChildSize: 0.2,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CachedAvatar(
                      imageUrl: channel.thumbnailUrl,
                      radius: 32,
                      fallbackText: channel.title,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            channel.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (channel.customUrl != null)
                            Text(
                              channel.customUrl!,
                              style: TextStyle(color: Colors.grey[400]),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (channel.description != null &&
                    channel.description!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    channel.description!,
                    style: TextStyle(color: Colors.grey[300]),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 24),
                Text('Groups', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (groups.isEmpty)
                  const Text(
                    'Not in any group',
                    style: TextStyle(color: Colors.grey),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: groups.map((group) {
                      return Chip(
                        label: Text(group.name,
                        style: TextStyle(color: Colors.grey[300])),
                        onDeleted: () {
                          provider.removeChannelFromGroup(channel.id, group.id);
                        },
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 16),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.open_in_browser),
                        label: Text('Visit Channel',
                            style: TextStyle(color: Colors.grey[300])),
                        onPressed: () async {
                          final uri = Uri.parse(channel.channelUrl);
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri, mode: LaunchMode.inAppWebView);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.add),
                        label: Text('Add to Group',
                            style: TextStyle(color: Colors.grey[300])),
                        onPressed: () {
                          Navigator.pop(context);
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (context) => AddToGroupSheet(
                              channel: channel,
                              provider: provider,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BulkAddToGroupSheet extends StatefulWidget {
  final SubscriptionsProvider provider;

  const _BulkAddToGroupSheet({required this.provider});

  @override
  State<_BulkAddToGroupSheet> createState() => _BulkAddToGroupSheetState();
}

class _BulkAddToGroupSheetState extends State<_BulkAddToGroupSheet> {
  final Set<String> _selectedGroupIds = {};

  @override
  Widget build(BuildContext context) {
    final groups = widget.provider.groups;
    final selectedChannelCount = widget.provider.selectedChannelIds.length;

    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add $selectedChannelCount channels to...',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('New Group'),
                    onPressed: () => _createNewGroup(context),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.grey[800]),
            Expanded(
              child: groups.isEmpty
                  ? const Center(child: Text('No groups yet. Create one!'))
                  : Scrollbar(
                      controller: scrollController,
                      interactive: true,
                      child: ListView.builder(
                        controller: scrollController,
                        itemCount: groups.length,
                        itemBuilder: (context, index) {
                          final group = groups[index];
                          final isSelected = _selectedGroupIds.contains(group.id);

                          return CheckboxListTile(
                            title: Text(group.name),
                            subtitle: Text('${group.channelIds.length} channels'),
                            value: isSelected,
                            onChanged: (value) {
                              setState(() {
                                if (value == true) {
                                  _selectedGroupIds.add(group.id);
                                } else {
                                  _selectedGroupIds.remove(group.id);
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
                  onPressed: _selectedGroupIds.isEmpty
                      ? null
                      : () async {
                          for (final groupId in _selectedGroupIds) {
                            await widget.provider.addChannelsToGroup(
                              widget.provider.selectedChannelIds.toList(),
                              groupId,
                            );
                          }
                          widget.provider.clearSelection();
                          if (context.mounted) Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Added $selectedChannelCount ${selectedChannelCount == 1 ? 'channel' : 'channels'} to ${_selectedGroupIds.length} ${_selectedGroupIds.length == 1 ? 'group' : 'groups'}',
                              ),
                            ),
                          );
                        },
                  child: const Text('Add to Selected Groups'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _createNewGroup(BuildContext context) {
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
                final group = await widget.provider.createGroup(name);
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
                if (mounted) {
                  setState(() {
                    _selectedGroupIds.add(group.id);
                  });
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
