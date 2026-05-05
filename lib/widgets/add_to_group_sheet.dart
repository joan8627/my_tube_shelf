import 'package:flutter/material.dart';
import '../models/channel.dart';
import '../providers/subscriptions_provider.dart';

class AddToGroupSheet extends StatelessWidget {
  final Channel channel;
  final SubscriptionsProvider provider;

  const AddToGroupSheet({
    super.key,
    required this.channel,
    required this.provider,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: provider,
      builder: (context, child) {
        final groups = provider.groups;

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
                          'Add "${channel.title}" to groups',
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.add),
                        label: Text('New Group', style: TextStyle(color: Colors.grey[200])),
                        onPressed: () => _createNewGroup(context),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: Colors.grey[800]),
                Expanded(
                  child: groups.isEmpty
                      ? const Center(child: Text('No groups yet. Create one!'))
                      : ListView.builder(
                          controller: scrollController,
                          itemCount: groups.length,
                          itemBuilder: (context, index) {
                            final group = groups[index];
                            final isInGroup = provider.isChannelInGroup(
                              channel.id,
                              group.id,
                            );

                            return CheckboxListTile(
                              title: Text(group.name),
                              subtitle: Text(
                                '${group.channelIds.length} channels',
                                style: TextStyle(color: Colors.grey[400]),
                              ),
                              value: isInGroup,
                              onChanged: (value) async {
                                await provider.toggleChannelInGroup(
                                  channel.id,
                                  group.id,
                                );
                                if (context.mounted) {
                                  final isAdded = provider.isChannelInGroup(
                                    channel.id,
                                    group.id,
                                  );
                                  ScaffoldMessenger.of(
                                    context,
                                  ).clearSnackBars();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        isAdded
                                            ? 'Added to ${group.name}'
                                            : 'Removed from ${group.name}',
                                      ),
                                      duration: const Duration(seconds: 1),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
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
                await provider.addChannelToGroup(channel.id, group.id);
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
