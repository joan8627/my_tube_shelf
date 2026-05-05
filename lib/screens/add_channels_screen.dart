import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/channel.dart';
import '../providers/subscriptions_provider.dart';
import '../services/channel_lookup_service.dart';
import '../services/storage_service.dart';
import '../widgets/cached_thumbnail.dart';

class AddChannelsScreen extends StatefulWidget {
  const AddChannelsScreen({super.key});

  @override
  State<AddChannelsScreen> createState() => _AddChannelsScreenState();
}

class _AddChannelsScreenState extends State<AddChannelsScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _lookupService = ChannelLookupService();
  List<Channel> _channels = [];
  bool _isLoading = false;
  String? _error;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _loadExistingChannels();
  }

  void _loadExistingChannels() {
    final subsProvider = context.read<SubscriptionsProvider>();
    setState(() {
      _channels = List.from(subsProvider.channels);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _addChannel() async {
    final input = _controller.text.trim();
    if (input.isEmpty) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final channel = await _lookupService.lookupChannel(input);

    if (!mounted) return;

    if (channel == null) {
      setState(() {
        _isLoading = false;
        _error = 'Could not find channel. Check the URL and try again.';
      });
      return;
    }

    // Check if already added
    if (_channels.any((c) => c.id == channel.id)) {
      setState(() {
        _isLoading = false;
        _error = 'Channel already added.';
      });
      return;
    }

    _channels.add(channel);
    _hasChanges = true;
    _controller.clear();

    setState(() {
      _isLoading = false;
    });

    await _saveChannels();
  }

  Future<void> _removeChannel(Channel channel) async {
    setState(() {
      _channels.remove(channel);
      _hasChanges = true;
    });
    await _saveChannels();
  }

  Future<void> _saveChannels() async {
    final subsProvider = context.read<SubscriptionsProvider>();
    final storageService = context.read<StorageService>();

    // Clear signed out flag since user is adding channels
    await storageService.setSignedOut(false);
    var userEmail = subsProvider.currentUserEmail;
    if (userEmail == null) {
      userEmail = SubscriptionsProvider.manualUserId;
      subsProvider.setCurrentUserEmail(userEmail);
    }
    await storageService.saveChannels(
      _channels,
      forUserEmail: userEmail,
      immediate: true,
    );
    await subsProvider.init();
  }

  void _done() {
    Navigator.pop(context, _hasChanges);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Channels'),
        actions: [
          TextButton(
            onPressed: _done,
            child: Text(
              _hasChanges ? 'Done' : 'Cancel',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add YouTube channels by entering their URL or @handle',
                    style: TextStyle(color: Colors.grey[400]),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          decoration: InputDecoration(
                            hintText: '@ChannelId or youtube.com/@ChannelId',
                            hintStyle: TextStyle(color: Colors.grey[600]),
                            errorText: _error,
                          ),
                          onSubmitted: (_) => _addChannel(),
                          enabled: !_isLoading,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _addChannel,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.add),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.grey[800]),
            Expanded(
              child: _channels.isEmpty
                  ? Center(
                      child: Text(
                        'No channels added yet',
                        style: TextStyle(color: Colors.grey[500]),
                      ),
                    )
                  : Scrollbar(
                      controller: _scrollController,
                      interactive: true,
                      child: ListView.builder(
                        controller: _scrollController,
                        itemCount: _channels.length,
                        itemBuilder: (context, index) {
                          final channel = _channels[index];
                          return ListTile(
                            leading: CachedAvatar(
                              imageUrl: channel.thumbnailUrl,
                              fallbackText: channel.title,
                            ),
                            title: Text(channel.title),
                            trailing: IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => _removeChannel(channel),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
