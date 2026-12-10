import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/sponsor.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/main.dart' show logger;
import 'package:musify/utilities/flutter_toast.dart';
import 'package:musify/utilities/url_launcher.dart';

/// Opens the sponsor payment link. Tells the user when no UPI app can open it
/// instead of failing silently.
Future<void> openSponsorLink(BuildContext context) async {
  try {
    await launchURL(Uri.parse(sponsorUpiUrl));
  } catch (e, stackTrace) {
    logger.log(
      'Could not open the sponsor link',
      error: e,
      stackTrace: stackTrace,
    );
    if (context.mounted) {
      showToast(context, context.l10n!.sponsorUpiUnavailable);
    }
  }
}
