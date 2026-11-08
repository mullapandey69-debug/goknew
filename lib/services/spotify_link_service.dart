import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Name of the playlist that Spotify link imports are collected in.
const spotifyImportsPlaylistName = 'Spotify Imports';

/// The kinds of Spotify links that can be imported.
enum SpotifyLinkType { track, playlist }

/// A validated reference to a public Spotify track or playlist.
class SpotifyLink {
  const SpotifyLink(this.type, this.id);

  final SpotifyLinkType type;
  final String id;

  /// The canonical public URL, which is what Spotify's oEmbed endpoint expects.
  Uri get canonicalUri => Uri.https('open.spotify.com', '/${type.name}/$id');
}

/// Reasons why pasted text could not be turned into a [SpotifyLink].
enum SpotifyLinkError {
  empty,
  notSpotify,
  shortLink,
  unsupportedType,
  invalidId,
}

/// Either a parsed [link] or the [error] explaining why parsing failed.
class SpotifyLinkParseResult {
  const SpotifyLinkParseResult.success(SpotifyLink this.link) : error = null;
  const SpotifyLinkParseResult.failure(SpotifyLinkError this.error)
    : link = null;

  final SpotifyLink? link;
  final SpotifyLinkError? error;
}

final _spotifyIdPattern = RegExp(r'^[A-Za-z0-9]{22}$');
final _spotifyUriPattern = RegExp(
  r'^spotify:(?:user:[^:]+:)?([a-z]+):([A-Za-z0-9]+)$',
);

const _spotifyHosts = {'open.spotify.com', 'play.spotify.com'};
const _spotifyShortLinkHosts = {'spotify.link', 'spotify.app.link'};

/// Extracts the type and ID from a pasted Spotify URL or `spotify:` URI.
///
/// Only the text is inspected. Nothing is requested from the network, and
/// short links are rejected instead of being followed.
SpotifyLinkParseResult parseSpotifyLink(String input) {
  final text = input.trim();
  if (text.isEmpty) {
    return const SpotifyLinkParseResult.failure(SpotifyLinkError.empty);
  }

  final uriMatch = _spotifyUriPattern.firstMatch(text);
  if (uriMatch != null) {
    return _buildLink(uriMatch.group(1)!, uriMatch.group(2)!);
  }

  final hasScheme = text.contains('://');
  final uri = Uri.tryParse(hasScheme ? text : 'https://$text');
  final host = uri?.host.toLowerCase() ?? '';
  if (uri == null || host.isEmpty || text.contains(RegExp(r'\s'))) {
    return const SpotifyLinkParseResult.failure(SpotifyLinkError.notSpotify);
  }
  if (_spotifyShortLinkHosts.contains(host)) {
    return const SpotifyLinkParseResult.failure(SpotifyLinkError.shortLink);
  }
  if (!_spotifyHosts.contains(host)) {
    return const SpotifyLinkParseResult.failure(SpotifyLinkError.notSpotify);
  }

  // Drop the optional locale prefix ("intl-de") and the "embed" marker so
  // that "/intl-de/track/<id>" and "/embed/track/<id>" are read like
  // "/track/<id>". Legacy "/user/<name>/playlist/<id>" links are handled too.
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  while (segments.isNotEmpty &&
      (segments.first == 'embed' || segments.first.startsWith('intl-'))) {
    segments.removeAt(0);
  }
  if (segments.length >= 2 && segments.first == 'user') {
    segments.removeRange(0, 2);
  }
  if (segments.length < 2) {
    return const SpotifyLinkParseResult.failure(
      SpotifyLinkError.unsupportedType,
    );
  }
  return _buildLink(segments[0], segments[1]);
}

SpotifyLinkParseResult _buildLink(String type, String id) {
  final linkType = switch (type) {
    'track' => SpotifyLinkType.track,
    'playlist' => SpotifyLinkType.playlist,
    _ => null,
  };
  if (linkType == null) {
    return const SpotifyLinkParseResult.failure(
      SpotifyLinkError.unsupportedType,
    );
  }
  if (!_spotifyIdPattern.hasMatch(id)) {
    return const SpotifyLinkParseResult.failure(SpotifyLinkError.invalidId);
  }
  return SpotifyLinkParseResult.success(SpotifyLink(linkType, id));
}

/// Public details Spotify exposes for a link without any login.
class SpotifyLinkInfo {
  const SpotifyLinkInfo({required this.title, this.thumbnailUrl});

  /// The track name or the playlist name.
  final String title;
  final String? thumbnailUrl;
}

enum SpotifyLinkFailure { notFound, network, unavailable }

class SpotifyLinkException implements Exception {
  const SpotifyLinkException(this.failure);

  final SpotifyLinkFailure failure;

  @override
  String toString() => 'SpotifyLinkException(${failure.name})';
}

/// Reads the public title and cover of [link] from Spotify's oEmbed endpoint.
///
/// oEmbed is Spotify's documented, login-free embed API. It returns only the
/// title and cover image: no artist, and no track list for playlists.
Future<SpotifyLinkInfo> fetchSpotifyLinkInfo(
  SpotifyLink link, {
  http.Client? client,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient
        .get(
          Uri.https('open.spotify.com', '/oembed', {
            'url': link.canonicalUri.toString(),
          }),
        )
        .timeout(timeout);

    if (response.statusCode == 404) {
      throw const SpotifyLinkException(SpotifyLinkFailure.notFound);
    }
    if (response.statusCode != 200) {
      throw const SpotifyLinkException(SpotifyLinkFailure.unavailable);
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final title = decoded is Map ? decoded['title'] : null;
    if (title is! String || title.trim().isEmpty) {
      throw const SpotifyLinkException(SpotifyLinkFailure.unavailable);
    }
    final thumbnail = decoded['thumbnail_url'];
    return SpotifyLinkInfo(
      title: title.trim(),
      thumbnailUrl: thumbnail is String && thumbnail.startsWith('https://')
          ? thumbnail
          : null,
    );
  } on SpotifyLinkException {
    rethrow;
  } on TimeoutException {
    throw const SpotifyLinkException(SpotifyLinkFailure.network);
  } on FormatException {
    throw const SpotifyLinkException(SpotifyLinkFailure.unavailable);
  } on Exception {
    // Connection problems surface as ClientException or SocketException
    // depending on the platform.
    throw const SpotifyLinkException(SpotifyLinkFailure.network);
  } finally {
    if (client == null) httpClient.close();
  }
}

String _normalizeForComparison(Object? value) => value
    .toString()
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

/// Whether [candidate] is already in [existing].
///
/// Songs match on the same video ID, or on the same title and artist, since the
/// same recording is often uploaded under several video IDs.
bool isDuplicateSong(Map candidate, Iterable<dynamic> existing) {
  final candidateId = candidate['ytid']?.toString() ?? '';
  final candidateTitle = _normalizeForComparison(candidate['title'] ?? '');
  final candidateArtist = _normalizeForComparison(candidate['artist'] ?? '');

  for (final song in existing) {
    if (song is! Map) continue;
    if (candidateId.isNotEmpty && song['ytid']?.toString() == candidateId) {
      return true;
    }
    if (candidateTitle.isEmpty || candidateArtist.isEmpty) continue;
    if (_normalizeForComparison(song['title'] ?? '') == candidateTitle &&
        _normalizeForComparison(song['artist'] ?? '') == candidateArtist) {
      return true;
    }
  }
  return false;
}
