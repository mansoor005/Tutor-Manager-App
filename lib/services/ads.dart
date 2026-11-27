import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

/// Ad unit ids (spec 9).
abstract final class AdIds {
  /// Google's public test banner id.
  static const String testBanner = 'ca-app-pub-3940256099942544/6300978111';

  /// Replace with the real AdMob banner unit id before release.
  static const String _realBanner = 'ca-app-pub-XXXXXXXXXXXXXXXX/NNNNNNNNNN';

  static bool get _realBannerSet => !_realBanner.contains('XXXX');

  /// Test id in debug/profile builds, or while the real id is still the
  /// placeholder. Debug builds can never show real ads.
  static String get banner =>
      (!kReleaseMode || !_realBannerSet) ? testBanner : _realBanner;
}

/// Consent (UMP / GDPR) and Mobile Ads SDK start-up. Never throws; failures
/// are logged and the banner simply stays hidden.
class AdsService {
  AdsService._();

  static final AdsService instance = AdsService._();

  /// True once ads may be requested and the SDK is initialised.
  final ValueNotifier<bool> ready = ValueNotifier<bool>(false);

  bool _started = false;

  /// Call once, after the first frame.
  Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      final done = Completer<void>();
      void finish() {
        if (!done.isCompleted) done.complete();
      }

      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          try {
            await ConsentForm.loadAndShowConsentFormIfRequired((error) {
              if (error != null) {
                debugPrint('Consent form error: ${error.message}');
              }
              finish();
            });
          } catch (e) {
            debugPrint('Consent form failed: $e');
          }
          finish();
        },
        (error) {
          debugPrint('Consent info update failed: ${error.message}');
          finish();
        },
      );
      await done.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          debugPrint('Consent timed out');
        },
      );
      await _startIfAllowed();
    } catch (e) {
      debugPrint('Ads init failed: $e');
    }
  }

  Future<void> _startIfAllowed() async {
    if (ready.value) return;
    if (await ConsentInformation.instance.canRequestAds()) {
      await MobileAds.instance.initialize();
      ready.value = true;
    }
  }

  /// Whether Settings must show "Ad privacy choices" (UK/EEA users).
  Future<bool> privacyOptionsRequired() async {
    try {
      final status = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();
      return status == PrivacyOptionsRequirementStatus.required;
    } catch (e) {
      debugPrint('Privacy options status failed: $e');
      return false;
    }
  }

  /// Shows Google's privacy options form so the user can change consent.
  Future<void> showPrivacyOptions() async {
    try {
      await ConsentForm.showPrivacyOptionsForm((error) {
        if (error != null) {
          debugPrint('Privacy options form error: ${error.message}');
        }
      });
      await _startIfAllowed();
    } catch (e) {
      debugPrint('Privacy options failed: $e');
    }
  }
}

/// One 320x50 banner. Takes no space until an ad has loaded.
class BannerAdWidget extends StatefulWidget {
  const BannerAdWidget({super.key});

  @override
  State<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<BannerAdWidget> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    AdsService.instance.ready.addListener(_maybeLoad);
    _maybeLoad();
  }

  void _maybeLoad() {
    if (!AdsService.instance.ready.value || _ad != null || !mounted) return;
    final ad = BannerAd(
      size: AdSize.banner,
      adUnitId: AdIds.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('Banner failed to load: ${error.message}');
          ad.dispose();
          if (mounted) {
            setState(() {
              _ad = null;
              _loaded = false;
            });
          }
        },
      ),
    );
    _ad = ad;
    ad.load().catchError((Object e) {
      debugPrint('Banner load error: $e');
    });
  }

  @override
  void dispose() {
    AdsService.instance.ready.removeListener(_maybeLoad);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      bottom: false,
      child: SizedBox(
        width: double.infinity,
        height: ad.size.height.toDouble(),
        child: Center(
          child: SizedBox(
            width: ad.size.width.toDouble(),
            height: ad.size.height.toDouble(),
            child: AdWidget(ad: ad),
          ),
        ),
      ),
    );
  }
}
