import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const supportPhone = '09064641439';
const supportEmail = 'enquiries@boctrustmfb.com';

Future<void> openSupportContact(
  BuildContext context,
  Uri uri,
  String failureMessage,
) async {
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // A device may have no app registered for phone or email links.
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failureMessage)));
  }
}
