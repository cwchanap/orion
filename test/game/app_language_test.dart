import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/app_language_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// An in-memory store whose [setValue] always reports failure, so the
/// SharedPreferences-backed save path surfaces a `false` persistence result.
class _FailingSetValueSharedPreferencesStore
    extends InMemorySharedPreferencesStore {
  _FailingSetValueSharedPreferencesStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      false;
}

void main() {
  group('AppLanguage', () {
    test('labels are written in their own script', () {
      expect(AppLanguage.values.map((l) => l.label), [
        'English',
        '日本語',
        '繁體中文',
      ]);
    });

    test('Chinese always runs under the Traditional script', () {
      expect(AppLanguage.en.locale, const Locale('en'));
      expect(AppLanguage.ja.locale, const Locale('ja'));
      expect(
        AppLanguage.zhHant.locale,
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      );
    });

    test('storage values round-trip and unknown values are rejected', () {
      expect(AppLanguage.values.map((l) => l.storageValue), [
        'en',
        'ja',
        'zh_Hant',
      ]);
      for (final language in AppLanguage.values) {
        expect(AppLanguage.fromStorageValue(language.storageValue), language);
      }
      expect(AppLanguage.fromStorageValue(null), isNull);
      expect(AppLanguage.fromStorageValue(''), isNull);
      expect(AppLanguage.fromStorageValue('zh'), isNull);
      expect(AppLanguage.fromStorageValue('fr'), isNull);
    });
  });

  group('resolveDeviceLanguage', () {
    test('Japanese devices get Japanese', () {
      expect(resolveDeviceLanguage(const [Locale('ja', 'JP')]), AppLanguage.ja);
      expect(resolveDeviceLanguage(const [Locale('ja')]), AppLanguage.ja);
    });

    test('every Chinese script and region gets Traditional Chinese', () {
      for (final locale in const [
        Locale('zh'),
        Locale('zh', 'TW'),
        Locale('zh', 'HK'),
        Locale('zh', 'CN'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
        Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
          countryCode: 'TW',
        ),
      ]) {
        expect(resolveDeviceLanguage([locale]), AppLanguage.zhHant);
      }
    });

    test('English and unsupported devices get English', () {
      expect(resolveDeviceLanguage(const [Locale('en', 'US')]), AppLanguage.en);
      expect(resolveDeviceLanguage(const [Locale('fr', 'FR')]), AppLanguage.en);
      expect(resolveDeviceLanguage(const []), AppLanguage.en);
    });

    test('the first supported preference wins', () {
      expect(
        resolveDeviceLanguage(const [Locale('en', 'US'), Locale('ja', 'JP')]),
        AppLanguage.en,
      );
      expect(
        resolveDeviceLanguage(const [Locale('fr'), Locale('zh', 'TW')]),
        AppLanguage.zhHant,
      );
      expect(
        resolveDeviceLanguage(const [Locale('de'), Locale('fr')]),
        AppLanguage.en,
      );
    });
  });

  group('SharedPreferencesAppLanguageStore', () {
    Future<SharedPreferencesAppLanguageStore> openStore(
      Map<String, Object> initial,
    ) async {
      SharedPreferences.setMockInitialValues(initial);
      return SharedPreferencesAppLanguageStore(
        preferences: await SharedPreferences.getInstance(),
      );
    }

    test('uses the orion.language key', () {
      expect(SharedPreferencesAppLanguageStore.key, 'orion.language');
    });

    test('no stored choice follows the device', () async {
      final store = await openStore({});
      expect(await store.load(), isNull);
    });

    test('every language round-trips through one key', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesAppLanguageStore(preferences: preferences);

      for (final language in AppLanguage.values) {
        await store.save(language);
        expect(preferences.getString('orion.language'), language.storageValue);
        expect(await store.load(), language);
      }
      expect(preferences.getKeys(), {'orion.language'});
    });

    test(
      'an unknown stored value falls back to following the device',
      () async {
        for (final raw in ['fr', 'zh', 'EN', '', ' ja']) {
          final store = await openStore({'orion.language': raw});
          expect(await store.load(), isNull, reason: '"$raw"');
        }
      },
    );

    test(
      'a non-string stored value falls back to following the device',
      () async {
        for (final raw in <Object>[
          true,
          3,
          1.5,
          <String>['ja'],
        ]) {
          final store = await openStore({'orion.language': raw});
          expect(await store.load(), isNull, reason: '$raw');
        }
      },
    );

    test('save throws when SharedPreferences rejects the write', () async {
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance =
          _FailingSetValueSharedPreferencesStore();
      addTearDown(() => SharedPreferences.setMockInitialValues({}));
      final store = SharedPreferencesAppLanguageStore(
        preferences: await SharedPreferences.getInstance(),
      );

      await expectLater(store.save(AppLanguage.ja), throwsA(isA<StateError>()));
    });

    test('Reset Campaign leaves the language alone', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final language = SharedPreferencesAppLanguageStore(
        preferences: preferences,
      );
      final campaign = SharedPreferencesCampaignProgressStore(
        preferences: preferences,
        knownStages: OrionCampaign.stages,
      );

      await language.save(AppLanguage.zhHant);
      await campaign.reset();

      expect(await language.load(), AppLanguage.zhHant);
    });
  });

  group('InMemoryAppLanguageStore', () {
    test('starts empty and keeps the last saved choice', () async {
      final store = InMemoryAppLanguageStore();
      expect(await store.load(), isNull);
      await store.save(AppLanguage.ja);
      expect(await store.load(), AppLanguage.ja);
    });
  });
}
