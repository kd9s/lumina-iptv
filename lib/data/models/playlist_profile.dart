enum PlaylistType {
  xtream,
  m3uUrl,
  m3uFile;

  static PlaylistType fromString(String? value) {
    switch (value) {
      case 'xtream':
        return PlaylistType.xtream;
      case 'm3u_url':
      case 'm3uUrl':
        return PlaylistType.m3uUrl;
      case 'm3u_file':
      case 'm3uFile':
        return PlaylistType.m3uFile;
      default:
        return PlaylistType.m3uUrl;
    }
  }
}

class XtreamAccountInfo {
  final String status;
  final String? expDate;
  final bool isTrial;
  final String? activeCons;
  final String? maxConnections;
  final String? serverTimezone;

  const XtreamAccountInfo({
    required this.status,
    this.expDate,
    this.isTrial = false,
    this.activeCons,
    this.maxConnections,
    this.serverTimezone,
  });

  Map<String, dynamic> toJson() => {
        'status': status,
        'expDate': expDate,
        'isTrial': isTrial,
        'activeCons': activeCons,
        'maxConnections': maxConnections,
        'serverTimezone': serverTimezone,
      };

  factory XtreamAccountInfo.fromJson(Map<String, dynamic> json) =>
      XtreamAccountInfo(
        status: (json['status'] ?? 'Active').toString(),
        expDate: json['expDate']?.toString(),
        isTrial: json['isTrial'] == true,
        activeCons: json['activeCons']?.toString(),
        maxConnections: json['maxConnections']?.toString(),
        serverTimezone: json['serverTimezone']?.toString(),
      );
}

class PlaylistCounts {
  final int live;
  final int movies;
  final int series;

  const PlaylistCounts({
    this.live = 0,
    this.movies = 0,
    this.series = 0,
  });

  Map<String, dynamic> toJson() => {
        'live': live,
        'movies': movies,
        'series': series,
      };

  factory PlaylistCounts.fromJson(Map<String, dynamic> json) => PlaylistCounts(
        live: (json['live'] as num?)?.toInt() ?? 0,
        movies: (json['movies'] as num?)?.toInt() ?? 0,
        series: (json['series'] as num?)?.toInt() ?? 0,
      );
}

class PlaylistProfile {
  final String id;
  final String name;
  final PlaylistType type;
  final String? serverUrl;
  final String? username;
  final String? password;
  final String? m3uUrl;
  final String? localFileName;
  final String? epgUrl;
  final String? customUserAgent;
  final int createdAt;
  final int? lastSyncedAt;
  final XtreamAccountInfo? accountInfo;
  final PlaylistCounts? counts;

  const PlaylistProfile({
    required this.id,
    required this.name,
    required this.type,
    this.serverUrl,
    this.username,
    this.password,
    this.m3uUrl,
    this.localFileName,
    this.epgUrl,
    this.customUserAgent,
    required this.createdAt,
    this.lastSyncedAt,
    this.accountInfo,
    this.counts,
  });

  PlaylistProfile copyWith({
    String? name,
    String? serverUrl,
    String? username,
    String? password,
    String? m3uUrl,
    String? localFileName,
    String? epgUrl,
    String? customUserAgent,
    int? lastSyncedAt,
    XtreamAccountInfo? accountInfo,
    PlaylistCounts? counts,
  }) {
    return PlaylistProfile(
      id: id,
      name: name ?? this.name,
      type: type,
      serverUrl: serverUrl ?? this.serverUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      m3uUrl: m3uUrl ?? this.m3uUrl,
      localFileName: localFileName ?? this.localFileName,
      epgUrl: epgUrl ?? this.epgUrl,
      customUserAgent: customUserAgent ?? this.customUserAgent,
      createdAt: createdAt,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      accountInfo: accountInfo ?? this.accountInfo,
      counts: counts ?? this.counts,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'serverUrl': serverUrl,
        'username': username,
        'password': password,
        'm3uUrl': m3uUrl,
        'localFileName': localFileName,
        'epgUrl': epgUrl,
        'customUserAgent': customUserAgent,
        'createdAt': createdAt,
        'lastSyncedAt': lastSyncedAt,
        'accountInfo': accountInfo?.toJson(),
        'counts': counts?.toJson(),
      };

  factory PlaylistProfile.fromJson(Map<String, dynamic> json) =>
      PlaylistProfile(
        id: json['id'].toString(),
        name: json['name'].toString(),
        type: PlaylistType.fromString(json['type']?.toString()),
        serverUrl: json['serverUrl']?.toString(),
        username: json['username']?.toString(),
        password: json['password']?.toString(),
        m3uUrl: json['m3uUrl']?.toString(),
        localFileName: json['localFileName']?.toString(),
        epgUrl: json['epgUrl']?.toString(),
        customUserAgent: json['customUserAgent']?.toString(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
        lastSyncedAt: (json['lastSyncedAt'] as num?)?.toInt(),
        accountInfo: json['accountInfo'] is Map
            ? XtreamAccountInfo.fromJson(
                Map<String, dynamic>.from(json['accountInfo'] as Map),
              )
            : null,
        counts: json['counts'] is Map
            ? PlaylistCounts.fromJson(
                Map<String, dynamic>.from(json['counts'] as Map),
              )
            : null,
      );
}
