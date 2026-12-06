import 'package:drift/drift.dart';

class Leads extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get contactPersonName => text().withDefault(const Constant(''))();
  TextColumn get designation => text().withDefault(const Constant(''))();
  TextColumn get businessName => text().withDefault(const Constant(''))();
  TextColumn get phoneNumber => text().withDefault(const Constant(''))();
  TextColumn get email => text().withDefault(const Constant(''))();
  TextColumn get website => text().withDefault(const Constant(''))();
  TextColumn get address => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant('Retail'))();
  RealColumn get lat => real().nullable()();
  RealColumn get lng => real().nullable()();
  TextColumn get pipelineStage => text().withDefault(const Constant('New Visit'))();
  TextColumn get packageInterests => text().withDefault(const Constant('[]'))();
  RealColumn get mrr => real().withDefault(const Constant(0))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get nextFollowUp => dateTime().nullable()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
