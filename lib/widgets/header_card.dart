import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';

/// Who is signed in, and the way out.
class HeaderCard extends StatelessWidget implements PreferredSizeWidget {
  final String name;
  final String title;
  final String department;

  const HeaderCard({super.key, required this.name, required this.title, required this.department});

  /// From the signed-in account
  factory HeaderCard.me() {
    final me = Supabase.instance.client.auth.currentUser?.userMetadata ?? {};
    return HeaderCard(name: me['name'] ?? 'Staff member', title: me['title'] ?? '', department: me['dept'] ?? '');
  }

  @override
  Size get preferredSize => const Size.fromHeight(76);

  Future<void> _signOut(BuildContext context) async {
    final sure = await confirm(
      context,
      title: 'Sign out?',
      text: 'You need your phone number and password to sign in again.',
      action: 'Sign out',
    );
    if (!sure) return;
    await Supabase.instance.client.auth.signOut();
    if (context.mounted) Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false);
  }

  @override
  Widget build(BuildContext context) => AppBar(
        toolbarHeight: 76,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: Theme.of(context).textTheme.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              [title, department].where((part) => part.isNotEmpty).join(', '),
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: Brand.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded, color: Brand.muted),
            onPressed: () => _signOut(context),
          ),
          const SizedBox(width: 8),
        ],
      );
}
