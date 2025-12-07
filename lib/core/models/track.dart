class Track {
  final String id;
  final String title;
  final String artist;
  final String? album;
  final String? coverUrl;
  final String audioUrl;
  final int duration; // 秒数
  
  // 音频技术信息
  final int? bitRate;        // 比特率 (kbps)
  final int? bitDepth;       // 比特深度 (16, 24, 32)
  final int? samplingRate;   // 采样率 (Hz)
  final int? channelCount;   // 声道数
  final String? suffix;      // 文件格式 (mp3, flac, etc.)
  final int? size;           // 文件大小 (bytes)
  final String? path;        // 文件路径（用于生成歌词文件名）

  Track({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.coverUrl,
    required this.audioUrl,
    required this.duration,
    this.bitRate,
    this.bitDepth,
    this.samplingRate,
    this.channelCount,
    this.suffix,
    this.size,
    this.path,
  });

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: json['id'] as String,
      title: json['title'] as String,
      artist: json['artist'] as String,
      album: json['album'] as String?,
      coverUrl: json['coverUrl'] as String?,
      audioUrl: json['audioUrl'] as String,
      duration: json['duration'] as int,
      bitRate: json['bitRate'] as int?,
      bitDepth: json['bitDepth'] as int?,
      samplingRate: json['samplingRate'] as int?,
      channelCount: json['channelCount'] as int?,
      suffix: json['suffix'] as String?,
      size: json['size'] as int?,
      path: json['path'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'coverUrl': coverUrl,
      'audioUrl': audioUrl,
      'duration': duration,
      'bitRate': bitRate,
      'bitDepth': bitDepth,
      'samplingRate': samplingRate,
      'channelCount': channelCount,
      'suffix': suffix,
      'size': size,
      if (path != null) 'path': path,
    };
  }
  
  // 格式化比特率显示
  String get bitRateDisplay => bitRate != null ? '$bitRate kbps' : '未知';
  
  // 格式化比特深度显示
  String get bitDepthDisplay => bitDepth != null ? '$bitDepth bit' : '未知';
  
  // 格式化采样率显示
  String get samplingRateDisplay {
    if (samplingRate == null) return '未知';
    if (samplingRate! >= 1000) {
      return '${(samplingRate! / 1000).toStringAsFixed(1)} kHz';
    }
    return '$samplingRate Hz';
  }
  
  // 格式化声道显示
  String get channelDisplay {
    if (channelCount == null) return '未知';
    switch (channelCount) {
      case 1: return '单声道';
      case 2: return '立体声';
      case 6: return '5.1 环绕声';
      case 8: return '7.1 环绕声';
      default: return '$channelCount 声道';
    }
  }
  
  // 格式化文件大小显示
  String get sizeDisplay {
    if (size == null) return '未知';
    if (size! < 1024) return '$size B';
    if (size! < 1024 * 1024) return '${(size! / 1024).toStringAsFixed(1)} KB';
    return '${(size! / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  
  // 格式化文件格式显示
  String get formatDisplay => suffix?.toUpperCase() ?? '未知';
}

