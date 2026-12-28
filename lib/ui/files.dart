import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Android's own file screens. See MainActivity.kt.
const _channel = MethodChannel('budget_app/files');

/// Lets the user save a file where they like. False when they cancel.
Future<bool> saveFile(String name, String type, Uint8List bytes) async =>
    await _channel.invokeMethod<bool>(
        'save', {'name': name, 'type': type, 'bytes': bytes}) ??
    false;

/// Lets the user pick any file. Null when they cancel.
Future<(String name, Uint8List bytes)?> openFile() async {
  final file = await _channel.invokeMapMethod<String, Object?>('open');
  return file == null
      ? null
      : (file['name'] as String, file['bytes'] as Uint8List);
}

/// Sends a file to another app. False when the user cancels.
Future<bool> shareFile(String name, String type, Uint8List bytes) async {
  final result = await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: type)],
    fileNameOverrides: [name],
  ));
  return result.status != ShareResultStatus.dismissed;
}
