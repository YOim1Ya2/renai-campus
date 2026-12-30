import 'dart:convert';

/// Persisted visual configuration for the custom timetable background image.
class TimetableBackgroundConfig {
  const TimetableBackgroundConfig({
    this.imagePath,
    this.imageOpacity = defaultImageOpacity,
    this.blurSigma = defaultBlurSigma,
    this.cardOpacity = defaultCardOpacity,
  });

  static const double defaultImageOpacity = 0.45;
  static const double minImageOpacity = 0.10;
  static const double maxImageOpacity = 1.0;

  static const double defaultBlurSigma = 0.0;
  static const double minBlurSigma = 0.0;
  static const double maxBlurSigma = 20.0;

  static const double defaultCardOpacity = 0.86;
  static const double minCardOpacity = 0.55;
  static const double maxCardOpacity = 1.0;

  static const none = TimetableBackgroundConfig();

  final String? imagePath;
  final double imageOpacity;
  final double blurSigma;
  final double cardOpacity;

  bool get hasImage => imagePath != null && imagePath!.trim().isNotEmpty;

  TimetableBackgroundConfig copyWith({
    String? imagePath,
    bool clearImage = false,
    double? imageOpacity,
    double? blurSigma,
    double? cardOpacity,
  }) => TimetableBackgroundConfig(
    imagePath: clearImage ? null : (imagePath ?? this.imagePath),
    imageOpacity: _clampDouble(
      imageOpacity ?? this.imageOpacity,
      minImageOpacity,
      maxImageOpacity,
    ),
    blurSigma: _clampDouble(
      blurSigma ?? this.blurSigma,
      minBlurSigma,
      maxBlurSigma,
    ),
    cardOpacity: _clampDouble(
      cardOpacity ?? this.cardOpacity,
      minCardOpacity,
      maxCardOpacity,
    ),
  );

  Map<String, dynamic> toJson() => {
    if (hasImage) 'imagePath': imagePath!.trim(),
    'imageOpacity': imageOpacity,
    'blurSigma': blurSigma,
    'cardOpacity': cardOpacity,
  };

  String encode() => jsonEncode(toJson());

  factory TimetableBackgroundConfig.fromJson(Map<String, dynamic> json) {
    final rawPath = json['imagePath'];
    final path = rawPath is String && rawPath.trim().isNotEmpty
        ? rawPath.trim()
        : null;
    return TimetableBackgroundConfig(
      imagePath: path,
      imageOpacity: _readDouble(
        json['imageOpacity'],
        defaultImageOpacity,
        minImageOpacity,
        maxImageOpacity,
      ),
      blurSigma: _readDouble(
        json['blurSigma'],
        defaultBlurSigma,
        minBlurSigma,
        maxBlurSigma,
      ),
      cardOpacity: _readDouble(
        json['cardOpacity'],
        defaultCardOpacity,
        minCardOpacity,
        maxCardOpacity,
      ),
    );
  }

  static TimetableBackgroundConfig decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return none;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return TimetableBackgroundConfig.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {
      // Ignore malformed stored settings and keep defaults.
    }
    return none;
  }

  static double _clampDouble(double value, double min, double max) =>
      value.isFinite ? value.clamp(min, max) : min;

  static double _readDouble(
    Object? raw,
    double fallback,
    double min,
    double max,
  ) {
    if (raw is num && raw.isFinite) {
      return raw.toDouble().clamp(min, max);
    }
    return fallback;
  }

  @override
  bool operator ==(Object other) =>
      other is TimetableBackgroundConfig &&
      other.imagePath == imagePath &&
      other.imageOpacity == imageOpacity &&
      other.blurSigma == blurSigma &&
      other.cardOpacity == cardOpacity;

  @override
  int get hashCode =>
      Object.hash(imagePath, imageOpacity, blurSigma, cardOpacity);
}
