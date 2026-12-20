import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../data/models/media_models.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/user_data_provider.dart';
import '../player/lumina_player_screen.dart';

class FavoritesView extends ConsumerStatefulWidget {
  const FavoritesView({super.key});

  @override
  ConsumerState<FavoritesView> createState() => _FavoritesViewState();
}

class _FavoritesViewState extends ConsumerState<FavoritesView> {
  MediaKind? _filter;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final playlistState = ref.watch(playlistProvider);
    final catalog = playlistState.catalog;
    final profileFavs = ref
        .watch(favoritesProvider)
        .where((f) => f.profileId == playlistState.activeProfileId)
        .toList();

    final liveIds = profileFavs
        .where((f) => f.kind == MediaKind.live)
        .map((f) => f.itemId)
        .toSet();
    final movieIds = profileFavs
        .where((f) => f.kind == MediaKind.movie)
        .map((f) => f.itemId)
        .toSet();
    final seriesIds = profileFavs
        .where((f) => f.kind == MediaKind.series)
        .map((f) => f.itemId)
        .toSet();

    final favLive =
        (catalog?.liveChannels ?? []).where((c) => liveIds.contains(c.id)).toList();
    final favMovies =
        (catalog?.movies ?? []).where((m) => movieIds.contains(m.id)).toList();
    final favSeries =
        (catalog?.series ?? []).where((sr) => seriesIds.contains(sr.id)).toList();

    final total = favLive.length + favMovies.length + favSeries.length;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              s.t('favorites.title'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Wrap(
              spacing: 6,
              children: [
                (null, s.t('app.allCategories')),
                (MediaKind.live, s.t('nav.live')),
                (MediaKind.movie, s.t('nav.movies')),
                (MediaKind.series, s.t('nav.series')),
              ].map((entry) {
                return ChoiceChip(
                  selected: _filter == entry.$1,
                  selectedColor: CinemaColors.accent,
                  label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                  onSelected: (_) => setState(() => _filter = entry.$1),
                );
              }).toList(),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (total == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 64),
            child: Column(
              children: [
                const Icon(
                  Icons.favorite_border_rounded,
                  size: 48,
                  color: CinemaColors.textMuted,
                ),
                const SizedBox(height: 12),
                Text(
                  s.t('favorites.empty'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  s.t('favorites.emptyHint'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CinemaColors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else ...[
          if ((_filter == null || _filter == MediaKind.live) && favLive.isNotEmpty) ...[
            Text(
              '${s.t('nav.live')} (${favLive.length})',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 10),
            ...favLive.map(
              (ch) => Card(
                color: CinemaColors.card,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.live_tv_rounded, color: CinemaColors.accent),
                  title: Text(ch.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(ch.categoryName),
                  trailing: IconButton(
                    icon: const Icon(Icons.favorite_rounded, color: CinemaColors.accent),
                    onPressed: () => ref
                        .read(favoritesProvider.notifier)
                        .toggle(MediaKind.live, ch.id),
                  ),
                  onTap: () => LuminaPlayerScreen.open(
                    context,
                    media: PlayableMedia.fromLiveChannel(ch),
                    liveChannelContext: favLive,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if ((_filter == null || _filter == MediaKind.movie) && favMovies.isNotEmpty) ...[
            Text(
              '${s.t('nav.movies')} (${favMovies.length})',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 10),
            ...favMovies.map(
              (m) => Card(
                color: CinemaColors.card,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.movie_rounded, color: CinemaColors.gold),
                  title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(m.categoryName),
                  trailing: IconButton(
                    icon: const Icon(Icons.favorite_rounded, color: CinemaColors.accent),
                    onPressed: () => ref
                        .read(favoritesProvider.notifier)
                        .toggle(MediaKind.movie, m.id),
                  ),
                  onTap: () => LuminaPlayerScreen.open(
                    context,
                    media: PlayableMedia(
                      id: m.id,
                      kind: PlayableKind.movie,
                      title: m.name,
                      subtitle: m.categoryName,
                      poster: m.poster,
                      url: m.url,
                      categoryName: m.categoryName,
                      userAgent: m.userAgent,
                      referer: m.referer,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if ((_filter == null || _filter == MediaKind.series) && favSeries.isNotEmpty) ...[
            Text(
              '${s.t('nav.series')} (${favSeries.length})',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 10),
            ...favSeries.map(
              (sr) => Card(
                color: CinemaColors.card,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.video_library_rounded, color: CinemaColors.sky),
                  title: Text(sr.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(sr.categoryName),
                  trailing: IconButton(
                    icon: const Icon(Icons.favorite_rounded, color: CinemaColors.accent),
                    onPressed: () => ref
                        .read(favoritesProvider.notifier)
                        .toggle(MediaKind.series, sr.id),
                  ),
                  onTap: () =>
                      ref.read(activeTabProvider.notifier).state = NavTab.series,
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
