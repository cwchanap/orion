import '../models/game_models.dart';
import 'l10n.dart';

extension CharacterText on Character {
  /// Full roster name with epithet, used on the character sheet.
  String fullName(AppLocalizations l10n) => switch (this) {
    Character.hikari => l10n.characterHikariFullName,
    Character.jin => l10n.characterJinFullName,
    Character.akane => l10n.characterAkaneFullName,
    Character.ren => l10n.characterRenFullName,
    Character.elena => l10n.characterElenaFullName,
    Character.shiori => l10n.characterShioriFullName,
    Character.rin => l10n.characterRinFullName,
    Character.kaito => l10n.characterKaitoFullName,
    Character.sayo => l10n.characterSayoFullName,
    Character.tetsuo => l10n.characterTetsuoFullName,
    Character.haruto => l10n.characterHarutoFullName,
    Character.mio => l10n.characterMioFullName,
  };

  /// Full name without the epithet ("Hikari Amatsu"), for cards too narrow
  /// for [fullName]. Each language owns its own wording instead of cutting the
  /// full name at a comma.
  String nameWithoutEpithet(AppLocalizations l10n) => switch (this) {
    Character.hikari => l10n.characterHikariPlainName,
    Character.jin => l10n.characterJinPlainName,
    Character.akane => l10n.characterAkanePlainName,
    Character.ren => l10n.characterRenPlainName,
    Character.elena => l10n.characterElenaPlainName,
    Character.shiori => l10n.characterShioriPlainName,
    Character.rin => l10n.characterRinPlainName,
    Character.kaito => l10n.characterKaitoPlainName,
    Character.sayo => l10n.characterSayoPlainName,
    Character.tetsuo => l10n.characterTetsuoPlainName,
    Character.haruto => l10n.characterHarutoPlainName,
    Character.mio => l10n.characterMioPlainName,
  };

  /// Short given-name label for rosters and docks.
  String displayName(AppLocalizations l10n) => switch (this) {
    Character.hikari => l10n.characterHikariShortName,
    Character.jin => l10n.characterJinShortName,
    Character.akane => l10n.characterAkaneShortName,
    Character.ren => l10n.characterRenShortName,
    Character.elena => l10n.characterElenaShortName,
    Character.shiori => l10n.characterShioriShortName,
    Character.rin => l10n.characterRinShortName,
    Character.kaito => l10n.characterKaitoShortName,
    Character.sayo => l10n.characterSayoShortName,
    Character.tetsuo => l10n.characterTetsuoShortName,
    Character.haruto => l10n.characterHarutoShortName,
    Character.mio => l10n.characterMioShortName,
  };

  /// One-line combat role shared by the Camp roster and character sheet.
  String role(AppLocalizations l10n) => switch (this) {
    Character.hikari => l10n.characterHikariRole,
    Character.jin => l10n.characterJinRole,
    Character.akane => l10n.characterAkaneRole,
    Character.ren => l10n.characterRenRole,
    Character.elena => l10n.characterElenaRole,
    Character.shiori => l10n.characterShioriRole,
    Character.rin => l10n.characterRinRole,
    Character.kaito => l10n.characterKaitoRole,
    Character.sayo => l10n.characterSayoRole,
    Character.tetsuo => l10n.characterTetsuoRole,
    Character.haruto => l10n.characterHarutoRole,
    Character.mio => l10n.characterMioRole,
  };

  String bio(AppLocalizations l10n) => switch (this) {
    Character.hikari => l10n.characterHikariBio,
    Character.jin => l10n.characterJinBio,
    Character.akane => l10n.characterAkaneBio,
    Character.ren => l10n.characterRenBio,
    Character.elena => l10n.characterElenaBio,
    Character.shiori => l10n.characterShioriBio,
    Character.rin => l10n.characterRinBio,
    Character.kaito => l10n.characterKaitoBio,
    Character.sayo => l10n.characterSayoBio,
    Character.tetsuo => l10n.characterTetsuoBio,
    Character.haruto => l10n.characterHarutoBio,
    Character.mio => l10n.characterMioBio,
  };

  /// Working skill name shown for [Character.signature] in the UI.
  String signatureName(AppLocalizations l10n) => switch (this) {
    Character.hikari => l10n.characterHikariSignature,
    Character.jin => l10n.characterJinSignature,
    Character.akane => l10n.characterAkaneSignature,
    Character.ren => l10n.characterRenSignature,
    Character.elena => l10n.characterElenaSignature,
    Character.shiori => l10n.characterShioriSignature,
    Character.rin => l10n.characterRinSignature,
    Character.kaito => l10n.characterKaitoSignature,
    Character.sayo => l10n.characterSayoSignature,
    Character.tetsuo => l10n.characterTetsuoSignature,
    Character.haruto => l10n.characterHarutoSignature,
    Character.mio => l10n.characterMioSignature,
  };
}
