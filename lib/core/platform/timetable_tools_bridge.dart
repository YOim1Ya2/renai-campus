import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform bridge for picking timetable background images and exporting/importing
/// timetable files and PNG snapshots via native system pickers and share sheets.
abstract interface class TimetableToolsBridge {
  bool get supportsNativeFileActions;

  /// Opens the system photo picker, copies and optimizes the selected image
  /// into app-private storage, and returns its local file path (or `null` if
  /// cancelled or unsupported).
  Future<String?> pickBackgroundImage();

  /// Deletes a previously copied background image inside app-private storage.
  Future<bool> deleteBackgroundImage(String path);

  /// Saves UTF-8 timetable content (JSON or CSV) via the system document creator.
  Future<bool> exportScheduleFile({
    required String filename,
    required String content,
    String mimeType = 'application/json',
  });

  /// Shares a UTF-8 timetable `.renai.json` file via the system share sheet.
  Future<bool> shareScheduleFile({
    required String filename,
    required String content,
    String? subject,
  });

  /// Shares a timetable share code as plain text via the system share sheet.
  Future<bool> shareScheduleText({
    required String text,
    String? subject,
  });

  /// Saves a high-resolution PNG timetable image to the device gallery.
  Future<bool> saveScheduleImage({
    required String filename,
    required Uint8List bytes,
  });

  /// Shares a PNG timetable image via the system share sheet.
  Future<bool> shareScheduleImage({
    required String filename,
    required Uint8List bytes,
    String? subject,
  });

  /// Opens the system document picker and returns the UTF-8 content of a
  /// selected timetable file (or `null` if cancelled or unsupported).
  Future<String?> pickScheduleFile();
}

class MethodChannelTimetableToolsBridge implements TimetableToolsBridge {
  const MethodChannelTimetableToolsBridge({
    this.channel = const MethodChannel('renai_campus/timetable_tools'),
  });

  final MethodChannel channel;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  bool get supportsNativeFileActions => _isAndroid;

  @override
  Future<String?> pickBackgroundImage() async {
    if (!_isAndroid) return null;
    try {
      final path = await channel.invokeMethod<String>('pickBackgroundImage');
      if (path == null || path.trim().isEmpty) return null;
      return path.trim();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> deleteBackgroundImage(String path) async {
    if (!_isAndroid || path.trim().isEmpty) return false;
    try {
      return await channel.invokeMethod<bool>('deleteBackgroundImage', {
            'path': path,
          }) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> exportScheduleFile({
    required String filename,
    required String content,
    String mimeType = 'application/json',
  }) async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('exportScheduleFile', {
            'filename': filename,
            'content': content,
            'mimeType': mimeType,
          }) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> shareScheduleFile({
    required String filename,
    required String content,
    String? subject,
  }) async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('shareScheduleFile', {
            'filename': filename,
            'content': content,
            if (subject != null && subject.trim().isNotEmpty)
              'subject': subject.trim(),
          }) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> shareScheduleText({
    required String text,
    String? subject,
  }) async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('shareScheduleText', {
            'text': text,
            if (subject != null && subject.trim().isNotEmpty)
              'subject': subject.trim(),
          }) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> saveScheduleImage({
    required String filename,
    required Uint8List bytes,
  }) async {
    if (!_isAndroid || bytes.isEmpty) return false;
    try {
      return await channel.invokeMethod<bool>('saveScheduleImage', {
            'filename': filename,
            'bytes': bytes,
          }) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> shareScheduleImage({
    required String filename,
    required Uint8List bytes,
    String? subject,
  }) async {
    if (!_isAndroid || bytes.isEmpty) return false;
    try {
      return await channel.invokeMethod<bool>('shareScheduleImage', {
            'filename': filename,
            'bytes': bytes,
            if (subject != null && subject.trim().isNotEmpty)
              'subject': subject.trim(),
          }) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String?> pickScheduleFile() async {
    if (!_isAndroid) return null;
    try {
      return await channel.invokeMethod<String>('pickScheduleFile');
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      if (e.code == 'file_too_large') {
        throw const FormatException('所选文件过大，请选择有效的课表文件');
      }
      return null;
    }
  }
}
