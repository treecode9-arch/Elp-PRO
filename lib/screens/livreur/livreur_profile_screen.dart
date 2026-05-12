import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../config/app_constants.dart';
import '../../services/partenaire_service.dart';
import '../../models/partenaire.dart';

class LivreurProfileScreen extends StatelessWidget {
  const LivreurProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final user = appState.currentUser;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
      children: [
        const SizedBox(height: 8),
        // Avatar + name
        Center(
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person, size: 40, color: AppColors.primary),
              ),
              const SizedBox(height: 12),
              Text(
                user?.displayName ?? 'Livreur',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41),
              ),
              const SizedBox(height: 2),
              Text(
                user?.email ?? '',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, color: AppColors.tertiaryLabel),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Info section
        _sectionLabel('INFORMATIONS'),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _infoRow(Icons.phone_outlined, 'Téléphone', user?.phone ?? '—'),
              const Divider(height: 0.5, thickness: 0.5, indent: 56),
              StreamBuilder<List<Partenaire>>(
                stream: PartenaireService().getActivePartenaires(),
                builder: (context, snap) {
                  final all = snap.data ?? const <Partenaire>[];
                  final assigned = appState.partenaireIds;
                  final names = all.where((p) => assigned.contains(p.id)).map((p) => p.name).toList();
                  return _infoRow(Icons.business_outlined, 'Partenaire(s)', names.isEmpty ? '—' : names.join(', '));
                },
              ),
              _infoRow(Icons.badge_outlined, 'Rôle', user?.role.name ?? 'livreur'),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Actions section
        _sectionLabel('COMPTE'),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_outlined, color: AppColors.primary),
                  title: const Text('Notifications', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.quaternaryLabel),
                  onTap: () => Navigator.pushNamed(context, '/notifications'),
                ),
                const Divider(height: 0.5, thickness: 0.5),
                ListTile(
                  leading: const Icon(Icons.help_outline, color: AppColors.primary),
                  title: const Text('Aide & support', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.quaternaryLabel),
                  onTap: () {},
                ),
                const Divider(height: 0.5, thickness: 0.5),
                ListTile(
                  leading: const Icon(Icons.logout, color: AppColors.error),
                  title: const Text('Déconnexion', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.error)),
                onTap: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Déconnexion'),
                      content: const Text('Voulez-vous vous déconnecter ?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Annuler'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Déconnexion', style: TextStyle(color: AppColors.error)),
                        ),
                      ],
                    ),
                  );
                  if (confirm != true) return;
                  await appState.signOut();
                  if (!context.mounted) return;
                  Navigator.pushReplacementNamed(context, '/login');
                },
              ),
            ],
          ),
        ),
        ),
      ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.tertiaryLabel,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.tertiaryLabel),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.quaternaryLabel),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
