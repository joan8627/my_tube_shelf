import 'package:flutter/material.dart';

class OnboardingDialog extends StatelessWidget {
  final VoidCallback onDismiss;

  const OnboardingDialog({super.key, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sign in once. Then forget about it.',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'This app is free and built to avoid repeated YouTube logins. Some trade-offs exist by design:',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: Colors.grey[300]),
              ),
              const SizedBox(height: 20),
              _buildFeatureRow(
                context,
                icon: Icons.lock_outline,
                title: 'One-time sign-in',
                description:
                    'Refresh only when you add or remove subscriptions.',
              ),
              const SizedBox(height: 16),
              _buildFeatureRow(
                context,
                icon: Icons.tv,
                title: '15 latest public videos per channel',
                description: 'Paid videos and Shorts may not appear.',
              ),
              const SizedBox(height: 16),
              _buildFeatureRow(
                context,
                icon: Icons.bolt,
                title: 'Lightweight & reliable',
                description: 'Fewer logins, less hassle, and better privacy.',
              ),
              const SizedBox(height: 20),
              Text(
                'Just a free, ad-free tool to help you organize YouTube :)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey[400],
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: onDismiss,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Sounds good'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 24, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: Colors.grey[400]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
