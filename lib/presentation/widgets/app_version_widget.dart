import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

class AppVersionWidget extends StatefulWidget {
  const AppVersionWidget({super.key});

  @override
  State<AppVersionWidget> createState() => _AppVersionWidgetState();
}

class _AppVersionWidgetState extends State<AppVersionWidget> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    _getAppVersion();
  }

  Future<void> _getAppVersion() async {
    try {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _version = 'Version: ${packageInfo.version} (${packageInfo.buildNumber})';
        });
      }
    } catch (e) {
      appLog("Couldn't get app version: $e");
      if (mounted) {
        setState(() {
          _version = 'Version: not available';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _version,
      style: TextStyle(
        fontStyle: FontStyle.italic,
        color: AppColors.textTertiary,
        fontSize: 12,
      ),
    );
  }
}