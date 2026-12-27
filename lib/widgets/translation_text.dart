import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/ayah.dart';
import '../models/translation_language.dart';
import '../services/app_state.dart';

/// Nastaliq hangs its words on a slope, so it needs far more line height than
/// Latin text and reads small at the same point size.
TextStyle urduTextStyle(TextStyle base) => base.copyWith(
      fontFamily: 'NotoNastaliqUrdu',
      fontSize: (base.fontSize ?? 16) * 1.12,
      height: 2.2,
      letterSpacing: 0,
    );

/// An ayah's translation in whichever language the reader has picked.
/// [style] is the English style; Urdu derives its own from it.
class TranslationText extends StatelessWidget {
  final Ayah ayah;
  final TextStyle style;
  final TextAlign textAlign;
  final int? maxLines;

  const TranslationText({
    super.key,
    required this.ayah,
    required this.style,
    this.textAlign = TextAlign.center,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final english = appState.translationLanguage.isEnglish;
    return Text(
      !english
          ? ayah.urduText
          : appState.useSimpleTranslation
              ? ayah.simpleEnglishText
              : ayah.englishText,
      textDirection: english ? null : TextDirection.rtl,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      locale: english ? null : const Locale('ur'),
      style: english ? style : urduTextStyle(style),
    );
  }
}

/// Switches the translation between English and Urdu in one tap.
class TranslationLanguageButton extends StatelessWidget {
  const TranslationLanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 11, right: 7),
            child: Icon(Icons.translate_rounded, size: 18, color: colorScheme.onSurfaceVariant),
          ),
          for (final language in TranslationLanguage.values)
            Semantics(
              button: true,
              selected: appState.translationLanguage == language,
              label: '${language.displayName} translation',
              excludeSemantics: true,
              onTap: () => appState.setTranslationLanguage(language),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => appState.setTranslationLanguage(language),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
                  constraints: const BoxConstraints(minHeight: 42, minWidth: 64),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: appState.translationLanguage == language ? colorScheme.onSurface : Colors.transparent,
                    borderRadius: BorderRadius.circular(21),
                  ),
                  child: Text(
                    language.displayName,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: appState.translationLanguage == language ? colorScheme.surface : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
