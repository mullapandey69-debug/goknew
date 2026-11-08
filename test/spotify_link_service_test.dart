import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musify/services/spotify_link_service.dart';

const _trackId = '4cOdK2wGLETKBW3PvgPWqT';
const _playlistId = '37i9dQZF1DXcBWIGoYBM5M';

SpotifyLink _expectLink(String input) {
  final result = parseSpotifyLink(input);
  expect(result.error, isNull, reason: input);
  return result.link!;
}

void main() {
  group('parseSpotifyLink', () {
    test('reads a track URL and ignores tracking parameters', () {
      final link = _expectLink(
        'https://open.spotify.com/track/$_trackId?si=abc123',
      );
      expect(link.type, SpotifyLinkType.track);
      expect(link.id, _trackId);
    });

    test('reads a playlist URL', () {
      final link = _expectLink('https://open.spotify.com/playlist/$_playlistId');
      expect(link.type, SpotifyLinkType.playlist);
      expect(link.id, _playlistId);
    });

    test('accepts surrounding whitespace and a missing scheme', () {
      final link = _expectLink('  open.spotify.com/track/$_trackId \n');
      expect(link.type, SpotifyLinkType.track);
      expect(link.id, _trackId);
    });

    test('accepts locale prefixes and embed links', () {
      expect(
        _expectLink('https://open.spotify.com/intl-de/track/$_trackId').id,
        _trackId,
      );
      expect(
        _expectLink('https://open.spotify.com/embed/playlist/$_playlistId').id,
        _playlistId,
      );
    });

    test('accepts legacy user playlist links', () {
      final link = _expectLink(
        'https://open.spotify.com/user/someone/playlist/$_playlistId',
      );
      expect(link.type, SpotifyLinkType.playlist);
      expect(link.id, _playlistId);
    });

    test('accepts spotify: URIs', () {
      expect(_expectLink('spotify:track:$_trackId').type, SpotifyLinkType.track);
      expect(
        _expectLink('spotify:user:someone:playlist:$_playlistId').type,
        SpotifyLinkType.playlist,
      );
    });

    test('builds the canonical URL', () {
      expect(
        _expectLink('spotify:track:$_trackId').canonicalUri.toString(),
        'https://open.spotify.com/track/$_trackId',
      );
    });

    test('rejects empty input', () {
      expect(parseSpotifyLink('   ').error, SpotifyLinkError.empty);
    });

    test('rejects links that are not Spotify', () {
      expect(
        parseSpotifyLink('https://example.com/track/$_trackId').error,
        SpotifyLinkError.notSpotify,
      );
      expect(parseSpotifyLink('hello world').error, SpotifyLinkError.notSpotify);
      expect(
        parseSpotifyLink('https://open.spotify.com.evil.test/track/$_trackId')
            .error,
        SpotifyLinkError.notSpotify,
      );
    });

    test('rejects short links without following them', () {
      expect(
        parseSpotifyLink('https://spotify.link/AbCdEf').error,
        SpotifyLinkError.shortLink,
      );
    });

    test('rejects unsupported Spotify content', () {
      expect(
        parseSpotifyLink('https://open.spotify.com/album/$_trackId').error,
        SpotifyLinkError.unsupportedType,
      );
      expect(
        parseSpotifyLink('https://open.spotify.com/').error,
        SpotifyLinkError.unsupportedType,
      );
    });

    test('rejects malformed IDs', () {
      expect(
        parseSpotifyLink('https://open.spotify.com/track/short').error,
        SpotifyLinkError.invalidId,
      );
      expect(
        parseSpotifyLink('spotify:track:short').error,
        SpotifyLinkError.invalidId,
      );
    });
  });

  group('fetchSpotifyLinkInfo', () {
    const trackLink = SpotifyLink(SpotifyLinkType.track, _trackId);

    http.Response jsonResponse(Object body, [int status = 200]) =>
        http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );

    test('requests the oEmbed endpoint with the canonical URL', () async {
      Uri? requested;
      final client = MockClient((request) async {
        requested = request.url;
        return jsonResponse({'title': 'Song'});
      });

      await fetchSpotifyLinkInfo(trackLink, client: client);

      expect(requested?.host, 'open.spotify.com');
      expect(requested?.path, '/oembed');
      expect(
        requested?.queryParameters['url'],
        'https://open.spotify.com/track/$_trackId',
      );
    });

    test('returns the title and https thumbnail', () async {
      final client = MockClient(
        (_) async => jsonResponse({
          'title': '  Héllo – Wörld  ',
          'thumbnail_url': 'https://image-cdn.example/cover.jpg',
        }),
      );

      final info = await fetchSpotifyLinkInfo(trackLink, client: client);

      expect(info.title, 'Héllo – Wörld');
      expect(info.thumbnailUrl, 'https://image-cdn.example/cover.jpg');
    });

    test('drops a thumbnail that is not https', () async {
      final client = MockClient(
        (_) async => jsonResponse({
          'title': 'Song',
          'thumbnail_url': 'http://insecure.example/cover.jpg',
        }),
      );

      final info = await fetchSpotifyLinkInfo(trackLink, client: client);

      expect(info.thumbnailUrl, isNull);
    });

    Future<SpotifyLinkFailure> failureOf(http.Client client) async {
      try {
        await fetchSpotifyLinkInfo(trackLink, client: client);
      } on SpotifyLinkException catch (e) {
        return e.failure;
      }
      fail('Expected a SpotifyLinkException');
    }

    test('reports a missing or private item as not found', () async {
      final client = MockClient((_) async => http.Response('Not found', 404));
      expect(await failureOf(client), SpotifyLinkFailure.notFound);
    });

    test('reports other HTTP errors as unavailable', () async {
      final client = MockClient((_) async => http.Response('Oops', 500));
      expect(await failureOf(client), SpotifyLinkFailure.unavailable);
    });

    test('reports unreadable or incomplete bodies as unavailable', () async {
      expect(
        await failureOf(MockClient((_) async => http.Response('<html>', 200))),
        SpotifyLinkFailure.unavailable,
      );
      expect(
        await failureOf(MockClient((_) async => jsonResponse({'title': ' '}))),
        SpotifyLinkFailure.unavailable,
      );
      expect(
        await failureOf(MockClient((_) async => jsonResponse(['nope']))),
        SpotifyLinkFailure.unavailable,
      );
    });

    test('reports connection problems as network errors', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('offline'),
      );
      expect(await failureOf(client), SpotifyLinkFailure.network);
    });

    test('reports a timeout as a network error', () async {
      final client = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return jsonResponse({'title': 'Song'});
      });

      try {
        await fetchSpotifyLinkInfo(
          trackLink,
          client: client,
          timeout: const Duration(milliseconds: 20),
        );
        fail('Expected a SpotifyLinkException');
      } on SpotifyLinkException catch (e) {
        expect(e.failure, SpotifyLinkFailure.network);
      }
    });
  });

  group('isDuplicateSong', () {
    final existing = [
      {'ytid': 'abc', 'title': 'Blinding Lights', 'artist': 'The Weeknd'},
    ];

    test('matches the same video ID', () {
      expect(
        isDuplicateSong({'ytid': 'abc', 'title': 'Other'}, existing),
        isTrue,
      );
    });

    test('matches the same title and artist under another video ID', () {
      expect(
        isDuplicateSong({
          'ytid': 'zzz',
          'title': 'blinding  lights!',
          'artist': 'THE WEEKND',
        }, existing),
        isTrue,
      );
    });

    test('does not match a different song', () {
      expect(
        isDuplicateSong({
          'ytid': 'zzz',
          'title': 'Save Your Tears',
          'artist': 'The Weeknd',
        }, existing),
        isFalse,
      );
    });

    test('does not treat songs without an artist as title matches', () {
      expect(
        isDuplicateSong({'ytid': 'zzz', 'title': 'Blinding Lights'}, existing),
        isFalse,
      );
    });

    test('handles an empty playlist', () {
      expect(isDuplicateSong({'ytid': 'abc', 'title': 'X'}, const []), isFalse);
    });
  });
}
