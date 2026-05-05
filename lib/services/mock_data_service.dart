import '../models/channel.dart';
import '../models/channel_group.dart';

/// Provides sample channel data for debug mode.
/// These are real YouTube channels - videos are fetched via real RSS feeds.
class MockDataService {
  static final List<Channel> mockChannels = [
    Channel(
      id: 'UCUdOoVWuWmgo1wByzcsyKDQ',
      title: 'FRANCE 24 Español',
      description: 'FRANCE 24, la cadena internacional de noticias 24/7.',
      thumbnailUrl:
          'https://yt3.googleusercontent.com/ytc/AIdro_nqRf0XQ2T1LmOzMKoAOhzDE51OgR1I0uSzBKH7wFbmGw=s176-c-k-c0x00ffffff-no-rj',
      customUrl: '@France24_es',
      subscribedAt: DateTime.now().subtract(const Duration(days: 180)),
    ),
    Channel(
      id: 'UCepVy23t8l-CEaASZzfo9Jg',
      title: 'Fashion Channel',
      description:
          'The best videos about fashion, style, trends and the most famous top models.',
      thumbnailUrl:
          'https://yt3.googleusercontent.com/ytc/AIdro_mdNSFk3kk1ceKaI5lJmJkMGhnHqQN3w8bP2XGYeg=s176-c-k-c0x00ffffff-no-rj',
      customUrl: '@FashionChannel',
      subscribedAt: DateTime.now().subtract(const Duration(days: 120)),
    ),
    Channel(
      id: 'UC-olnW3ozslEnWdHtzNh19A',
      title: 'Poker Gossip',
      description: 'Poker highlights and entertainment.',
      thumbnailUrl:
          'https://yt3.googleusercontent.com/ytc/AIdro_kL3jTVQb8n3kNgRDmk7Gq3XZFQ8k3N3w8bP2XGYeg=s176-c-k-c0x00ffffff-no-rj',
      customUrl: '@pokergossip',
      subscribedAt: DateTime.now().subtract(const Duration(days: 90)),
    ),
    Channel(
      id: 'UCSTAsRH85wPdUHYeBNDaf7A',
      title: 'Zoufryy Media',
      description: 'Entertainment and viral content.',
      thumbnailUrl:
          'https://yt3.googleusercontent.com/ytc/AIdro_nqRf0XQ2T1LmOzMKoAOhzDE51OgR1I0uSzBKH7wFbmGw=s176-c-k-c0x00ffffff-no-rj',
      customUrl: '@Zoufryymedia',
      subscribedAt: DateTime.now().subtract(const Duration(days: 60)),
    ),
    Channel(
      id: 'UCU4cKEdjmchL_eN-X7VQ_mA',
      title: '睡前故事郎-快速入睡',
      description: '睡前故事，帮助你快速入睡。Bedtime stories to help you fall asleep.',
      thumbnailUrl:
          'https://yt3.googleusercontent.com/ytc/AIdro_mdNSFk3kk1ceKaI5lJmJkMGhnHqQN3w8bP2XGYeg=s176-c-k-c0x00ffffff-no-rj',
      customUrl: '@睡前故事郎-快速入睡',
      subscribedAt: DateTime.now().subtract(const Duration(days: 45)),
    ),
    Channel(
      id: 'UC0QHWhjbe5fGJEPz3sVb6nw',
      title: 'Doctor Mike',
      description:
          'Board Certified Family Medicine Doctor making medicine fun and accessible.',
      thumbnailUrl:
          'https://yt3.googleusercontent.com/ytc/AIdro_kk3kk1ceKaI5lJmJkMGhnHqQN3w8bP2XGYegwFbmGw=s176-c-k-c0x00ffffff-no-rj',
      customUrl: '@DoctorMike',
      subscribedAt: DateTime.now().subtract(const Duration(days: 200)),
    ),
  ];

  static final List<ChannelGroup> mockGroups = [
    ChannelGroup(
      id: 'group-news',
      name: 'News',
      channelIds: ['UCUdOoVWuWmgo1wByzcsyKDQ'],
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    ),
    ChannelGroup(
      id: 'group-entertainment',
      name: 'Entertainment',
      channelIds: [
        'UCepVy23t8l-CEaASZzfo9Jg',
        'UC-olnW3ozslEnWdHtzNh19A',
        'UCSTAsRH85wPdUHYeBNDaf7A',
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 20)),
    ),
  ];
}
