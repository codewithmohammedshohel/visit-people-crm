import 'package:flutter/material.dart';

enum BusinessCategory {
  restaurant('Restaurant', Icons.restaurant, Color(0xFFEA580C)),
  grocery('Grocery', Icons.shopping_basket_outlined, Color(0xFF16A34A)),
  pharmacy('Pharmacy', Icons.medical_services_outlined, Color(0xFF2563EB)),
  retail('Retail', Icons.storefront_outlined, Color(0xFF7C3AED)),
  other('Other', Icons.business_outlined, Color(0xFF475467));

  final String label;
  final IconData icon;
  final Color color;

  const BusinessCategory(this.label, this.icon, this.color);

  static BusinessCategory fromString(String value) {
    for (final category in BusinessCategory.values) {
      if (category.label.toLowerCase() == value.toLowerCase()) return category;
    }
    return BusinessCategory.other;
  }
}

const List<String> kPackageOptions = [
  'Restaurant ERP',
  'Grocery POS',
  'Pharmacy POS',
];
