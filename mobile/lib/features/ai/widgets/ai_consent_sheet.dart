import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/ai_assistant_service.dart';

// Shows an explicit consent sheet before sending redacted text to ai.
Future<bool> showAiConsentSheet(BuildContext context, WidgetRef ref) async {
  final accepted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _AiConsentSheet(),
  );
  return accepted == true;
}

class _AiConsentSheet extends ConsumerStatefulWidget {
  const _AiConsentSheet();

  @override
  ConsumerState<_AiConsentSheet> createState() => _AiConsentSheetState();
}

class _AiConsentSheetState extends ConsumerState<_AiConsentSheet> {
  bool _accepted = false;

  @override
  Widget build(BuildContext context) {
    final quotaAsync = ref.watch(aiQuotaProvider);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Assistance IA optionnelle',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            const Text(
              'Le texte envoyé est préalablement masqué (e-mails, téléphones, '
              'CIN) puis transmis à Cloudflare Workers AI uniquement pour '
              'produire une suggestion indicative. Aucun texte brut n’est '
              'conservé dans les journaux et le résultat n’a aucune valeur '
              'contractuelle.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            quotaAsync.when(
              loading: () => const Text('Vérification du quota...'),
              error: (_, __) => const Text('Quota : 3 requêtes max / jour'),
              data: (remaining) => Text(
                '$remaining / $userDailyAiLimit requêtes IA restantes aujourd’hui',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _accepted,
              onChanged: (v) => setState(() => _accepted = v ?? false),
              title: const Text(
                'J’accepte l’envoi de ces informations minimisées pour cette assistance optionnelle.',
                style: TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Annuler'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _accepted
                        ? () => Navigator.of(context).pop(true)
                        : null,
                    child: const Text('Continuer avec l’IA'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
