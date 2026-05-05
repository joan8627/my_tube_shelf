import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import '../providers/subscriptions_provider.dart';
import '../providers/feed_provider.dart';
import '../models/video.dart';
import '../models/channel_group.dart';
import '../widgets/cached_thumbnail.dart';
import '../services/storage_service.dart';
import '../services/youtube_auth_service.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  TabController? _tabController;
  String? _selectedGroupId;
  bool _initialLoadScheduled = false;
  late bool _isGridView;

  // Special ID for the "All" tab
  static const String _allTabId = '__all__';

  @override
  void initState() {
    super.initState();
    // Default to grid view on macOS or wide screens (tablets/desktops)
    _isGridView = false;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Default to grid view on wide screens (tablets/desktops)
    // We do this here because MediaQuery needs context
    final width = MediaQuery.of(context).size.width;
    final isDesktop =
        Theme.of(context).platform == TargetPlatform.macOS ||
        Theme.of(context).platform == TargetPlatform.windows ||
        Theme.of(context).platform == TargetPlatform.linux;
    if (width > 600 || isDesktop) {
      _isGridView = true;
    }

    final groups = context.read<SubscriptionsProvider>().groups;
    final storageService = context.read<StorageService>();

    // Total tabs = 1 (All) + number of groups
    final totalTabs = 1 + groups.length;

    if (totalTabs > 0 && _tabController == null) {
      // Restore last selected group (index 0 is "All", groups start at index 1)
      final lastId = storageService.lastSelectedGroupId;
      int initialIndex = 0; // Default to "All" tab
      if (lastId == _allTabId) {
        initialIndex = 0;
      } else if (lastId != null) {
        final groupIndex = groups.indexWhere((g) => g.id == lastId);
        if (groupIndex != -1) {
          initialIndex = groupIndex + 1; // +1 because "All" is at index 0
        }
      }

      _tabController = TabController(
        length: totalTabs,
        vsync: this,
        initialIndex: initialIndex,
      );
      _selectedGroupId = initialIndex == 0
          ? _allTabId
          : groups[initialIndex - 1].id;

      // Defer initial load to avoid setState during build
      if (!_initialLoadScheduled) {
        _initialLoadScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadFeed());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAutoRefresh();
    }
  }

  void _checkAutoRefresh() {
    if (!mounted) return;
    final feedProvider = context.read<FeedProvider>();
    if (feedProvider.shouldAutoRefresh && !feedProvider.isLoading) {
      _loadFeed();
    }
  }

  void _loadFeed() {
    if (_selectedGroupId == null || !mounted) return;

    final subsProvider = context.read<SubscriptionsProvider>();
    final feedProvider = context.read<FeedProvider>();

    if (_selectedGroupId == _allTabId) {
      // Load feed for all channels
      feedProvider.loadFeedForGroup(
        groupId: _allTabId,
        channels: subsProvider.channels,
      );
    } else {
      final channels = subsProvider.getChannelsForGroup(_selectedGroupId!);
      feedProvider.loadFeedForGroup(
        groupId: _selectedGroupId!,
        channels: channels,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final subsProvider = context.watch<SubscriptionsProvider>();
    final feedProvider = context.watch<FeedProvider>();
    final groups = subsProvider.groups;

    // Total tabs = 1 (All) + number of groups
    final totalTabs = 1 + groups.length;

    // Rebuild tab controller if tabs changed
    if (_tabController == null || _tabController!.length != totalTabs) {
      _tabController?.dispose();

      final storageService = context.read<StorageService>();
      final lastId = storageService.lastSelectedGroupId;
      int initialIndex = 0; // Default to "All" tab
      if (lastId == _allTabId) {
        initialIndex = 0;
      } else if (lastId != null) {
        final groupIndex = groups.indexWhere((g) => g.id == lastId);
        if (groupIndex != -1) {
          initialIndex = groupIndex + 1;
        }
      }

      _tabController = TabController(
        length: totalTabs,
        vsync: this,
        initialIndex: initialIndex,
      );
      _selectedGroupId = initialIndex == 0
          ? _allTabId
          : groups[initialIndex - 1].id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadFeed());
    }

    return Column(
      children: [
        // Group tabs
        _buildTabBar(groups),
        // Sort options
        _buildSortBar(feedProvider),
        // Video feed
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              // "All" tab - shows all channels
              _GroupFeedView(
                groupId: _allTabId,
                isGridView: _isGridView,
                onRefresh: () async {
                  await feedProvider.loadFeedForGroup(
                    groupId: _allTabId,
                    channels: subsProvider.channels,
                  );
                },
              ),
              // Group tabs
              ...groups.map((group) {
                return _GroupFeedView(
                  groupId: group.id,
                  isGridView: _isGridView,
                  onRefresh: () async {
                    final channels = subsProvider.getChannelsForGroup(group.id);
                    await feedProvider.loadFeedForGroup(
                      groupId: group.id,
                      channels: channels,
                    );
                  },
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.video_library, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('No groups yet', style: TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text(
            'Create groups to see your personalized feed',
            style: TextStyle(color: Colors.grey[400]),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(List<ChannelGroup> groups) {
    return TabBar(
      controller: _tabController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerColor: Colors.grey[300],
      dividerHeight: 1.5,
      onTap: (index) {
        // Index 0 is "All", groups start at index 1
        final groupId = index == 0 ? _allTabId : groups[index - 1].id;
        setState(() => _selectedGroupId = groupId);
        context.read<StorageService>().setLastSelectedGroupId(groupId);
        _loadFeed();
      },
      tabs: [
        const Tab(text: 'All'),
        ...groups.map((group) => Tab(text: group.name)),
      ],
    );
  }

  Widget _buildSortBar(FeedProvider feedProvider) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Text('Sort by: '),
          ChoiceChip(
            label: const Text('Recent'),
            selected: feedProvider.sortMode == SortMode.recent,
            side: feedProvider.sortMode == SortMode.recent
                ? BorderSide.none
                : BorderSide(color: Colors.grey[700]!),
            onSelected: (selected) {
              if (selected) feedProvider.setSortMode(SortMode.recent);
            },
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Popular'),
            selected: feedProvider.sortMode == SortMode.popularity,
            side: feedProvider.sortMode == SortMode.popularity
                ? BorderSide.none
                : BorderSide(color: Colors.grey[700]!),
            onSelected: (selected) {
              if (selected) feedProvider.setSortMode(SortMode.popularity);
            },
          ),
          // const SizedBox(width: 16),
          const SizedBox(width: 16),
          if (feedProvider.isLoading)
            Text(
              '${feedProvider.loadProgress}/${feedProvider.loadTotal}',
              style: TextStyle(color: Colors.grey[400]),
            ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(_isGridView ? Icons.view_list : Icons.grid_view),
            onPressed: () {
              setState(() {
                _isGridView = !_isGridView;
              });
            },
            tooltip: _isGridView ? 'List View' : 'Grid View',
          ),
        ],
      ),
    );
  }
}

class _GroupFeedView extends StatefulWidget {
  final String groupId;
  final bool isGridView;
  final Future<void> Function() onRefresh;

  const _GroupFeedView({
    required this.groupId,
    required this.isGridView,
    required this.onRefresh,
  });

  @override
  State<_GroupFeedView> createState() => _GroupFeedViewState();
}

class _GroupFeedViewState extends State<_GroupFeedView> {
  bool _hasTriggeredAutoLoad = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _GroupFeedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset auto-load flag when group changes
    if (oldWidget.groupId != widget.groupId) {
      _hasTriggeredAutoLoad = false;
    }
  }

  /// Calculate the number of columns based on available width.
  /// Targets ~300px per card for a good viewing experience.
  int _calculateCrossAxisCount(double width) {
    const minCardWidth = 280.0;
    const maxCardWidth = 400.0;

    // Calculate how many cards fit at minimum width
    int count = (width / minCardWidth).floor();

    // Ensure at least 1 column, cap at reasonable maximum
    count = count.clamp(1, 6);

    // Check if cards would be too wide with this count
    final cardWidth = width / count;
    if (cardWidth > maxCardWidth && count < 6) {
      count = (width / maxCardWidth).ceil().clamp(1, 6);
    }

    return count;
  }

  @override
  Widget build(BuildContext context) {
    final feedProvider = context.watch<FeedProvider>();
    final subsProvider = context.watch<SubscriptionsProvider>();
    final videos = feedProvider.getVideosForGroup(widget.groupId);

    // Get channels for this group to check if we should auto-load
    final channels = widget.groupId == '__all__'
        ? subsProvider.channels
        : subsProvider.getChannelsForGroup(widget.groupId);

    // Auto-load if we have channels but no videos and not currently loading
    if (channels.isNotEmpty &&
        videos.isEmpty &&
        !feedProvider.isLoading &&
        !_hasTriggeredAutoLoad) {
      _hasTriggeredAutoLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onRefresh();
      });
    }

    if (feedProvider.isLoading && videos.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (feedProvider.error != null && videos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Text('Error: ${feedProvider.error}'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: widget.onRefresh,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (videos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.video_library, size: 48, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('No videos in this group'),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: widget.onRefresh,
              child: const Text('Load Videos'),
            ),
          ],
        ),
      );
    }

    final hasViewedVideos = videos.any((v) => feedProvider.isVideoViewed(v.id));

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: widget.isGridView
          ? LayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount = _calculateCrossAxisCount(
                  constraints.maxWidth,
                );
                // More vertical spacing on iOS for better touch scrolling
                final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
                final mainAxisSpacing = isIOS ? 16.0 : 4.0;
                return Scrollbar(
                  controller: _scrollController,
                  interactive: true,
                  child: CustomScrollView(
                    controller: _scrollController,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.all(12),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                // 16:9 thumbnail + compact info area
                                childAspectRatio: crossAxisCount == 1
                                    ? 1.8
                                    : 1.0,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: mainAxisSpacing,
                              ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) =>
                                _VideoCard(video: videos[index], isGrid: true),
                            childCount: videos.length,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildFooter(context, hasViewedVideos),
                      ),
                    ],
                  ),
                );
              },
            )
          : Scrollbar(
              controller: _scrollController,
              interactive: true,
              child: ListView.builder(
                controller: _scrollController,
                itemCount: videos.length + 1, // +1 for footer
                itemBuilder: (context, index) {
                  if (index == videos.length) {
                    return _buildFooter(context, hasViewedVideos);
                  }
                  return _VideoCard(video: videos[index], isGrid: false);
                },
              ),
            ),
    );
  }

  Widget _buildFooter(BuildContext context, bool hasViewedVideos) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      child: Column(
        children: [
          Text(
            'Showing recent videos only - No ongoing YouTube login required.',
            style: TextStyle(color: Colors.red[600], fontSize: 13),
            textAlign: TextAlign.center,
          ),
          if (hasViewedVideos) ...[
            const SizedBox(height: 12),
            Text(
              'Visited status is based only on videos opened in this app (no access to your YouTube watch history).',
              style: TextStyle(
                color: Colors.grey[500],
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _VideoCard extends StatelessWidget {
  final Video video;
  final bool isGrid;

  const _VideoCard({required this.video, this.isGrid = false});

  @override
  Widget build(BuildContext context) {
    final isViewed = context.watch<FeedProvider>().isVideoViewed(video.id);
    final isMacOS = Theme.of(context).platform == TargetPlatform.macOS;

    return Card(
      margin: isGrid
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openVideo(context),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail
            GestureDetector(
              onSecondaryTapDown: isMacOS
                  ? (details) =>
                        _showContextMenu(context, details.globalPosition)
                  : null,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(
                      opacity: isViewed ? 0.4 : 1.0,
                      child: CachedThumbnail(
                        imageUrl: video.thumbnailUrl,
                        fit: BoxFit.cover,
                      ),
                    ),
                    // Duration badge (bottom-right)
                    if (video.formattedDuration != null)
                      Positioned(
                        bottom: isGrid ? 4 : 8,
                        right: isGrid ? 4 : 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            video.formattedDuration!,
                            style: TextStyle(
                              fontSize: isGrid ? 10 : 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    // Time ago badge (bottom-left, or bottom-right if no duration)
                    Positioned(
                      bottom: isGrid ? 4 : 8,
                      left: video.formattedDuration != null
                          ? (isGrid ? 4 : 8)
                          : null,
                      right: video.formattedDuration == null
                          ? (isGrid ? 4 : 8)
                          : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _formatTimeAgo(video.publishedAt),
                          style: TextStyle(
                            fontSize: isGrid ? 10 : 12,
                            color: isViewed ? Colors.white54 : Colors.white,
                          ),
                        ),
                      ),
                    ),
                    if (isViewed)
                      Positioned(
                        top: isGrid ? 4 : 8,
                        left: isGrid ? 4 : 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: Colors.white24,
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: isGrid ? 10 : 12,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'OPENED',
                                style: TextStyle(
                                  fontSize: isGrid ? 9 : 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white70,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Video info
            if (isGrid)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: _buildVideoInfo(context, isViewed),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(12),
                child: _buildVideoInfo(context, isViewed),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoInfo(BuildContext context, bool isViewed) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                video.title,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: isGrid ? 13 : 14,
                  color: isViewed ? Colors.white54 : Colors.white,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                video.channelTitle,
                style: TextStyle(
                  color: isViewed ? Colors.white24 : Colors.grey[400],
                  fontSize: isGrid ? 11 : 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (video.viewCount != null) ...[
                const SizedBox(height: 2),
                Text(
                  '${_formatViewCount(video.viewCount!)} views',
                  style: TextStyle(
                    color: isViewed ? Colors.white24 : Colors.grey[500],
                    fontSize: isGrid ? 11 : 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!isGrid) // Hide menu in grid view to save space
          IconButton(
            icon: Icon(
              Icons.more_vert,
              color: isViewed ? Colors.white24 : null,
            ),
            onPressed: () => _showVideoOptions(context),
          ),
      ],
    );
  }

  Future<void> _openVideo(BuildContext context) async {
    // Mark video as viewed
    context.read<FeedProvider>().markVideoAsViewed(video.id);

    final uri = Uri.parse(video.videoUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showContextMenu(BuildContext context, Offset position) {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final feedProvider = context.read<FeedProvider>();
    final isViewed = feedProvider.isVideoViewed(video.id);

    showMenu(
      context: context,
      position: RelativeRect.fromRect(
        position & const Size(40, 40),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          child: const Row(
            children: [
              Icon(Icons.copy, size: 18),
              SizedBox(width: 12),
              Text('Copy URL'),
            ],
          ),
          onTap: () {
            Clipboard.setData(ClipboardData(text: video.videoUrl));
            // Show snackbar after menu closes
            Future.delayed(const Duration(milliseconds: 100), () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Video URL copied to clipboard'),
                  duration: Duration(seconds: 2),
                ),
              );
            });
          },
        ),
        PopupMenuItem(
          child: Row(
            children: [
              Icon(
                isViewed
                    ? Icons.remove_circle_outline
                    : Icons.check_circle_outline,
                size: 18,
              ),
              const SizedBox(width: 12),
              Text(isViewed ? 'Mark as Unopened' : 'Mark as Opened'),
            ],
          ),
          onTap: () {
            if (isViewed) {
              // Toggle back to unviewed (you'll need to add this method if it doesn't exist)
              feedProvider.markVideoAsViewed(video.id);
            } else {
              feedProvider.markVideoAsViewed(video.id);
            }
          },
        ),
      ],
    );
  }

  void _showVideoOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open in YouTube'),
              onTap: () {
                Navigator.pop(context);
                _openVideo(context);
              },
            ),
            // ListTile(
            //   leading: const Icon(Icons.share),
            //   title: const Text('Share'),
            //   onTap: () async {
            //     Navigator.pop(context);
            //     await Share.share(video.videoUrl);
            //   },
            // ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('Copy Link'),
              onTap: () {
                Navigator.pop(context);
                Clipboard.setData(ClipboardData(text: video.videoUrl));
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('Link copied')));
              },
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimeAgo(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays > 365) {
      return '${(difference.inDays / 365).floor()}y ago';
    } else if (difference.inDays > 30) {
      return '${(difference.inDays / 30).floor()}mo ago';
    } else if (difference.inDays > 7) {
      return '${(difference.inDays / 7).floor()}w ago';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  String _formatViewCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    } else {
      return NumberFormat('#,###').format(count);
    }
  }
}
