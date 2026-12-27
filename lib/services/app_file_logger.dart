import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class AppFileLogger {
  AppFileLogger._();

  static const String _logFileName = 'epass_debug_logs.txt';
  static File? _logFile;
  static bool _initialized = false;
  static String _cachedFilePath = '';

  /// Returns the absolute path of the persistent log file on device.
  static String get logFilePath => _cachedFilePath;

  /// Initializes the file logger and locates the target file.
  static Future<void> init() async {
    if (_initialized && _logFile != null) return;
    try {
      Directory? directory;
      if (Platform.isAndroid) {
        // On Android, external files dir is accessible via USB and file managers
        // at /storage/emulated/0/Android/data/<package>/files without runtime permissions.
        directory = await getExternalStorageDirectory();
      }
      directory ??= await getApplicationDocumentsDirectory();

      _cachedFilePath = '${directory.path}/$_logFileName';
      _logFile = File(_cachedFilePath);
      if (!await _logFile!.exists()) {
        await _logFile!.create(recursive: true);
      }
      _initialized = true;
      log('LOGGER', 'AppFileLogger initialized at: $_cachedFilePath');
    } catch (e) {
      debugPrint('[LOGGER_INIT_ERROR] Failed to initialize file logger: $e');
    }
  }

  /// Appends a timestamped log line to the persistent file.
  static void log(String tag, String message) {
    final timestamp = DateTime.now().toIso8601String();
    final formatted = '[$timestamp][$tag] $message\n';

    debugPrint(formatted.trimRight());

    _appendToFile(formatted);
  }

  static Future<void> _appendToFile(String entry) async {
    try {
      if (_logFile == null) {
        await init();
      }
      if (_logFile != null) {
        await _logFile!.writeAsString(
          entry,
          mode: FileMode.append,
          flush: true,
        );
      }
    } catch (e) {
      debugPrint('[LOGGER_WRITE_ERROR] Could not write to log file: $e');
    }
  }

  /// Reads the full log file content.
  static Future<String> readLogs() async {
    try {
      if (_logFile == null) {
        await init();
      }
      if (_logFile != null && await _logFile!.exists()) {
        return await _logFile!.readAsString();
      }
    } catch (e) {
      return 'Error reading log file: $e';
    }
    return 'No logs recorded yet.';
  }

  /// Clears the log file content.
  static Future<void> clearLogs() async {
    try {
      if (_logFile == null) {
        await init();
      }
      if (_logFile != null && await _logFile!.exists()) {
        await _logFile!.writeAsString('');
        log('LOGGER', 'Logs cleared by user.');
      }
    } catch (e) {
      debugPrint('[LOGGER_CLEAR_ERROR] Could not clear log file: $e');
    }
  }
}
