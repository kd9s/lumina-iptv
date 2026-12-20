class EpgProgram {
  final String id;
  final String channelId;
  final String title;
  final String? description;
  final String? category;
  final int startMs;
  final int stopMs;

  const EpgProgram({
    required this.id,
    required this.channelId,
    required this.title,
    this.description,
    this.category,
    required this.startMs,
    required this.stopMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'channelId': channelId,
        'title': title,
        'description': description,
        'category': category,
        'startMs': startMs,
        'stopMs': stopMs,
      };

  factory EpgProgram.fromJson(Map<String, dynamic> json) => EpgProgram(
        id: json['id'].toString(),
        channelId: json['channelId'].toString(),
        title: json['title'].toString(),
        description: json['description']?.toString(),
        category: json['category']?.toString(),
        startMs: (json['startMs'] as num?)?.toInt() ?? 0,
        stopMs: (json['stopMs'] as num?)?.toInt() ?? 0,
      );
}

class EpgData {
  final String profileId;
  final int fetchedAt;
  final Map<String, List<EpgProgram>> programsByChannel;

  const EpgData({
    required this.profileId,
    required this.fetchedAt,
    required this.programsByChannel,
  });

  bool get isEmpty => programsByChannel.isEmpty;

  Map<String, dynamic> toJson() => {
        'profileId': profileId,
        'fetchedAt': fetchedAt,
        'programsByChannel': programsByChannel.map(
          (k, v) => MapEntry(k, v.map((p) => p.toJson()).toList()),
        ),
      };

  factory EpgData.fromJson(Map<String, dynamic> json) {
    final rawMap = json['programsByChannel'] as Map? ?? {};
    final parsed = <String, List<EpgProgram>>{};
    rawMap.forEach((key, value) {
      if (value is List) {
        parsed[key.toString()] = value
            .map((e) => EpgProgram.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    });
    return EpgData(
      profileId: json['profileId'].toString(),
      fetchedAt: (json['fetchedAt'] as num?)?.toInt() ?? 0,
      programsByChannel: parsed,
    );
  }
}

class NowNextInfo {
  final EpgProgram? current;
  final EpgProgram? next;
  final int progressPercent;
  final int remainingMinutes;

  const NowNextInfo({
    this.current,
    this.next,
    this.progressPercent = 0,
    this.remainingMinutes = 0,
  });

  static const NowNextInfo empty = NowNextInfo();
}
