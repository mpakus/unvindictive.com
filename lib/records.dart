import 'targets.dart';

/// Coordinates are fractions of the upright, square target crop.
class Shot {
  const Shot({
    required this.x,
    required this.y,
    required this.score,
    required this.manual,
    required this.time,
    this.frame,
    this.pending = false,
  });

  final double x, y;
  final int? score;
  final bool manual, pending;
  final DateTime time;
  final String? frame;

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'score': score,
    'manual': manual,
    'time': time.toUtc().toIso8601String(),
    'frame': frame,
    'pending': pending,
  };

  factory Shot.fromJson(Map<String, dynamic> json) => Shot(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    score: json['score'] as int?,
    manual: json['manual'] as bool,
    time: DateTime.parse(json['time'] as String).toLocal(),
    frame: json['frame'] as String?,
    pending: json['pending'] as bool? ?? false,
  );
}

class Series {
  const Series({
    required this.id,
    required this.started,
    required this.target,
    required this.shots,
    required this.demo,
    this.frame,
  });

  final String id;
  final DateTime started;
  final TargetProfile target;
  final List<Shot> shots;
  final bool demo;
  final String? frame;

  int get total => shots.fold(
    0,
    (sum, shot) => shot.pending ? sum : sum + (shot.score ?? 0),
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'id': id,
    'started': started.toUtc().toIso8601String(),
    'target': target.toJson(),
    'shots': shots.map((s) => s.toJson()).toList(),
    'demo': demo,
    'frame': frame,
  };

  factory Series.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const FormatException('Неизвестная версия записи');
    }
    return Series(
      id: json['id'] as String,
      started: DateTime.parse(json['started'] as String).toLocal(),
      target: TargetProfile.fromJson(json['target'] as Map<String, dynamic>),
      shots: List.unmodifiable(
        (json['shots'] as List).map(
          (shot) => Shot.fromJson(shot as Map<String, dynamic>),
        ),
      ),
      demo: json['demo'] as bool,
      frame: json['frame'] as String?,
    );
  }
}
