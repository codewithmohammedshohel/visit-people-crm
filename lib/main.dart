import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:visit_people_crm/core/theme.dart';
import 'package:visit_people_crm/core/services/notification_service.dart';
import 'package:visit_people_crm/features/leads/ui/dashboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.init();
  runApp(const ProviderScope(child: VisitPeopleApp()));
}

class VisitPeopleApp extends StatelessWidget {
  const VisitPeopleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VisitPeople CRM',
      theme: AppTheme.lightTheme,
      home: const DashboardScreen(),
    );
  }
}
