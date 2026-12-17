import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_controller.dart';
import '../claims/offline/offline_drafts_db.dart';
import '../notifications/services/expiry_reminder_service.dart';
import 'profile_model.dart';
import 'profile_repository.dart';

// Displays and updates the policyholder profile with guaranteed sign-out access.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  String _selectedLanguage = 'fr';
  String? _hydratedProfileId;
  bool _isSaving = false;
  String? _feedbackMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  // Populates form fields once when the profile data arrives.
  void _hydrateFields(UserProfile profile) {
    if (_hydratedProfileId == profile.id) {
      return;
    }
    _hydratedProfileId = profile.id;
    _nameController.text = profile.displayName ?? '';
    _phoneController.text = profile.phone ?? '';
    _selectedLanguage = profile.preferredLanguage;
  }

  // Saves the updated profile fields to supabase.
  Future<void> _saveProfile(UserProfile profile) async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSaving = true;
      _feedbackMessage = null;
    });

    try {
      await ref
          .read(profileRepositoryProvider)
          .updateProfile(
            userId: profile.id,
            displayName: _nameController.text,
            phone: _phoneController.text,
            preferredLanguage: _selectedLanguage,
          );
      ref.invalidate(currentProfileProvider);
      if (mounted) {
        setState(() {
          _feedbackMessage = 'Profil enregistré.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _feedbackMessage = 'Impossible d’enregistrer le profil.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // Checks for unsent offline drafts before signing out.
  Future<void> _handleSignOut() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      final db = ref.read(offlineDraftsDbProvider);
      final hasUnsent = await db.hasUnsentDrafts(user.id);
      if (hasUnsent && mounted) {
        final action = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Brouillons non envoyés'),
            content: const Text(
              'Vous avez des brouillons de sinistres non transmis sur cet appareil. '
              'Souhaitez-vous les conserver pour votre prochaine connexion ou les supprimer ?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop('cancel'),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop('purge'),
                child: const Text('Supprimer'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop('keep'),
                child: const Text('Conserver'),
              ),
            ],
          ),
        );

        if (action == null || action == 'cancel') {
          return;
        }
        if (action == 'purge') {
          await db.purgeOwnerDrafts(user.id);
        }
      }
      await db.clearCachedPolicies(user.id);
    }

    await ref.read(authControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    final remindersEnabled = ref.watch(expiryRemindersEnabledProvider);
    final diagnosticsAsync = ref.watch(sqliteDiagnosticsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: Column(
        children: [
          Expanded(
            child: profileAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Impossible de charger votre profil.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => ref.invalidate(currentProfileProvider),
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (profile) {
                if (profile == null) {
                  return Center(
                    child: OutlinedButton(
                      onPressed: () => ref.invalidate(currentProfileProvider),
                      child: const Text('Réessayer'),
                    ),
                  );
                }

                _hydrateFields(profile);

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.blueGrey.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Données fictives uniquement • Aucune CIN requise',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Nom affiché',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Veuillez saisir un nom affiché.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Téléphone facultatif',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedLanguage,
                          decoration: const InputDecoration(
                            labelText: 'Langue préférée',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'fr',
                              child: Text('Français'),
                            ),
                            DropdownMenuItem(value: 'ar', child: Text('Arabe')),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() {
                                _selectedLanguage = value;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        if (_feedbackMessage != null) ...[
                          Text(_feedbackMessage!),
                          const SizedBox(height: 12),
                        ],
                        FilledButton(
                          onPressed: _isSaving
                              ? null
                              : () => _saveProfile(profile),
                          child: Text(
                            _isSaving ? 'Enregistrement...' : 'Enregistrer',
                          ),
                        ),
                        const SizedBox(height: 20),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Rappels d’échéance'),
                          subtitle: const Text(
                            'Rappels locaux à J-30 et J-7 (indicatifs uniquement, '
                            'livraison non garantie par le système).',
                          ),
                          value: remindersEnabled,
                          onChanged: (enabled) async {
                            ref
                                .read(expiryRemindersEnabledProvider.notifier)
                                .setEnabled(enabled);
                            if (!enabled) {
                              await ref
                                  .read(expiryReminderServiceProvider)
                                  .cancelAll();
                            }
                          },
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await ref
                                  .read(expiryReminderServiceProvider)
                                  .scheduleTestNotificationInFiveSeconds();
                              if (!context.mounted) {
                                return;
                              }
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Notification de test programmée dans 5 secondes.'
                                        : 'Permission de notification refusée par le système.',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.notifications_active_outlined),
                            label: const Text('Tester une notification (5 s)'),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Diagnostic cache local (SQLite)',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => ref.invalidate(
                                        sqliteDiagnosticsProvider,
                                      ),
                                      child: const Text('Actualiser'),
                                    ),
                                  ],
                                ),
                                diagnosticsAsync.when(
                                  loading: () => const Text('Chargement...'),
                                  error: (err, _) => Text('Erreur : $err'),
                                  data: (diag) => Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        diag.lastError == null
                                            ? 'Statut : Initialisé'
                                            : 'Erreur : ${diag.lastError}',
                                      ),
                                      Text(
                                        'Compte : ${(Supabase.instance.client.auth.currentUser?.id ?? 'aucun').substring(0, (Supabase.instance.client.auth.currentUser?.id.length ?? 0) >= 8 ? 8 : (Supabase.instance.client.auth.currentUser?.id.length ?? 0))}',
                                      ),
                                      Text(
                                        'Contrats en cache : ${diag.cachedPoliciesCount}',
                                      ),
                                      Text(
                                        'Brouillons locaux : ${diag.localDraftsCount}',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _handleSignOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Se déconnecter'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
