import 'package:flutter/foundation.dart';

@immutable
class Profile {
  const Profile({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.about = '',
    this.lastSeen,
  });

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      avatarUrl: json['avatar_url'] as String?,
      about: (json['about'] as String?) ?? '',
      lastSeen: DateTime.tryParse(
        (json['last_seen'] as String?) ?? '',
      )?.toLocal(),
    );
  }

  final String id;
  final String name;
  final String? avatarUrl;
  final String about;
  final DateTime? lastSeen;

  /// Name to show in the UI; never empty.
  String get displayName => name.trim().isEmpty ? 'Unknown' : name.trim();

  Profile copyWith({String? name, String? avatarUrl, String? about}) {
    return Profile(
      id: id,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      about: about ?? this.about,
      lastSeen: lastSeen,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Profile &&
      other.id == id &&
      other.name == name &&
      other.avatarUrl == avatarUrl &&
      other.about == about &&
      other.lastSeen == lastSeen;

  @override
  int get hashCode => Object.hash(id, name, avatarUrl, about, lastSeen);
}
