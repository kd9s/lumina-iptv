import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/media_models.dart';
import '../../data/models/playlist_profile.dart';
import '../../data/services/xtream_client.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/user_data_provider.dart';
import '../player/lumina_player_screen.dart';
import '../widgets/category_sidebar.dart';
import '../widgets/media_poster_card.dart';

class MoviesView extends ConsumerStatefulWidget {
  const MoviesView({super.key});

  @override
  ConsumerState<MoviesView> createState() => _MoviesViewState();
}

class _MoviesViewState extends ConsumerState<MoviesView> {
  String _selectedCat = 'all';
  String _localSearch = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final playlistState = ref.watch(playlistProvider);
    final catalog = playlistState.catalog;
    final globalSearch = ref.watch(globalSearchProvider);
    final settings = ref.watch(settingsProvider);
    final unlocked = ref.watch(parentalUnlockedProvider);
    final favorites = ref.watch(favoritesProvider);
    final history = ref.watch(watchHistoryProvider);

    if (catalog == null) {
      return Center(
        child: Text(
          s.t('app.noResults'),
          style: const TextStyle(color: CinemaColors.textMuted),
        ),
      );
    }

    final lockedSet = (settings.parentalControl.enabled && !unlocked)
        ? settings.parentalControl.lockedCategories.toSet()
        : <String>{};

    final favIds = favorites
        .where(
          (f) => f.profileId == playlistState.activeProfileId && f.kind == MediaKind.movie,
        )
        .map((f) => f.itemId)
        .toSet();

    final histMap = {
      for (final h in history)
        if (h.profileId == playlistState.activeProfileId &&
            h.kind == PlayableKind.movie)
          h.itemId: h,
    };

    final q = (_localSearch.isNotEmpty ? _localSearch : globalSearch).trim().toLowerCase();
    final movies = catalog.movies.where((m) {
      if (lockedSet.contains(m.categoryId)) return false;
      if (_selectedCat != 'all' && m.categoryId != _selectedCat) return false;
      if (q.isNotEmpty &&
          !m.name.toLowerCase().contains(q) &&
          !m.categoryName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile =
            PlatformUtils.screenClassForWidth(constraints.maxWidth) == ScreenClass.mobile;
        final gridWidth = isMobile ? constraints.maxWidth : constraints.maxWidth - 235;
        final cols = PlatformUtils.posterGridColumns(gridWidth);

        final body = Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: CinemaColors.surface,
                border: Border(bottom: BorderSide(color: CinemaColors.border)),
              ),
              child: Row(
                children: [
                  Text(
                    s.t('movies.title'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      s.t('app.moviesCount', {'count': movies.length}),
                      style: const TextStyle(
                        fontSize: 11,
                        color: CinemaColors.textSecondary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!isMobile)
                    SizedBox(
                      width: 220,
                      child: TextField(
                        onChanged: (v) => setState(() => _localSearch = v),
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          hintText: s.t('app.searchPlaceholder'),
                          prefixIcon: const Icon(Icons.search_rounded, size: 16),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (isMobile)
              CategorySidebar(
                categories: catalog.movieCategories,
                totalCount: catalog.movies.length,
                selectedCategoryId: _selectedCat,
                onSelectCategory: (id) => setState(() => _selectedCat = id),
                isMobileStrip: true,
              ),
            Expanded(
              child: movies.isEmpty
                  ? Center(
                      child: Text(
                        s.t('app.noResults'),
                        style: const TextStyle(color: CinemaColors.textMuted),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(14),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.64,
                      ),
                      itemCount: movies.length,
                      itemBuilder: (context, index) {
                        final movie = movies[index];
                        final hist = histMap[movie.id];
                        return MediaPosterCard(
                          title: movie.name,
                          subtitle: movie.year != null
                              ? '${movie.year} · ${movie.categoryName}'
                              : movie.categoryName,
                          imageUrl: movie.poster,
                          rating: movie.rating,
                          progress: hist?.progressRatio ?? 0,
                          isFavorite: favIds.contains(movie.id),
                          fallbackIcon: Icons.movie_rounded,
                          onToggleFavorite: () => ref
                              .read(favoritesProvider.notifier)
                              .toggle(MediaKind.movie, movie.id),
                          onTap: () => _openMovieDetails(
                            context,
                            movie,
                            hist?.currentSeconds ?? 0,
                            favIds.contains(movie.id),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );

        if (isMobile) return body;
        return Row(
          children: [
            CategorySidebar(
              categories: catalog.movieCategories,
              totalCount: catalog.movies.length,
              selectedCategoryId: _selectedCat,
              onSelectCategory: (id) => setState(() => _selectedCat = id),
            ),
            Expanded(child: body),
          ],
        );
      },
    );
  }

  void _openMovieDetails(
    BuildContext context,
    MovieItem movie,
    int resumeSeconds,
    bool isFav,
  ) {
    showDialog<void>(
      context: context,
      builder: (_) => _MovieDetailDialog(
        movie: movie,
        resumeSeconds: resumeSeconds,
        initialFavorite: isFav,
      ),
    );
  }
}

class _MovieDetailDialog extends ConsumerStatefulWidget {
  final MovieItem movie;
  final int resumeSeconds;
  final bool initialFavorite;

  const _MovieDetailDialog({
    required this.movie,
    required this.resumeSeconds,
    required this.initialFavorite,
  });

  @override
  ConsumerState<_MovieDetailDialog> createState() => _MovieDetailDialogState();
}

class _MovieDetailDialogState extends ConsumerState<_MovieDetailDialog> {
  late MovieItem _movie;
  late bool _isFav;

  @override
  void initState() {
    super.initState();
    _movie = widget.movie;
    _isFav = widget.initialFavorite;
    _loadExtraInfo();
  }

  Future<void> _loadExtraInfo() async {
    final profile = ref.read(playlistProvider).activeProfile;
    if (profile == null ||
        profile.type != PlaylistType.xtream ||
        _movie.streamId == null) {
      return;
    }
    try {
      final extra = await XtreamClient.fetchVodInfo(
        profile,
        _movie.streamId!,
        ref.read(settingsProvider).userAgent,
      );
      if (mounted && extra.isNotEmpty) {
        setState(() => _movie = _movie.mergeExtra(extra));
      }
    } catch (_) {}
  }

  void _play(int startSec) {
    Navigator.of(context).pop();
    LuminaPlayerScreen.open(
      context,
      media: PlayableMedia(
        id: _movie.id,
        kind: PlayableKind.movie,
        title: _movie.name,
        subtitle: _movie.categoryName,
        poster: _movie.poster,
        url: _movie.url,
        categoryName: _movie.categoryName,
        resumeSeconds: startSec,
        userAgent: _movie.userAgent,
        referer: _movie.referer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 620),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 200,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if ((_movie.backdrop ?? _movie.poster) != null)
                      Image.network(
                        (_movie.backdrop ?? _movie.poster)!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(color: CinemaColors.surface),
                      )
                    else
                      Container(color: CinemaColors.surface),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, CinemaColors.panel],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 10,
                      end: 10,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _movie.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (_movie.rating != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 15,
                                color: CinemaColors.gold,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _movie.rating!,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: CinemaColors.gold,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        if (_movie.year != null)
                          Text(
                            _movie.year!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: CinemaColors.textSecondary,
                            ),
                          ),
                        if (_movie.duration != null)
                          Text(
                            _movie.duration!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: CinemaColors.textSecondary,
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _movie.genre ?? _movie.categoryName,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (widget.resumeSeconds > 15)
                          ElevatedButton.icon(
                            onPressed: () => _play(widget.resumeSeconds),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(
                              s.t('movies.resumeMovie', {
                                'time': formatDurationSeconds(widget.resumeSeconds),
                              }),
                            ),
                          ),
                        ElevatedButton.icon(
                          onPressed: () => _play(0),
                          style: widget.resumeSeconds > 15
                              ? ElevatedButton.styleFrom(
                                  backgroundColor: CinemaColors.elevated,
                                )
                              : null,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(s.t('movies.playMovie')),
                        ),
                        IconButton(
                          onPressed: () {
                            ref
                                .read(favoritesProvider.notifier)
                                .toggle(MediaKind.movie, _movie.id);
                            setState(() => _isFav = !_isFav);
                          },
                          style: IconButton.styleFrom(
                            backgroundColor: _isFav
                                ? CinemaColors.accent.withValues(alpha: 0.2)
                                : Colors.white10,
                          ),
                          icon: Icon(
                            _isFav
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: _isFav ? CinemaColors.accent : Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      (_movie.plot != null && _movie.plot!.isNotEmpty)
                          ? _movie.plot!
                          : s.t('movies.noPlot'),
                      style: const TextStyle(
                        fontSize: 13,
                        color: CinemaColors.textSecondary,
                        height: 1.6,
                      ),
                    ),
                    if (_movie.director != null && _movie.director!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        '${s.t('movies.director')}: ${_movie.director}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                    if (_movie.cast != null && _movie.cast!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${s.t('movies.cast')}: ${_movie.cast}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: CinemaColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
