import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;

import '../theme/app_colors.dart';
import '../utils/media.dart';
import 'small_widgets.dart';

/// A tappable box to choose a picture or a short video. Shows the chosen picture,
/// or the already saved one ([existingPath]) until a new one is picked.
class MediaPickerBox extends StatelessWidget {
  final String label;
  final bool video;
  final PickedMedia? picked;
  final String? existingPath;
  final double height;
  final ValueChanged<PickedMedia> onPicked;
  final VoidCallback? onRemove;

  const MediaPickerBox({
    super.key,
    required this.label,
    required this.onPicked,
    this.video = false,
    this.picked,
    this.existingPath,
    this.height = 110,
    this.onRemove,
  });

  Future<void> _pick(BuildContext context) async {
    try {
      final m = video ? await pickShortVideo() : await pickPicture();
      if (m != null) onPicked(m);
    } on MediaPickException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open your gallery.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPicked = picked != null;
    final hasExisting = !hasPicked && existingPath != null && existingPath!.isNotEmpty;
    Widget content;
    if (hasPicked && !video) {
      content = ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.memory(picked!.bytes, fit: BoxFit.cover, width: double.infinity, height: height));
    } else if (hasExisting && !video) {
      content = FoodPhoto(path: existingPath, height: height, radius: 16);
    } else if (hasPicked || hasExisting) {
      content = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.movie_outlined, size: 28, color: AppColors.herbGreen),
          const SizedBox(height: 4),
          Text(hasPicked ? 'Video chosen (${(picked!.bytes.length / 1048576).toStringAsFixed(1)} MB)' : 'Video saved', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          const Text('Tap to change', style: TextStyle(color: AppColors.muted, fontSize: 11)),
        ]),
      );
    } else {
      content = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(video ? Icons.videocam_outlined : Icons.photo_camera_outlined, size: 26, color: AppColors.terracotta),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 13)),
          Text(video ? 'MP4, up to 30 s' : 'JPG or PNG, max 5 MB', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
        ]),
      );
    }
    return GestureDetector(
      onTap: () => _pick(context),
      child: Stack(
        children: [
          Container(
            height: height,
            width: double.infinity,
            decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
            child: content,
          ),
          if ((hasPicked || hasExisting) && onRemove != null && video)
            Positioned(top: 4, right: 4, child: IconButton(onPressed: onRemove, icon: const Icon(Icons.close, size: 18, color: AppColors.error))),
        ],
      ),
    );
  }
}
