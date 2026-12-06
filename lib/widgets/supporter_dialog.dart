import 'package:flutter/material.dart';

import '../services/platform_helper.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

const String kYooMoneyFundraiseUrl = 'https://yoomoney.ru/fundraise/1LP6PQKIMJN.261125';

class SupporterDialog extends StatefulWidget {
  final bool isRu;
  final bool alreadyUnlocked;
  final String currentKind;
  final Future<void> Function(String kind) onUnlock;

  const SupporterDialog({
    super.key,
    required this.isRu,
    required this.alreadyUnlocked,
    required this.currentKind,
    required this.onUnlock,
  });

  @override
  State<SupporterDialog> createState() => _SupporterDialogState();
}

class _SupporterDialogState extends State<SupporterDialog> {
  String _selectedPreset = '300 ₽';

  @override
  Widget build(BuildContext context) {
    final isRu = widget.isRu;
    final presets = isRu
        ? const ['150 ₽', '300 ₽', '500 ₽', 'Своя сумма']
        : const ['150 ₽', '300 ₽', '500 ₽', 'Custom'];

    return Dialog(
      backgroundColor: AppColors.cardElevated,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.amber.withValues(alpha: 0.45)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.amber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.amber.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: AppColors.amber,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isRu
                              ? 'Семейный Плюс · На доверии'
                              : 'Family Plus · Pay What You Want',
                          style: const TextStyle(
                            color: AppColors.textTitle,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.alreadyUnlocked
                              ? (isRu
                                  ? 'Полная коллекция открыта для всей семьи ✨'
                                  : 'Full collection unlocked for your whole family ✨')
                              : (isRu
                                  ? 'Один раз — навсегда, без подписок и рекламы'
                                  : 'One-time support — no subscriptions, no ads'),
                          style: const TextStyle(
                            color: AppColors.emerald,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMeta),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FrostedCard(
                padding: const EdgeInsets.all(14),
                borderColor: AppColors.cyan.withValues(alpha: 0.25),
                child: Text(
                  isRu
                      ? 'Мы верим в людей и искренне желаем вашей семье добра, уюта и тепла на кухне. '
                          'Первые 50 рецептов в книге вашей семьи — всегда бесплатно.\n\n'
                          'Донат «Семейный Плюс» на доверии открывает на всех устройствах семьи:\n'
                          '• 💸 Скидку до 30% в меню и списке покупок (умные замены без потери вкуса)\n'
                          '• 📋 Импорт текстовых рецептов с фото (копипастом и из буфера)\n'
                          '• 🧵 Импорт рецептов напрямую из веток Threads\n'
                          '• 📚 Кулинарную книгу более 50 рецептов без ограничений\n\n'
                          'Если приложение экономит вам время и бюджет — поддержите проект любой комфортной суммой. '
                          'А если сейчас непростой период — просто откройте всё с улыбкой, думая о нас 💛'
                      : 'We believe in people and wish your family warmth and peace in the kitchen. '
                          'Your first 50 family recipes are always free.\n\n'
                          'Pay-What-You-Want «Family Plus» unlocks across all family devices:\n'
                          '• 💸 Up to 30% grocery budget savings (smart swaps without losing flavor)\n'
                          '• 📋 Text + photo copy-paste recipe import (including clipboard images)\n'
                          '• 🧵 Direct recipe import from Threads branches\n'
                          '• 📚 Unlimited family cookbook beyond 50 recipes\n\n'
                          'If this app saves your time and budget — support it with any amount that feels right. '
                          'And if times are tight right now — unlock everything freely with a warm smile 💛',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    height: 1.48,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isRu
                    ? 'Комфортный ориентир для перевода через ЮMoney:'
                    : 'Suggested one-time support via YooMoney:',
                style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in presets)
                    FilterChipPill(
                      label: preset,
                      active: _selectedPreset == preset,
                      onTap: () => setState(() => _selectedPreset = preset),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    await PlatformHelper.openExternalUrl(kYooMoneyFundraiseUrl);
                    await widget.onUnlock('donated');
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emerald,
                    foregroundColor: const Color(0xFF06130E),
                    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.favorite_rounded, size: 18),
                  label: Text(
                    isRu
                        ? 'Поддержать через ЮMoney ($_selectedPreset)'
                        : 'Support via YooMoney ($_selectedPreset)',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await widget.onUnlock('smile');
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.amber,
                    side: BorderSide(color: AppColors.amber.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Text('😊', style: TextStyle(fontSize: 16)),
                  label: Text(
                    isRu
                        ? 'Сейчас непростой период — открыть с улыбкой'
                        : 'Tight budget right now — unlock with a smile',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
