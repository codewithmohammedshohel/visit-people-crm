import 'package:drift/drift.dart';

// Drift Table Definition for Lead
class Leads extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get contactPersonName => text()();
  TextColumn get businessName => text()();
  TextColumn get phoneNumber => text()();
  TextColumn get email => text().nullable()();
  TextColumn get address => text()();
  TextColumn get category => text()(); // Restaurant, Grocery, etc.
  RealColumn get lat => real().nullable()();
  RealColumn get lng => real().nullable()();
  TextColumn get pipelineStage => text().withDefault(const Constant('New Visit'))();
  DateTimeColumn get nextFollowUp => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
