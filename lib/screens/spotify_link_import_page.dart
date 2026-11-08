import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/services/common_services.dart' show fetchSongsList;
import 'package:musify/services/playlists_manager.dart';
import 'package:musify/services/spotify_link_service.dart';
import 'package:musify/utilities/app_utils.dart';
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/widgets/mini_player.dart';
import 'package:musify/widgets/song_bar.dart';

enum _ImportStatus { idle, loading, playlistUnsupported, track, error }

/// Imports a public Spotify track or playlist link.
///
/// Spotify only shares a link's title and cover without a login, so a track is
/// matched against the Bytes Music catalogue for the user to confirm, and a
/// playlist is explained honestly and handed over to the CSV importer.
class SpotifyLinkImportPage extends StatefulWidget {
  const SpotifyLinkImportPage({super.key});

  @override
  State<SpotifyLinkImportPage> createState() => _SpotifyLinkImportPageState();
}

class _SpotifyLinkImportPageState extends State<SpotifyLinkImportPage> {
  static const _maxMatches = 5;

  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  _ImportStatus _status = _ImportStatus.idle;
  String? _inputError;
  String? _errorMessage;
  SpotifyLinkInfo? _info;
  List<Map> _matches = [];
  bool _isSearching = false;

  /// Incremented for every import so slow, outdated responses are ignored.
  int _requestId = 0;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _parseErrorMessage(SpotifyLinkError error) {
    final l10n = context.l10n!;
    return switch (error) {
      SpotifyLinkError.empty => l10n.spotifyLinkEmpty,
      SpotifyLinkError.notSpotify => l10n.spotifyLinkNotSpotify,
      SpotifyLinkError.shortLink => l10n.spotifyLinkShortLink,
      SpotifyLinkError.unsupportedType => l10n.spotifyLinkUnsupported,
      SpotifyLinkError.invalidId => l10n.spotifyLinkInvalidId,
    };
  }

  String _failureMessage(SpotifyLinkFailure failure) {
    final l10n = context.l10n!;
    return switch (failure) {
      SpotifyLinkFailure.notFound => l10n.spotifyLinkNotFound,
      SpotifyLinkFailure.network => l10n.spotifyLinkNetworkError,
      SpotifyLinkFailure.unavailable => l10n.spotifyLinkUnavailable,
    };
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty || !mounted) return;
    _controller.text = text;
    setState(() => _inputError = null);
  }

  Future<void> _import() async {
    if (_status == _ImportStatus.loading) return;
    _focusNode.unfocus();

    final parsed = parseSpotifyLink(_controller.text);
    final link = parsed.link;
    if (link == null) {
      setState(() {
        _requestId++;
        _status = _ImportStatus.idle;
        _info = null;
        _matches = [];
        _inputError = _parseErrorMessage(parsed.error!);
      });
      return;
    }

    final requestId = ++_requestId;
    setState(() {
      _status = _ImportStatus.loading;
      _inputError = null;
      _errorMessage = null;
      _info = null;
      _matches = [];
      _isSearching = false;
    });

    final SpotifyLinkInfo info;
    try {
      info = await fetchSpotifyLinkInfo(link);
    } on SpotifyLinkException catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _status = _ImportStatus.error;
        _errorMessage = _failureMessage(e.failure);
      });
      return;
    }
    if (!mounted || requestId != _requestId) return;

    if (link.type == SpotifyLinkType.playlist) {
      setState(() {
        _status = _ImportStatus.playlistUnsupported;
        _info = info;
      });
      return;
    }

    setState(() {
      _status = _ImportStatus.track;
      _info = info;
      _isSearching = true;
    });
    final results = await fetchSongsList(info.title);
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _matches = results.whereType<Map>().take(_maxMatches).toList();
      _isSearching = false;
    });
  }

  Map? _findImportsPlaylist() {
    for (final playlist in getUserCustomPlaylists()) {
      if (playlist['title'] == spotifyImportsPlaylistName) return playlist;
    }
    return null;
  }

  void _addToSpotifyImports(Map song) {
    final l10n = context.l10n!;
    final existingPlaylist = _findImportsPlaylist();
    final existingSongs = (existingPlaylist?['list'] as List?) ?? const [];

    if (existingPlaylist != null && isDuplicateSong(song, existingSongs)) {
      showToast(context, l10n.spotifyImportsAlready);
      return;
    }

    final String playlistId;
    if (existingPlaylist != null) {
      playlistId = existingPlaylist['ytid'] as String;
    } else {
      final (_, createdId) = createCustomPlaylist(
        spotifyImportsPlaylistName,
        null,
        context,
      );
      playlistId = createdId;
    }

    final result = addSongInCustomPlaylist(context, playlistId, song);
    showToast(
      context,
      result == l10n.songAdded ? l10n.spotifyImportsAdded : result,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.spotifyLinkImport)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.spotifyLinkIntro,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                _buildInput(context),
                const SizedBox(height: 16),
                _buildImportButton(context),
                const SizedBox(height: 20),
                _buildResult(context),
                const SizedBox(height: MiniPlayer.playerHeight + 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInput(BuildContext context) {
    final l10n = context.l10n!;
    final colorScheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        return TextField(
          controller: _controller,
          focusNode: _focusNode,
          enabled: _status != _ImportStatus.loading,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          onChanged: (_) {
            if (_inputError != null) setState(() => _inputError = null);
          },
          onSubmitted: (_) => _import(),
          decoration: InputDecoration(
            hintText: l10n.spotifyLinkHint,
            errorText: _inputError,
            errorMaxLines: 3,
            filled: true,
            fillColor: colorScheme.surfaceContainerHigh,
            prefixIcon: const Icon(FluentIcons.link_20_regular),
            suffixIcon: value.text.isEmpty
                ? TextButton(
                    onPressed: _pasteFromClipboard,
                    child: Text(l10n.spotifyLinkPaste),
                  )
                : IconButton(
                    icon: const Icon(FluentIcons.dismiss_24_regular),
                    onPressed: () {
                      _controller.clear();
                      setState(() => _inputError = null);
                    },
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        );
      },
    );
  }

  Widget _buildImportButton(BuildContext context) {
    final l10n = context.l10n!;
    final isLoading = _status == _ImportStatus.loading;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        final isTrack =
            parseSpotifyLink(value.text).link?.type == SpotifyLinkType.track;
        return FilledButton.icon(
          onPressed: isLoading ? null : _import,
          icon: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(FluentIcons.arrow_upload_24_regular),
          label: Text(
            isLoading
                ? l10n.spotifyLinkLoading
                : isTrack
                ? l10n.spotifyLinkImportTrack
                : l10n.importPlaylist,
          ),
        );
      },
    );
  }

  Widget _buildResult(BuildContext context) {
    return switch (_status) {
      _ImportStatus.idle || _ImportStatus.loading => const SizedBox.shrink(),
      _ImportStatus.error => _buildErrorCard(context),
      _ImportStatus.playlistUnsupported => _buildPlaylistCard(context),
      _ImportStatus.track => _buildTrackResult(context),
    };
  }

  Widget _buildCard(BuildContext context, {required Widget child}) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }

  Widget _buildErrorCard(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _buildCard(
      context,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(FluentIcons.error_circle_24_regular, color: colorScheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_errorMessage ?? context.l10n!.error),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _import,
                  child: Text(context.l10n!.spotifyLinkTryAgain),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkHeader(
    BuildContext context, {
    required String label,
    required IconData fallbackIcon,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final info = _info!;
    final thumbnail = info.thumbnailUrl;
    final placeholder = ColoredBox(
      color: colorScheme.secondaryContainer,
      child: Icon(fallbackIcon, color: colorScheme.onSecondaryContainer),
    );
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 64,
            height: 64,
            child: thumbnail == null
                ? placeholder
                : CachedNetworkImage(
                    imageUrl: thumbnail,
                    fit: BoxFit.cover,
                    errorWidget: (context, url, error) => placeholder,
                  ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                info.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlaylistCard(BuildContext context) {
    final l10n = context.l10n!;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return _buildCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildLinkHeader(
            context,
            label: l10n.spotifyPlaylistSource,
            fallbackIcon: FluentIcons.music_note_2_24_regular,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                FluentIcons.info_20_regular,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.spotifyPlaylistLimitedTitle,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.spotifyPlaylistLimitedBody,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: () => context.push(
              '/settings/import-spotify-playlist',
              extra: _info?.title,
            ),
            icon: const Icon(FluentIcons.document_add_24_regular),
            label: Text(l10n.spotifyImportWithCsv),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackResult(BuildContext context) {
    final l10n = context.l10n!;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          child: _buildLinkHeader(
            context,
            label: l10n.spotifyTrackSource,
            fallbackIcon: FluentIcons.music_note_2_24_regular,
          ),
        ),
        const SizedBox(height: 20),
        Text(l10n.spotifyTrackMatches, style: textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          l10n.spotifyTrackMatchHint,
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (_isSearching)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_matches.isEmpty)
          _buildCard(
            context,
            child: Text(l10n.spotifyTrackNoMatch(_info!.title)),
          )
        else
          for (var index = 0; index < _matches.length; index++)
            SongBar(
              _matches[index],
              true,
              key: ValueKey('spotify_link_match_${_matches[index]['ytid']}'),
              showMusicDuration: true,
              borderRadius: getItemBorderRadius(index, _matches.length),
              onAdd: () => _addToSpotifyImports(_matches[index]),
            ),
      ],
    );
  }
}
