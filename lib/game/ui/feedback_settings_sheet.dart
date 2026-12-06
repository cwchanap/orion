import 'package:flutter/material.dart';

import '../feedback/feedback_preferences.dart';
import '../l10n/app_language.dart';
import '../l10n/l10n.dart';
import 'orion_primary_button.dart';
import 'orion_scroll_view.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

class FeedbackSettingsResult {
  const FeedbackSettingsResult({
    required this.preferences,
    this.resetCampaignRequested = false,
  });

  final FeedbackPreferences preferences;
  final bool resetCampaignRequested;
}

/// Self-contained settings sheet for the language choice, the three persisted
/// feedback toggles and the first-mission tutorial replay action.
///
/// Owns only a local draft of the preferences and pops the final value when
/// Done is tapped. Persistence, platform feedback calls, and the tutorial
/// store live in the page, never here — replay is a plain async callback.
/// The language is the exception to the draft: a tap applies at once through
/// [onLanguageChanged] (the app persists it and rebuilds in that language
/// while the sheet stays open), and the sheet only mirrors the selection.
class FeedbackSettingsSheet extends StatefulWidget {
  const FeedbackSettingsSheet({
    super.key,
    required this.initialPreferences,
    required this.reduceMotion,
    this.language = AppLanguage.en,
    this.onLanguageChanged,
    this.onReplayTutorial,
  });

  final FeedbackPreferences initialPreferences;
  final bool reduceMotion;

  /// The language selected when the sheet opens.
  final AppLanguage language;

  /// Invoked on every Language chip tap, before Done.
  final ValueChanged<AppLanguage>? onLanguageChanged;

  /// Invoked once per Replay Tutorial tap; null (or an already-confirmed
  /// replay) keeps the action disabled. The page owns whatever the callback
  /// persists.
  final Future<void> Function()? onReplayTutorial;

  @override
  State<FeedbackSettingsSheet> createState() => _FeedbackSettingsSheetState();
}

class _FeedbackSettingsSheetState extends State<FeedbackSettingsSheet> {
  late FeedbackPreferences _draft = widget.initialPreferences;
  late AppLanguage _language = widget.language;
  bool _isReplayInFlight = false;
  bool _isReplayConfirmed = false;

  Future<void> _replayTutorial() async {
    if (_isReplayInFlight ||
        _isReplayConfirmed ||
        widget.onReplayTutorial == null) {
      return;
    }
    setState(() => _isReplayInFlight = true);
    try {
      await widget.onReplayTutorial!();
      if (mounted) {
        setState(() => _isReplayConfirmed = true);
      }
    } catch (_) {
      // Replay request failed; leave the action enabled for another attempt.
    } finally {
      if (mounted) {
        setState(() => _isReplayInFlight = false);
      }
    }
  }

  void _selectLanguage(AppLanguage language) {
    setState(() => _language = language);
    widget.onLanguageChanged?.call(language);
  }

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    // The row reads disabled unless the page supplied a callback and no
    // replay is in flight or already confirmed.
    final canReplay =
        widget.onReplayTutorial != null &&
        !_isReplayInFlight &&
        !_isReplayConfirmed;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: OrionSurface(
          role: OrionSurfaceRole.sheet,
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: OrionScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: OrionTitle(
                          l10n.settingsTitle,
                          color: uiTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ListTile(
                        title: Text(l10n.settingsLanguage),
                        trailing: const Icon(Icons.translate_rounded),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Row(
                          children: [
                            for (final language in AppLanguage.values) ...[
                              if (language != AppLanguage.values.first)
                                const SizedBox(width: 6),
                              Expanded(
                                child: _LanguageChip(
                                  language: language,
                                  selected: language == _language,
                                  onTap: () => _selectLanguage(language),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      SwitchListTile(
                        title: Text(l10n.settingsSoundEffects),
                        value: _draft.soundEffectsEnabled,
                        onChanged: (enabled) {
                          setState(() {
                            _draft = _draft.copyWith(
                              soundEffectsEnabled: enabled,
                            );
                          });
                        },
                      ),
                      SwitchListTile(
                        title: Text(l10n.settingsMusic),
                        value: _draft.musicEnabled,
                        onChanged: (enabled) {
                          setState(() {
                            _draft = _draft.copyWith(musicEnabled: enabled);
                          });
                        },
                      ),
                      SwitchListTile(
                        title: Text(l10n.settingsHaptics),
                        value: _draft.hapticsEnabled,
                        onChanged: (enabled) {
                          setState(() {
                            _draft = _draft.copyWith(hapticsEnabled: enabled);
                          });
                        },
                      ),
                      ListTile(
                        title: Text(l10n.settingsReducedMotion),
                        subtitle: Text(
                          widget.reduceMotion
                              ? l10n.settingsReducedMotionFollowsOn
                              : l10n.settingsReducedMotionFollowsOff,
                        ),
                        // Informational only: reduced motion follows the system
                        // MediaQuery setting and is not persisted. A plain ListTile
                        // with a status icon avoids the disabled-switch look.
                        trailing: Semantics(
                          label: widget.reduceMotion
                              ? l10n.settingsReducedMotionSemanticsOn
                              : l10n.settingsReducedMotionSemanticsOff,
                          child: Icon(
                            widget.reduceMotion
                                ? Icons.check_circle_outline
                                : Icons.radio_button_unchecked,
                          ),
                        ),
                      ),
                      ListTile(
                        title: Text(l10n.settingsReplayTutorial),
                        subtitle: _isReplayConfirmed
                            ? Text(l10n.settingsReplayTutorialConfirmed)
                            : null,
                        enabled: canReplay,
                        onTap: canReplay ? _replayTutorial : null,
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          l10n.resetCampaignWarning,
                          style: OrionTypography.prose(
                            context,
                            size: 10,
                            color: uiTheme.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: OrionPrimaryButton(
                  label: l10n.settingsResetCampaign,
                  icon: Icons.restart_alt,
                  variant: OrionButtonVariant.danger,
                  height: 48,
                  onPressed: () => Navigator.of(context).pop(
                    FeedbackSettingsResult(
                      preferences: _draft,
                      resetCampaignRequested: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: OrionPrimaryButton(
                  label: l10n.settingsDone,
                  icon: Icons.done,
                  height: 48,
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(FeedbackSettingsResult(preferences: _draft)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One language choice. The label is the language's own name, set with its
/// own locale so Han glyphs take the matching regional shapes.
class _LanguageChip extends StatelessWidget {
  const _LanguageChip({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final accent = selected ? uiTheme.systemCyan : uiTheme.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? uiTheme.systemCyan.withValues(alpha: 0.18)
            : uiTheme.textPrimary.withValues(alpha: 0.06),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected
                ? uiTheme.systemCyan
                : uiTheme.textPrimary.withValues(alpha: 0.2),
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 42,
            child: Center(
              // Scales down instead of overflowing at large text sizes.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  language.label,
                  locale: language.locale,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
