# MyTubeShelf

iOS app for organizing YouTube subscriptions into custom groups. Available on the [App Store](https://apps.apple.com/us/app/mytubeshelf/id6758187985).

## Overview

MyTubeShelf lets you group YouTube channels and browse their videos in a clean, distraction-free interface. It uses RSS feeds instead of the YouTube API for content retrieval, which keeps the app simple and private, but comes with some limitations:

- Shows the 15 most recent public videos per channel
- Paid videos and Shorts may not appear
- Subscription list requires manual refresh after changes

## Tech Stack

- **Flutter** - Cross-platform UI toolkit
- **Provider** - State management
- **SQLite (sqflite)** - Local storage for groups and subscriptions
- **Google Sign-In** - YouTube authentication (only for fetching subscription list)
- **RSS feeds** - Video content retrieval (avoids repeated YouTube logins)
- **iCloud** - Sync groups across iOS devices

## Project Structure

```
lib/
├── main.dart                 # App entry point
├── models/                   # Data models (Channel, Video, ChannelGroup)
├── providers/                # State management (Auth, Feed, Subscriptions)
├── screens/                  # UI screens
├── services/                 # Business logic & external APIs
│   ├── youtube_auth_service.dart    # Google/YouTube authentication
│   ├── subscription_service.dart    # Fetch user's YouTube subscriptions
│   ├── feed_service.dart            # RSS feed parsing
│   ├── channel_lookup_service.dart  # Channel metadata retrieval
│   └── storage_service.dart         # SQLite persistence
├── theme/                    # App theming
└── widgets/                  # Reusable UI components
```

## Getting Started

1. Ensure you have Flutter installed (SDK >=3.8.0)
2. Run `flutter pub get` to install dependencies
3. Run `flutter run` to launch the app

## Building for iOS

```bash
flutter build ios
```

Note: You'll need to configure your own Google Sign-In credentials and bundle identifier in Xcode for the app to function properly with YouTube authentication.

## Privacy

- Authentication happens directly with Google
- Only subscription organization data is synced via iCloud
- No tracking, no ads, no data sales

## License

See [LICENSE](LICENSE) file.