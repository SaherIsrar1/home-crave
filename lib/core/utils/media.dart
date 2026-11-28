import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_client.dart';

/// Pictures and short videos live in the public Supabase bucket `media`.
/// Each person can only upload into their own folder (`<user id>/...`).
const _bucket = 'media';

/// Public web address of a stored file, or null when there is none.
String? mediaUrl(String? path) {
  if (path == null || path.isEmpty) return null;
  return supabase.storage.from(_bucket).getPublicUrl(path);
}

/// A picture or video the user chose, already checked and (for pictures) shrunk.
class PickedMedia {
  final Uint8List bytes;
  final String extension;
  final String mimeType;
  const PickedMedia(this.bytes, this.extension, this.mimeType);
}

class MediaPickException implements Exception {
  final String message;
  const MediaPickException(this.message);
}

/// Opens the gallery for a picture (max 5 MB). Null if cancelled.
Future<PickedMedia?> pickPicture() async {
  const allowed = {'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp'};
  final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 80);
  if (file == null) return null;
  final ext = file.name.split('.').last.toLowerCase();
  final mime = allowed[ext];
  if (mime == null) throw const MediaPickException('Please choose a JPG, PNG or WebP picture.');
  final bytes = await file.readAsBytes();
  if (bytes.length > 5 * 1024 * 1024) throw const MediaPickException('That picture is too large (max 5 MB).');
  return PickedMedia(bytes, ext == 'jpeg' ? 'jpg' : ext, mime);
}

/// Opens the gallery for a short video (max 30 seconds, 20 MB). Null if cancelled.
Future<PickedMedia?> pickShortVideo() async {
  final file = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 30));
  if (file == null) return null;
  final ext = file.name.split('.').last.toLowerCase();
  if (ext != 'mp4') throw const MediaPickException('Please choose an MP4 video.');
  final bytes = await file.readAsBytes();
  if (bytes.length > 20 * 1024 * 1024) throw const MediaPickException('That video is too large (max 20 MB). Keep it short.');
  return PickedMedia(bytes, 'mp4', 'video/mp4');
}

/// Uploads a file into the signed-in user's folder and returns its storage path.
/// A new file name each time avoids stale caches (and needs no overwrite permission).
Future<String> uploadMedia(PickedMedia m, String folder) async {
  final uid = supabase.auth.currentUser!.id;
  final path = '$uid/$folder/${DateTime.now().millisecondsSinceEpoch}.${m.extension}';
  await supabase.storage.from(_bucket).uploadBinary(path, m.bytes, fileOptions: FileOptions(contentType: m.mimeType));
  return path;
}
