import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_localizations.dart';

class AppThemeController extends ChangeNotifier {
  static const String _colorPrefKey = 'theme_bg_color_hex';
  static const String _imagePrefKey = 'theme_bg_image_path';
  static const int defaultBgColorHex = 0xFFF4F6F8;

  int _backgroundColorHex = defaultBgColorHex;
  String? _wallpaperPath;

  int get backgroundColorHex => _backgroundColorHex;
  Color get backgroundColor => Color(_backgroundColorHex);
  String? get wallpaperPath => _wallpaperPath;
  bool get hasWallpaper => _wallpaperPath != null && File(_wallpaperPath!).existsSync();

  static const List<({String nameKey, int hex})> presetColors = [
    (nameKey: 'theme_color_gray', hex: 0xFFF4F6F8),
    (nameKey: 'theme_color_mint', hex: 0xFFE8F5E9),
    (nameKey: 'theme_color_sky', hex: 0xFFE3F2FD),
    (nameKey: 'theme_color_sand', hex: 0xFFFFF8E1),
    (nameKey: 'theme_color_lavender', hex: 0xFFF3E5F5),
    (nameKey: 'theme_color_dark', hex: 0xFF1E242B),
  ];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _backgroundColorHex = prefs.getInt(_colorPrefKey) ?? defaultBgColorHex;
    final savedPath = prefs.getString(_imagePrefKey);
    if (savedPath != null && await File(savedPath).exists()) {
      _wallpaperPath = savedPath;
    } else {
      _wallpaperPath = null;
    }
    notifyListeners();
  }

  Future<void> setSolidColor(int hex) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_colorPrefKey, hex);
    await prefs.remove(_imagePrefKey);
    _backgroundColorHex = hex;
    _wallpaperPath = null;
    notifyListeners();
  }

  Future<bool> pickWallpaperFromDevice() async {
    final picker = ImagePicker();
    final XFile? picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return false;

    final docsDir = await getApplicationDocumentsDirectory();
    final ext = p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path);
    final destPath = p.join(docsDir.path, 'custom_wallpaper_${DateTime.now().millisecondsSinceEpoch}$ext');

    if (_wallpaperPath != null) {
      final oldFile = File(_wallpaperPath!);
      if (await oldFile.exists()) {
        await oldFile.delete();
      }
    }

    await File(picked.path).copy(destPath);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_imagePrefKey, destPath);
    _wallpaperPath = destPath;
    notifyListeners();
    return true;
  }

  Future<void> resetDefault() async {
    await setSolidColor(defaultBgColorHex);
  }
}

final AppThemeController appThemeController = AppThemeController();

class ThemedBackground extends StatelessWidget {
  final Widget child;
  const ThemedBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appThemeController,
      builder: (context, _) {
        final hasImg = appThemeController.hasWallpaper;
        return Container(
          decoration: BoxDecoration(
            color: appThemeController.backgroundColor,
            image: hasImg
                ? DecorationImage(
                    image: FileImage(File(appThemeController.wallpaperPath!)),
                    fit: BoxFit.cover,
                    colorFilter: ColorFilter.mode(
                      Colors.black.withValues(alpha: 0.12),
                      BlendMode.darken,
                    ),
                  )
                : null,
          ),
          child: child,
        );
      },
    );
  }
}

class ThemePickerSheet extends StatelessWidget {
  const ThemePickerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ListenableBuilder(
      listenable: appThemeController,
      builder: (context, _) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('app_theme'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text(s.t('bg_color_presets'), style: const TextStyle(fontSize: 13, color: Colors.grey)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: AppThemeController.presetColors.map((preset) {
                    final isSelected = !appThemeController.hasWallpaper &&
                        appThemeController.backgroundColorHex == preset.hex;
                    return GestureDetector(
                      onTap: () => appThemeController.setSolidColor(preset.hex),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Color(preset.hex),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected ? const Color(0xFF2DB84C) : Colors.grey.shade400,
                                width: isSelected ? 3 : 1,
                              ),
                            ),
                            child: isSelected
                                ? const Icon(Icons.check, color: Color(0xFF2DB84C), size: 22)
                                : null,
                          ),
                          const SizedBox(height: 4),
                          Text(s.t(preset.nameKey), style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.photo_library_outlined, color: Color(0xFF2DB84C)),
                  title: Text(s.t('choose_photo_device')),
                  subtitle: appThemeController.hasWallpaper ? Text(s.t('wallpaper_active')) : null,
                  onTap: () async {
                    final ok = await appThemeController.pickWallpaperFromDevice();
                    if (ok && context.mounted) {
                      Navigator.pop(context);
                    }
                  },
                ),
                if (appThemeController.hasWallpaper)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.refresh, color: Colors.orange),
                    title: Text(s.t('reset_default_bg')),
                    onTap: () async {
                      await appThemeController.resetDefault();
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
