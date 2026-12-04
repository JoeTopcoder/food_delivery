import 'package:material_ui/material_ui.dart';
import '../../../screens/restaurant/marketing/restaurant_loyalty_screen.dart';

/// Wraps the existing loyalty screen inside the web layout.
class WebLoyaltyPage extends StatelessWidget {
  const WebLoyaltyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const RestaurantLoyaltyScreen();
  }
}
