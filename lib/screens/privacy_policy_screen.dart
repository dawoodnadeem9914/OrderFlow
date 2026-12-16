import 'package:flutter/material.dart';

/// The OrderFlow privacy policy, readable inside the app.
/// The same text is in web/privacy.html (the public link for Google Play).
/// Before publishing, replace [contactEmail] with a real email address.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const contactEmail = 'captaindawood12@gmail.com';
  static const lastUpdated = '12 December 2026';

  static const sections = <(String, String)>[
    (
      'Who we are',
      'OrderFlow is an app that helps small businesses manage orders, '
          'stock, customers and invoices, and lets customers order from '
          'those businesses. This policy explains what information the app '
          'keeps and why.',
    ),
    (
      'Information we collect',
      '• Account: your email address and password (the password is stored '
          'encrypted and nobody can read it).\n'
          '• Customers: your name, phone number, delivery address and, if you '
          'add one, a profile picture.\n'
          '• Businesses: business name, logo, pickup address, delivery '
          'settings, products, product pictures, customers, orders, invoices '
          'and stock history.\n'
          '• Orders: what was ordered, prices, payment method and status, '
          'pickup or delivery and the delivery address.\n'
          '• Notifications about your orders and shop.',
    ),
    (
      'How we use it',
      '• To run your account and show you your own data.\n'
          '• To send each order to the shop you ordered from, so it can '
          'prepare and deliver it.\n'
          '• To show reports, invoices and stock alerts to business owners.\n'
          'We do not sell your information, show advertising or use it for '
          'tracking.',
    ),
    (
      'Who can see it',
      '• A shop can see the name, phone number and address of customers who '
          'order from it or who it adds itself, and the orders placed with it.\n'
          '• A shop cannot see other shops\' customers or orders.\n'
          '• Customers can see their own details and orders only.\n'
          '• Products, prices, shop names and logos of shops listed in the '
          'marketplace are visible to all customers.',
    ),
    (
      'Where it is stored',
      'Data is stored with Supabase, our database and file storage '
          'provider, protected by security rules so each person can only '
          'reach the data they are allowed to see. Data is sent over '
          'encrypted connections (HTTPS).',
    ),
    (
      'How long we keep it',
      'We keep your information while your account exists. Shops keep sales '
          'records (orders and invoices) for their own bookkeeping.',
    ),
    (
      'Deleting your account',
      'You can delete your account at any time inside the app:\n'
          '• Customers: Profile → Delete my account. Your login, saved '
          'details, cart, alerts and picture are deleted. Shops keep their '
          'own records of your past orders.\n'
          '• Businesses: Shop settings → Delete my account. The business and '
          'all of its data are deleted.\n'
          'You can also ask us to delete it by email.',
    ),
    (
      'Your rights',
      'You can see and correct your details in the app at any time, and '
          'ask us for a copy of your information or for it to be deleted. '
          'We handle personal data in line with Malaysia\'s Personal Data '
          'Protection Act 2010 (PDPA).',
    ),
    (
      'Children',
      'OrderFlow is not meant for children under 13 and we do not knowingly '
          'collect their information.',
    ),
    (
      'Changes to this policy',
      'If we change this policy we will update the date at the top and, for '
          'important changes, tell you in the app.',
    ),
    (
      'Contact',
      'Questions or requests: $contactEmail',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy policy')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 40),
            children: [
              const Text(
                'OrderFlow Privacy Policy',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Last updated: $lastUpdated',
                style: TextStyle(color: Color(0xFF5A6B80)),
              ),
              const SizedBox(height: 20),
              for (final (title, body) in sections) ...[
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(body, style: const TextStyle(height: 1.5)),
                const SizedBox(height: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
