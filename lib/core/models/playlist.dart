import 'track.dart';

class Playlist {
  final String id;
  final String name;
  final String? description;
  final String? coverUrl;
  final String ownerName;
  final int trackCount;
  final List<Track> tracks;

  Playlist({
    required this.id,
    required this.name,
    this.description,
    this.coverUrl,
    required this.ownerName,
    required this.trackCount,
    required this.tracks,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) {
    return Playlist(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      coverUrl: json['coverUrl'] as String?,
      ownerName: json['ownerName'] as String,
      trackCount: json['trackCount'] as int? ?? 0,
      tracks: (json['tracks'] as List<dynamic>?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ?? [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'coverUrl': coverUrl,
      'ownerName': ownerName,
      'trackCount': trackCount,
      'tracks': tracks.map((e) => e.toJson()).toList(),
    };
  }
}

