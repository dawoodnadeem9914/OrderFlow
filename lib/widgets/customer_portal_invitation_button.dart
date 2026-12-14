import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/db.dart';
import '../utils.dart';

class CustomerPortalInvitationButton extends StatefulWidget {
  final String customerId;
  final String customerName;

  const CustomerPortalInvitationButton({
    super.key,
    required this.customerId,
    required this.customerName,
  });

  @override
  State<CustomerPortalInvitationButton> createState() =>
      _CustomerPortalInvitationButtonState();
}

class _CustomerPortalInvitationButtonState
    extends State<CustomerPortalInvitationButton> {
  bool _creating = false;

  Future<void> _createInvitation() async {
    if (_creating) return;

    setState(() => _creating = true);

    try {
      final token = await Db.createCustomerPortalInvitation(
        widget.customerId,
      );

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.verified_user_outlined, color: Color(0xFF0F9D8A)),
              SizedBox(width: 10),
              Expanded(child: Text('Invitation created')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Share this invitation token privately with '
                '${widget.customerName}.',
              ),
              const SizedBox(height: 16),
              SelectableText(
                token,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'This invitation expires after 7 days and can only be used once.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: token));
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                if (mounted) {
                  toast(context, 'Invitation token copied.');
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy token'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) {
        toast(context, 'Could not create invitation: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _creating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: _creating ? null : _createInvitation,
        icon: _creating
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.mail_outline_rounded),
        label: Text(
          _creating ? 'Creating invitation...' : 'Invite to Customer Portal',
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF0F9D8A),
          side: const BorderSide(color: Color(0xFF0F9D8A)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
