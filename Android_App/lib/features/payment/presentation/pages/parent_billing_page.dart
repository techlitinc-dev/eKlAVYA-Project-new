import 'package:material_ui/material_ui.dart';
import 'subscription_page.dart';

/// Parent billing hub page (`Task 13.3`) backed by [SubscriptionPage].
class ParentBillingPage extends StatelessWidget {
  const ParentBillingPage({super.key});

  @override
  Widget build(BuildContext context) => const SubscriptionPage();
}
