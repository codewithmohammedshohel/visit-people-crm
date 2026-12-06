import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

class PhoneUtils {
  static String normalizeBDNumber(String number) {
    // Basic logic to convert 017... to 88017...
    if (number.startsWith('01') && number.length == 11) {
      return '88$number';
    }
    return number;
  }

  static Future<void> launchWhatsApp(String phone, String template) async {
    final cleanPhone = normalizeBDNumber(phone);
    final url = Uri.parse("https://wa.me/$cleanPhone?text=${Uri.encodeComponent(template)}");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  static Future<void> dialNumber(String phone) async {
    final url = Uri.parse("tel:$phone");
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }
}
