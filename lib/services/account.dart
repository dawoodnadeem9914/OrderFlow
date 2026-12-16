import 'package:flutter/material.dart';

import 'db.dart';
import 'images.dart';
import '../utils.dart';

/// "Delete my account" (required by Google Play for apps with accounts).
///
/// Asks the user to type DELETE, removes their pictures from storage,
/// then deletes the account on the server and signs out.
Future<void> confirmDeleteAccount(
  BuildContext context, {
  required bool isOwner,
}) async {
  final controller = TextEditingController();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Color(0xFFD64545),
          size: 36,
        ),
        title: const Text('Delete your account?'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isOwner
                    ? 'This permanently deletes your business and everything '
                        'in it: products, customers, orders, invoices, stock '
                        'history and pictures. Your shop disappears from the '
                        'marketplace. This cannot be undone.'
                    : 'This permanently deletes your login, saved details, '
                        'cart, alerts and picture. Shops you ordered from keep '
                        'their own sales records of your past orders. '
                        'This cannot be undone.',
              ),
              const SizedBox(height: 16),
              const Text(
                'Type DELETE to confirm:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) => setDialogState(() {}),
                decoration: const InputDecoration(hintText: 'DELETE'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD64545),
            ),
            onPressed: controller.text.trim().toUpperCase() == 'DELETE'
                ? () => Navigator.pop(dialogContext, true)
                : null,
            child: const Text('Delete forever'),
          ),
        ],
      ),
    ),
  );

  controller.dispose();
  if (confirmed != true || !context.mounted) return;

  // Small "please wait" box while deleting
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          CircularProgressIndicator(),
          SizedBox(width: 18),
          Expanded(child: Text('Deleting your account...')),
        ],
      ),
    ),
  );

  try {
    // 1. Pictures first (the database cannot remove storage files)
    if (isOwner) {
      final business = await Db.myBusiness();
      await ImageService.delete(business['logo_path'] as String?);
      for (final product in await Db.products()) {
        await ImageService.delete(product.imagePath);
      }
    } else {
      final profile = await Db.myCustomerProfile();
      await ImageService.delete(profile?['avatar_path'] as String?);
    }

    // 2. Account and data
    await Db.deleteMyAccount();

    // 3. Close "please wait" and any open pages, then sign out
    //    (the app goes back to the login page)
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true)
          .popUntil((route) => route.isFirst);
    }
    await Db.signOutAfterDelete();
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // close "please wait"
      toast(context, Db.errorMessage(e));
    }
  }
}
