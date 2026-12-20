import 'package:flutter_riverpod/flutter_riverpod.dart';

enum NavTab {
  home,
  live,
  movies,
  series,
  epg,
  favorites,
  history,
  playlists,
  settings,
}

final activeTabProvider = StateProvider<NavTab>((ref) => NavTab.home);
final globalSearchProvider = StateProvider<String>((ref) => '');
final sidebarCollapsedProvider = StateProvider<bool>((ref) => false);
