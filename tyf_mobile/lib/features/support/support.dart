import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where feedback and bug reports are sent.
///
/// Configuration blocker: replace with a verified TYF support address before
/// enabling Feedback / Report a Bug UI actions.
const supportEmail = 'support@example.com';

/// Public pages Google Play requires, served by Firebase Hosting from
/// `tyf_mobile/legal/` (`firebase deploy --only hosting`). The same links
/// go in Play Console: Store presence › Privacy policy, and Data safety ›
/// account deletion URL.
const legalSiteUrl = 'https://tyf---track-your-finances.web.app';
const privacyPolicyUrl = '$legalSiteUrl/privacy.html';
const accountDeletionUrl = '$legalSiteUrl/delete-account.html';

/// Opens the privacy policy in the browser.
Future<bool> openPrivacyPolicy() =>
    launchUrl(Uri.parse(privacyPolicyUrl), mode: LaunchMode.externalApplication);

/// True only when [supportEmail] is a non-placeholder address.
bool get supportEmailConfigured =>
    supportEmail.trim().isNotEmpty && !supportEmail.endsWith('@example.com');

/// Live application version and build number from the platform package.
final appPackageInfoProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);

/// TYF on Google Play.
const androidPackage = 'com.jassi.tyf_mobile';

/// Opens TYF's Play Store page so the user can rate it.
Future<bool> openStoreListing() async {
  final market = Uri.parse('market://details?id=$androidPackage');
  if (await launchUrl(market, mode: LaunchMode.externalApplication)) {
    return true;
  }
  return launchUrl(
    Uri.parse('https://play.google.com/store/apps/details?id=$androidPackage'),
    mode: LaunchMode.externalApplication,
  );
}

/// Opens the share sheet with a short recommendation and the store link.
Future<void> shareTyf() => SharePlus.instance.share(
  ShareParams(
    text:
        'I track my money with TYF – Track Your Finances. Track spending, '
        'set budgets and see where your money goes: '
        'https://play.google.com/store/apps/details?id=$androidPackage',
  ),
);

enum FeedbackKind { feedback, bug }

/// App version and phone details, attached to bug reports.
Future<String> deviceSummary() async {
  final app = await PackageInfo.fromPlatform();
  var device = Platform.operatingSystem;
  try {
    if (Platform.isAndroid) {
      final a = await DeviceInfoPlugin().androidInfo;
      device =
          '${a.manufacturer} ${a.model}, Android ${a.version.release} '
          '(SDK ${a.version.sdkInt})';
    } else if (Platform.isIOS) {
      final i = await DeviceInfoPlugin().iosInfo;
      device = '${i.utsname.machine}, iOS ${i.systemVersion}';
    }
  } catch (_) {}
  return 'TYF ${app.version} (${app.buildNumber}) · $device';
}

/// Builds the mailto link for feedback or a bug report.
Uri feedbackUri(FeedbackKind kind, String details) {
  final subject = kind == FeedbackKind.bug ? 'TYF bug report' : 'TYF feedback';
  final body = kind == FeedbackKind.bug
      ? 'What happened?\n\n\nWhat did you expect?\n\n\nSteps to reproduce:\n1. \n\n'
            '---\n$details'
      : 'Your suggestion or comment:\n\n\n---\n$details';
  return Uri(
    scheme: 'mailto',
    path: supportEmail,
    query: Uri(
      queryParameters: {'subject': subject, 'body': body},
    ).query.replaceAll('+', '%20'),
  );
}

/// Opens the email app with a pre-filled message. False if no email app.
Future<bool> sendFeedback(FeedbackKind kind) async =>
    launchUrl(feedbackUri(kind, await deviceSummary()));
