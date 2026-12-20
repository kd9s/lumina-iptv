import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/playlist_profile.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';
import '../../providers/user_data_provider.dart';
import '../views/epg_guide_view.dart';
import '../views/favorites_view.dart';
import '../views/history_view.dart';
import '../views/home_view.dart';
import '../views/live_tv_view.dart';
import '../views/movies_view.dart';
import '../views/playlists_view.dart';
import '../views/series_view.dart';
import '../views/settings_view.dart';

class AdaptiveShell extends ConsumerStatefulWidget {
  const AdaptiveShell({super.key});

  @override
  ConsumerState<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends ConsumerState<AdaptiveShell>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  bool _mobileSearchOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Pull latest watch history, favorites & profiles whenever returning to the app
      ref.read(cloudSyncProvider.notifier).pullOnlyIfNewer();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildActiveView(NavTab tab) {
    switch (tab) {
      case NavTab.home:
        return const HomeView();
      case NavTab.live:
        return const LiveTvView();
      case NavTab.movies:
        return const MoviesView();
      case NavTab.series:
        return const SeriesView();
      case NavTab.epg:
        return const EpgGuideView();
      case NavTab.favorites:
        return const FavoritesView();
      case NavTab.history:
        return const HistoryView();
      case NavTab.playlists:
        return const PlaylistsView();
      case NavTab.settings:
        return const SettingsView();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final activeTab = ref.watch(activeTabProvider);
    final playlistState = ref.watch(playlistProvider);
    final settings = ref.watch(settingsProvider);
    final syncState = ref.watch(cloudSyncProvider);
    final parentalUnlocked = ref.watch(parentalUnlockedProvider);
    final collapsed = ref.watch(sidebarCollapsedProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenClass = PlatformUtils.screenClassForWidth(constraints.maxWidth);
        final isMobile = screenClass == ScreenClass.mobile;

        if (isMobile) {
          return _buildMobileScaffold(
            s: s,
            activeTab: activeTab,
            playlistState: playlistState,
            settingsLang: settings.language,
            syncState: syncState,
            parentalUnlocked: settings.parentalControl.enabled && parentalUnlocked,
          );
        }

        return _buildDesktopTabletScaffold(
          s: s,
          activeTab: activeTab,
          playlistState: playlistState,
          settingsLang: settings.language,
          syncState: syncState,
          parentalUnlocked: settings.parentalControl.enabled && parentalUnlocked,
          collapsed: collapsed || screenClass == ScreenClass.tablet,
        );
      },
    );
  }

  Widget _buildDesktopTabletScaffold({
    required AppStrings s,
    required NavTab activeTab,
    required PlaylistState playlistState,
    required String settingsLang,
    required CloudSyncState syncState,
    required bool parentalUnlocked,
    required bool collapsed,
  }) {
    final catalog = playlistState.catalog;
    final activeProfile = playlistState.activeProfile;
    final favCount = ref
        .watch(favoritesProvider)
        .where((f) => f.profileId == playlistState.activeProfileId)
        .length;
    final histCount = ref
        .watch(watchHistoryProvider)
        .where((h) => h.profileId == playlistState.activeProfileId)
        .length;

    return Scaffold(
      backgroundColor: CinemaColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Top Cinema Header Bar
            Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: const BoxDecoration(
                color: CinemaColors.surface,
                border: Border(bottom: BorderSide(color: CinemaColors.border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => ref
                        .read(sidebarCollapsedProvider.notifier)
                        .state = !ref.read(sidebarCollapsedProvider),
                    icon: const Icon(Icons.menu_rounded, size: 20),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [CinemaColors.accentHover, Color(0xFF9F1239)],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.live_tv_rounded, color: Colors.white, size: 17),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.t('app.name'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: Colors.white,
                    ),
                  ),
                  if (activeProfile != null) ...[
                    const SizedBox(width: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: CinemaColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: CinemaColors.emerald,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: Text(
                              activeProfile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (activeProfile.type != PlaylistType.m3uFile) ...[
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: playlistState.isSyncing
                                  ? null
                                  : () => ref
                                      .read(playlistProvider.notifier)
                                      .refreshActivePlaylist(),
                              child: const Icon(
                                Icons.refresh_rounded,
                                size: 15,
                                color: CinemaColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 16),
                  // Global Search Input
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: TextField(
                          controller: _searchController,
                          onChanged: (v) =>
                              ref.read(globalSearchProvider.notifier).state = v,
                          style: const TextStyle(fontSize: 12),
                          decoration: InputDecoration(
                            hintText: s.t('app.searchPlaceholder'),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 17,
                              color: CinemaColors.textMuted,
                            ),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    onPressed: () {
                                      _searchController.clear();
                                      ref.read(globalSearchProvider.notifier).state = '';
                                    },
                                    icon: const Icon(Icons.close_rounded, size: 16),
                                  )
                                : null,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (parentalUnlocked) ...[
                    TextButton.icon(
                      onPressed: () =>
                          ref.read(parentalUnlockedProvider.notifier).state = false,
                      style: TextButton.styleFrom(
                        foregroundColor: CinemaColors.gold,
                        backgroundColor: CinemaColors.gold.withValues(alpha: 0.14),
                      ),
                      icon: const Icon(Icons.lock_open_rounded, size: 16),
                      label: Text(
                        s.t('parental.lockNow'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  IconButton(
                    onPressed: syncState.isSyncing
                        ? null
                        : () {
                            if (syncState.config.isLinked) {
                              ref.read(cloudSyncProvider.notifier).syncNow();
                            } else {
                              ref.read(activeTabProvider.notifier).state =
                                  NavTab.settings;
                            }
                          },
                    tooltip: syncState.config.isLinked
                        ? s.t('sync.syncNow')
                        : s.t('sync.title'),
                    icon: syncState.isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: CinemaColors.emerald,
                            ),
                          )
                        : Icon(
                            syncState.config.isLinked
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_off_rounded,
                            size: 19,
                            color: syncState.config.isLinked
                                ? CinemaColors.emerald
                                : CinemaColors.textMuted,
                          ),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    onPressed: () => ref
                        .read(settingsProvider.notifier)
                        .setLanguage(settingsLang == 'ar' ? 'en' : 'ar'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 34),
                    ),
                    icon: const Icon(
                      Icons.language_rounded,
                      size: 16,
                      color: CinemaColors.accent,
                    ),
                    label: Text(
                      settingsLang == 'ar' ? 'EN' : 'عربي',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),

            // Body: Collapsible Navigation Sidebar + Active View
            Expanded(
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: collapsed ? 72 : 220,
                    decoration: const BoxDecoration(
                      color: CinemaColors.surface,
                      border: BorderDirectional(
                        end: BorderSide(color: CinemaColors.border),
                      ),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.all(10),
                            children: [
                              _navTile(s, NavTab.home, Icons.home_rounded, 'nav.home', activeTab, collapsed),
                              _navTile(s, NavTab.live, Icons.live_tv_rounded, 'nav.live', activeTab, collapsed, badge: catalog?.liveChannels.length),
                              _navTile(s, NavTab.movies, Icons.movie_rounded, 'nav.movies', activeTab, collapsed, badge: catalog?.movies.length),
                              _navTile(s, NavTab.series, Icons.video_library_rounded, 'nav.series', activeTab, collapsed, badge: catalog?.series.length),
                              _navTile(s, NavTab.epg, Icons.calendar_month_rounded, 'nav.epg', activeTab, collapsed),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: Divider(height: 1),
                              ),
                              _navTile(s, NavTab.favorites, Icons.favorite_rounded, 'nav.favorites', activeTab, collapsed, badge: favCount),
                              _navTile(s, NavTab.history, Icons.history_rounded, 'nav.history', activeTab, collapsed, badge: histCount),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            children: [
                              _navTile(s, NavTab.playlists, Icons.playlist_play_rounded, 'nav.playlists', activeTab, collapsed),
                              _navTile(s, NavTab.settings, Icons.settings_rounded, 'nav.settings', activeTab, collapsed),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        _buildActiveView(activeTab),
                        if (playlistState.isSyncing)
                          PositionedDirectional(
                            bottom: 16,
                            start: 16,
                            child: _SyncProgressPill(
                              label: playlistState.syncStage.isNotEmpty
                                  ? s.t('playlists.${playlistState.syncStage}')
                                  : s.t('app.loading'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navTile(
    AppStrings s,
    NavTab tab,
    IconData icon,
    String labelKey,
    NavTab activeTab,
    bool collapsed, {
    int? badge,
  }) {
    final selected = activeTab == tab;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Tooltip(
        message: collapsed ? s.t(labelKey) : '',
        child: Material(
          color: selected ? CinemaColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => ref.read(activeTabProvider.notifier).state = tab,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: collapsed ? 0 : 12,
                vertical: 10,
              ),
              child: collapsed
                  ? Center(
                      child: Icon(
                        icon,
                        size: 20,
                        color: selected ? Colors.white : CinemaColors.textSecondary,
                      ),
                    )
                  : Row(
                      children: [
                        Icon(
                          icon,
                          size: 18,
                          color: selected ? Colors.white : CinemaColors.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.t(labelKey),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : CinemaColors.textSecondary,
                            ),
                          ),
                        ),
                        if (badge != null && badge > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: selected ? Colors.black26 : Colors.white10,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              badge > 9999
                                  ? '${(badge / 1000).toStringAsFixed(1)}k'
                                  : '$badge',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: selected ? Colors.white : CinemaColors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileScaffold({
    required AppStrings s,
    required NavTab activeTab,
    required PlaylistState playlistState,
    required String settingsLang,
    required CloudSyncState syncState,
    required bool parentalUnlocked,
  }) {
    final bottomTabs = [NavTab.home, NavTab.live, NavTab.movies, NavTab.series];
    final currentIndex = bottomTabs.contains(activeTab)
        ? bottomTabs.indexOf(activeTab)
        : 4;

    return Scaffold(
      backgroundColor: CinemaColors.bg,
      appBar: AppBar(
        title: _mobileSearchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (v) => ref.read(globalSearchProvider.notifier).state = v,
                decoration: InputDecoration(
                  hintText: s.t('app.searchPlaceholder'),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  fillColor: Colors.transparent,
                ),
              )
            : Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: CinemaColors.accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.live_tv_rounded, size: 16, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Text(s.t('app.name')),
                ],
              ),
        actions: [
          IconButton(
            onPressed: () {
              setState(() => _mobileSearchOpen = !_mobileSearchOpen);
              if (!_mobileSearchOpen) {
                _searchController.clear();
                ref.read(globalSearchProvider.notifier).state = '';
              }
            },
            icon: Icon(_mobileSearchOpen ? Icons.close_rounded : Icons.search_rounded),
          ),
          if (parentalUnlocked)
            IconButton(
              onPressed: () =>
                  ref.read(parentalUnlockedProvider.notifier).state = false,
              icon: const Icon(Icons.lock_open_rounded, color: CinemaColors.gold),
            ),
          IconButton(
            onPressed: syncState.isSyncing
                ? null
                : () {
                    if (syncState.config.isLinked) {
                      ref.read(cloudSyncProvider.notifier).syncNow();
                    } else {
                      ref.read(activeTabProvider.notifier).state = NavTab.settings;
                    }
                  },
            tooltip: s.t('sync.title'),
            icon: syncState.isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CinemaColors.emerald,
                    ),
                  )
                : Icon(
                    syncState.config.isLinked
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_sync_rounded,
                    color: syncState.config.isLinked
                        ? CinemaColors.emerald
                        : CinemaColors.textSecondary,
                  ),
          ),
          TextButton(
            onPressed: () => ref
                .read(settingsProvider.notifier)
                .setLanguage(settingsLang == 'ar' ? 'en' : 'ar'),
            child: Text(
              settingsLang == 'ar' ? 'EN' : 'عربي',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            _buildActiveView(activeTab),
            if (playlistState.isSyncing)
              PositionedDirectional(
                bottom: 12,
                start: 12,
                child: _SyncProgressPill(
                  label: playlistState.syncStage.isNotEmpty
                      ? s.t('playlists.${playlistState.syncStage}')
                      : s.t('app.loading'),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (idx) {
          if (idx < 4) {
            ref.read(activeTabProvider.notifier).state = bottomTabs[idx];
          } else {
            _showMobileMoreSheet(s, activeTab);
          }
        },
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.home_rounded),
            label: s.t('nav.home'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.live_tv_rounded),
            label: s.t('nav.live'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.movie_rounded),
            label: s.t('nav.movies'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.video_library_rounded),
            label: s.t('nav.series'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.grid_view_rounded),
            label: s.t('nav.more'),
          ),
        ],
      ),
    );
  }

  void _showMobileMoreSheet(AppStrings s, NavTab activeTab) {
    final items = [
      (NavTab.epg, Icons.calendar_month_rounded, s.t('nav.epg')),
      (NavTab.favorites, Icons.favorite_rounded, s.t('nav.favorites')),
      (NavTab.history, Icons.history_rounded, s.t('nav.history')),
      (NavTab.playlists, Icons.playlist_play_rounded, s.t('nav.playlists')),
      (NavTab.settings, Icons.settings_rounded, s.t('nav.settings')),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: CinemaColors.panel,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(12),
          children: items
              .map(
                (entry) => ListTile(
                  leading: Icon(
                    entry.$2,
                    color: activeTab == entry.$1
                        ? CinemaColors.accent
                        : CinemaColors.textSecondary,
                  ),
                  title: Text(
                    entry.$3,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: activeTab == entry.$1 ? CinemaColors.accent : Colors.white,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    ref.read(activeTabProvider.notifier).state = entry.$1;
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

class _SyncProgressPill extends StatelessWidget {
  final String label;

  const _SyncProgressPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: CinemaColors.panel.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CinemaColors.accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: CinemaColors.accent,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
