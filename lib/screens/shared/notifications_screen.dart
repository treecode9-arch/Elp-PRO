import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../models/notification.dart';
import '../../services/notification_service.dart';
import '../../utils/helpers.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = context.read<AppState>().userId;
    final notifService = NotificationService();
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      appBar: isWide ? null : AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () => notifService.markAllAsRead(userId),
            child: const Text('Tout lire'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(context, notifService, userId),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('notifications')
            .where('userId', isEqualTo: userId)
            .orderBy('createdAt', descending: true)
            .limit(50)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'Aucune notification',
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final notif = AppNotification.fromFirestore(docs[index]);

              final notifColor = _getNotifColor(notif.type);
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: notif.isRead
                      ? Colors.grey[200]
                      : notifColor.withOpacity(0.1),
                  child: Icon(
                    _getNotifIcon(notif.type),
                    color: notif.isRead ? Colors.grey : notifColor,
                    size: 20,
                  ),
                ),
                title: Text(
                  notif.title,
                  style: TextStyle(
                    fontWeight: notif.isRead
                        ? FontWeight.normal
                        : FontWeight.bold,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notif.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatDate(notif.createdAt),
                      style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                    ),
                  ],
                ),
                isThreeLine: true,
                tileColor: notif.isRead ? null : Colors.blue.withOpacity(0.04),
                onTap: () {
                  if (!notif.isRead) {
                    notifService.markAsRead(notif.id);
                  }
                },
              );
            },
          );
        },
              ),
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopHeader(BuildContext context, NotificationService notifService, String userId) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 16, 16, 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Notifications',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          TextButton(
            onPressed: () => notifService.markAllAsRead(userId),
            child: const Text('Tout lire'),
          ),
        ],
      ),
    );
  }

  Color _getNotifColor(String type) {
    switch (type) {
      case 'produit_approuve':
      case 'commande_delivered':
        return Colors.green;
      case 'produit_en_attente':
        return Colors.orange;
      case 'produit_rejete':
      case 'produit_supprime':
      case 'commande_failed':
        return Colors.red;
      default:
        return Colors.blue;
    }
  }

  IconData _getNotifIcon(String type) {
    switch (type) {
      case 'commande_new':
      case 'commande_creee':
      case 'commande_disponible':
        return Icons.add_circle;
      case 'commande_taken':
        return Icons.person;
      case 'commande_delivered':
        return Icons.check_circle;
      case 'commande_failed':
        return Icons.error;
      case 'assignment':
        return Icons.group_add;
      case 'produit_en_attente':
        return Icons.pending_actions;
      case 'produit_approuve':
        return Icons.verified;
      case 'produit_rejete':
        return Icons.cancel_outlined;
      case 'produit_supprime':
        return Icons.delete_outline;
      default:
        return Icons.notifications;
    }
  }
}
