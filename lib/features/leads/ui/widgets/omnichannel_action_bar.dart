import 'package:flutter/material.dart';
import '../../../core/utils/phone_utils.dart';

class OmnichannelActionBar extends StatelessWidget {
  final String phone;
  final String businessName;
  final double lat;
  final double lng;

  const OmnichannelActionBar({
    super.key,
    required this.phone,
    required this.businessName,
    required this.lat,
    required this.lng,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.grey.shade300, blurRadius: 4)],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildActionButton(Icons.call, "Call", () => PhoneUtils.dialNumber(phone)),
          _buildActionButton(Icons.message, "WhatsApp", () => PhoneUtils.launchWhatsApp(phone, "Hi, I am from VisitPeople...")),
          _buildActionButton(Icons.navigation, "Map", () {
             // Navigation logic
          }),
        ],
      ),
    );
  }

  Widget _buildActionButton(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, color: Colors.blue.shade900), Text(label, style: const TextStyle(fontSize: 12))],
      ),
    );
  }
}
