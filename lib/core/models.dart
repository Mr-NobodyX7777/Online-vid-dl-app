/// Media details returned by GET /api/v1/info.
class MediaInfo {
  MediaInfo({
    this.title,
    this.thumbnail,
    this.duration,
    this.uploader,
    this.webpageUrl,
    this.heights = const [],
  });

  final String? title;
  final String? thumbnail;
  final int? duration;
  final String? uploader;
  final String? webpageUrl;
  final List<int> heights;

  int? get maxHeight => heights.isEmpty ? null : heights.reduce((a, b) => a > b ? a : b);

  factory MediaInfo.fromJson(Map<String, dynamic> json) {
    final formats = (json['formats'] as List?) ?? const [];
    final heights = formats
        .map((f) => (f as Map)['height'])
        .whereType<num>()
        .map((n) => n.toInt())
        .toSet()
        .toList()
      ..sort();
    return MediaInfo(
      title: json['title'] as String?,
      thumbnail: json['thumbnail'] as String?,
      duration: (json['duration'] as num?)?.toInt(),
      uploader: json['uploader'] as String?,
      webpageUrl: json['webpage_url'] as String?,
      heights: heights,
    );
  }
}

/// A download job as returned by the engine.
class DownloadJob {
  DownloadJob({
    required this.id,
    required this.url,
    required this.status,
    required this.progress,
    required this.mediaType,
    required this.quality,
    required this.audioFormat,
    required this.createdAt,
    this.title,
    this.filename,
    this.filesize,
    this.error,
    this.speed,
    this.eta,
  });

  final String id;
  final String url;
  final String status;
  final double progress;
  final String mediaType;
  final String quality;
  final String audioFormat;
  final String createdAt;
  final String? title;
  final String? filename;
  final int? filesize;
  final String? error;
  final String? speed;
  final String? eta;

  factory DownloadJob.fromJson(Map<String, dynamic> json) {
    final options = (json['options'] as Map?) ?? const {};
    return DownloadJob(
      id: json['id'] as String,
      url: json['url'] as String? ?? '',
      status: json['status'] as String? ?? 'unknown',
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
      mediaType: options['media_type'] as String? ?? 'video',
      quality: options['quality'] as String? ?? 'best',
      audioFormat: options['audio_format'] as String? ?? 'mp3',
      createdAt: json['created_at'] as String? ?? '',
      title: json['title'] as String?,
      filename: json['filename'] as String?,
      filesize: (json['filesize'] as num?)?.toInt(),
      error: json['error'] as String?,
      speed: json['speed'] as String?,
      eta: json['eta'] as String?,
    );
  }

  bool get isActive => const {'queued', 'downloading', 'cancelling', 'processing'}.contains(status);
  bool get isCompleted => status == 'completed';
  bool get canRetry => status == 'failed' || status == 'cancelled';
  String get displayTitle => title ?? filename ?? url;

  String get statusLabel => switch (status) {
        'queued' => 'Queued',
        'downloading' => 'Downloading',
        'cancelling' => 'Cancelling',
        'processing' => 'Processing',
        'completed' => 'Done',
        'failed' => 'Failed',
        'cancelled' => 'Cancelled',
        _ => status,
      };
}
