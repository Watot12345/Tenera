import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../models/database_health.dart';
import '../models/deposit_liability.dart';
import '../models/expense.dart';
import '../models/maintenance_ticket.dart';
import '../models/payment.dart';
import '../models/portfolio_analytics.dart';
import '../models/property.dart';
import '../models/tenant.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  final StreamController<void> _changeController = StreamController<void>.broadcast();
  Stream<void> get changes => _changeController.stream;

  void notifyChanges() {
    if (!_changeController.isClosed) {
      _changeController.add(null);
    }
  }

  DatabaseHelper._init();

  // Test injection support
  static void setMockDatabase(Database db) {
    _database = db;
  }

  Future<void> createDbForTest(Database db) async {
    await _createDB(db, 1);
  }

  static Future<void> reset() async {
    if (_database != null) {
      if (_database!.isOpen) {
        await _database!.close();
      }
      _database = null;
    }
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('tenera.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final Database db;
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      db = await databaseFactory.openDatabase(
        filePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: _createDB,
        ),
      );
    } else {
      final dbPath = await getDatabasesPath();
      final path = join(dbPath, filePath);

      db = await openDatabase(
        path,
        version: 1,
        onCreate: _createDB,
      );
    }

    final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='properties'");
    if (tables.isEmpty) {
      await _createDB(db, 1);
    }

    // Seamless migration for existing tenants table
    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN phone TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN messenger TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN automated_reminders INTEGER DEFAULT 1');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE payments ADD COLUMN is_voided INTEGER NOT NULL DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE payments ADD COLUMN void_reason TEXT');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS expenses (
          id TEXT PRIMARY KEY,
          property_id TEXT,
          property_name TEXT NOT NULL,
          category TEXT NOT NULL,
          description TEXT NOT NULL,
          amount INTEGER NOT NULL,
          date_formatted TEXT NOT NULL,
          receipt_ref TEXT,
          created_at INTEGER NOT NULL,
          is_synced INTEGER NOT NULL DEFAULT 0
        )
      ''');
    } catch (_) {}

    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS maintenance_tickets (
          id TEXT PRIMARY KEY,
          property_id TEXT NOT NULL,
          property_name TEXT NOT NULL,
          room_code TEXT NOT NULL,
          title TEXT NOT NULL,
          description TEXT NOT NULL,
          category TEXT NOT NULL,
          priority TEXT NOT NULL,
          status TEXT NOT NULL,
          cost INTEGER,
          reported_date TEXT NOT NULL,
          resolved_date TEXT,
          created_at INTEGER NOT NULL,
          is_synced INTEGER NOT NULL DEFAULT 0
        )
      ''');
    } catch (_) {}

    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN id_photo_path TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN grace_period_days INTEGER DEFAULT 3');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN late_fee_daily INTEGER DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN late_fee_flat INTEGER DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tenants ADD COLUMN is_late_fee_waived INTEGER DEFAULT 0');
    } catch (_) {}

    return db;
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE properties (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        address TEXT NOT NULL,
        total_units INTEGER NOT NULL,
        occupied_units INTEGER NOT NULL,
        monthly_revenue INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE rooms (
        id TEXT PRIMARY KEY,
        property_id TEXT NOT NULL,
        code TEXT NOT NULL,
        status TEXT NOT NULL,
        tenant_name TEXT,
        rent_amount INTEGER,
        status_text TEXT,
        updated_at INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (property_id) REFERENCES properties (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tenants (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        initials TEXT NOT NULL,
        location TEXT NOT NULL,
        amount INTEGER NOT NULL,
        status_text TEXT NOT NULL,
        is_overdue INTEGER NOT NULL DEFAULT 0,
        is_paid INTEGER NOT NULL DEFAULT 0,
        phone TEXT,
        messenger TEXT,
        automated_reminders INTEGER NOT NULL DEFAULT 1,
        id_photo_path TEXT,
        grace_period_days INTEGER DEFAULT 3,
        late_fee_daily INTEGER DEFAULT 0,
        late_fee_flat INTEGER DEFAULT 0,
        is_late_fee_waived INTEGER DEFAULT 0,
        updated_at INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE payments (
        id TEXT PRIMARY KEY,
        tenant_name TEXT NOT NULL,
        location TEXT NOT NULL,
        amount INTEGER NOT NULL,
        method TEXT NOT NULL,
        date_formatted TEXT NOT NULL,
        reference_no TEXT,
        cash_image_name TEXT,
        is_voided INTEGER NOT NULL DEFAULT 0,
        void_reason TEXT,
        created_at INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        property_id TEXT,
        property_name TEXT NOT NULL,
        category TEXT NOT NULL,
        description TEXT NOT NULL,
        amount INTEGER NOT NULL,
        date_formatted TEXT NOT NULL,
        receipt_ref TEXT,
        created_at INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE maintenance_tickets (
        id TEXT PRIMARY KEY,
        property_id TEXT NOT NULL,
        property_name TEXT NOT NULL,
        room_code TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        category TEXT NOT NULL,
        priority TEXT NOT NULL,
        status TEXT NOT NULL,
        cost INTEGER,
        reported_date TEXT NOT NULL,
        resolved_date TEXT,
        created_at INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  // ----------------------------------------------------
  // PROPERTIES CRUD
  // ----------------------------------------------------
  Future<List<PropertyItem>> getProperties() async {
    final db = await database;
    final propMaps = await db.query('properties', orderBy: 'id ASC');

    final List<PropertyItem> result = [];
    for (final p in propMaps) {
      final propId = p['id'] as String;
      final roomMaps = await db.query(
        'rooms',
        where: 'property_id = ?',
        whereArgs: [propId],
        orderBy: 'code ASC',
      );

      final rooms = roomMaps.map((r) {
        RoomStatus status;
        switch (r['status'] as String) {
          case 'occupied':
            status = RoomStatus.occupied;
            break;
          case 'overdue':
            status = RoomStatus.overdue;
            break;
          case 'vacant':
          default:
            status = RoomStatus.vacant;
            break;
        }

        return RoomUnit(
          code: r['code'] as String,
          status: status,
          tenantName: r['tenant_name'] as String?,
          rentAmount: r['rent_amount'] as int?,
          statusText: r['status_text'] as String?,
        );
      }).toList();

      result.add(PropertyItem(
        id: propId,
        name: p['name'] as String,
        address: p['address'] as String,
        totalUnits: p['total_units'] as int,
        occupiedUnits: p['occupied_units'] as int,
        monthlyRevenue: p['monthly_revenue'] as int,
        rooms: rooms,
      ));
    }

    return result;
  }

  // ----------------------------------------------------
  // PORTFOLIO ANALYTICS (BUSINESS TIER)
  // ----------------------------------------------------
  Future<PortfolioAnalyticsSummary> getPortfolioAnalytics() async {
    final properties = await getProperties();
    final tenants = await getTenants();
    final payments = await getPayments();

    final List<PropertyAnalyticsItem> propertyItems = [];
    int totalPortfolioUnits = 0;
    int totalPortfolioOccupied = 0;
    int totalPortfolioOverdue = 0;
    int totalPortfolioVacant = 0;
    int totalPotentialRent = 0;
    int totalCollected = 0;
    int totalArrears = 0;

    // Calculate sum of potential revenue first for share calculation
    for (final p in properties) {
      final potential = p.rooms.isNotEmpty
          ? p.rooms.fold(0, (sum, r) => sum + (r.rentAmount ?? 0))
          : p.monthlyRevenue;
      totalPotentialRent += potential;
    }

    for (final p in properties) {
      final totalUnits = p.rooms.isNotEmpty ? p.rooms.length : p.totalUnits;
      final occupiedUnits = p.rooms.isNotEmpty
          ? p.rooms.where((r) => r.status == RoomStatus.occupied || r.status == RoomStatus.overdue).length
          : p.occupiedUnits;
      final overdueUnits = p.rooms.isNotEmpty
          ? p.rooms.where((r) => r.status == RoomStatus.overdue).length
          : 0;
      final vacantUnits = totalUnits - occupiedUnits;

      final potentialRev = p.rooms.isNotEmpty
          ? p.rooms.fold(0, (sum, r) => sum + (r.rentAmount ?? 0))
          : p.monthlyRevenue;

      // Match payments for this property by name
      final propPayments = payments.where((pay) {
        return pay.location.toLowerCase().contains(p.name.toLowerCase());
      }).toList();
      final collected = propPayments.fold(0, (sum, pay) => sum + pay.amount);

      // Match arrears for this property
      final propOverdueTenants = tenants.where((t) {
        return t.isOverdue && t.location.toLowerCase().contains(p.name.toLowerCase());
      }).toList();
      int arrears = propOverdueTenants.fold(0, (sum, t) => sum + t.amount);
      if (arrears == 0 && overdueUnits > 0) {
        arrears = p.rooms
            .where((r) => r.status == RoomStatus.overdue)
            .fold(0, (sum, r) => sum + (r.rentAmount ?? 0));
      }

      final occRate = totalUnits > 0 ? (occupiedUnits / totalUnits) * 100.0 : 0.0;
      final collRate = potentialRev > 0 ? (collected / potentialRev) * 100.0 : 0.0;
      final sharePct = totalPotentialRent > 0 ? (potentialRev / totalPotentialRent) * 100.0 : 0.0;
      final avgRent = totalUnits > 0 ? (potentialRev / totalUnits).round() : 0;

      propertyItems.add(PropertyAnalyticsItem(
        propertyId: p.id,
        propertyName: p.name,
        propertyAddress: p.address,
        totalUnits: totalUnits,
        occupiedUnits: occupiedUnits,
        overdueUnits: overdueUnits,
        vacantUnits: vacantUnits,
        potentialRevenue: potentialRev,
        collectedRevenue: collected,
        arrearsAmount: arrears,
        occupancyRate: occRate,
        collectionRate: collRate,
        revenueSharePercent: sharePct,
        averageRentPerUnit: avgRent,
      ));

      totalPortfolioUnits += totalUnits;
      totalPortfolioOccupied += occupiedUnits;
      totalPortfolioOverdue += overdueUnits;
      totalPortfolioVacant += vacantUnits;
      totalCollected += collected;
      totalArrears += arrears;
    }

    final overallOccRate = totalPortfolioUnits > 0
        ? (totalPortfolioOccupied / totalPortfolioUnits) * 100.0
        : 0.0;
    final overallCollRate = totalPotentialRent > 0
        ? (totalCollected / totalPotentialRent) * 100.0
        : 0.0;

    return PortfolioAnalyticsSummary(
      totalProperties: properties.length,
      totalUnits: totalPortfolioUnits,
      totalOccupied: totalPortfolioOccupied,
      totalOverdue: totalPortfolioOverdue,
      totalVacant: totalPortfolioVacant,
      totalPotentialMonthlyRent: totalPotentialRent,
      totalCollected: totalCollected,
      totalArrears: totalArrears,
      overallOccupancyRate: overallOccRate,
      overallCollectionRate: overallCollRate,
      propertyItems: propertyItems,
    );
  }

  Future<void> insertProperty(PropertyItem property) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      await txn.insert('properties', {
        'id': property.id,
        'name': property.name,
        'address': property.address,
        'total_units': property.totalUnits,
        'occupied_units': property.occupiedUnits,
        'monthly_revenue': property.monthlyRevenue,
        'updated_at': now,
        'is_synced': 0,
      });

      for (final r in property.rooms) {
        await txn.insert('rooms', {
          'id': '${property.id}_${r.code}',
          'property_id': property.id,
          'code': r.code,
          'status': r.status.name,
          'tenant_name': r.tenantName,
          'rent_amount': r.rentAmount,
          'status_text': r.statusText,
          'updated_at': now,
          'is_synced': 0,
        });
      }
    });
    notifyChanges();
  }

  Future<void> deleteProperty(String propertyId, {String? propertyName}) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('rooms', where: 'property_id = ?', whereArgs: [propertyId]);
      await txn.delete('properties', where: 'id = ?', whereArgs: [propertyId]);
      if (propertyName != null && propertyName.isNotEmpty) {
        await txn.delete('tenants', where: 'location LIKE ?', whereArgs: ['%$propertyName%']);
        await txn.delete('payments', where: 'location LIKE ?', whereArgs: ['%$propertyName%']);
      }
    });
    notifyChanges();
  }

  Future<void> updateProperty(PropertyItem property) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      await txn.update(
        'properties',
        {
          'name': property.name,
          'address': property.address,
          'total_units': property.totalUnits,
          'occupied_units': property.occupiedUnits,
          'monthly_revenue': property.monthlyRevenue,
          'updated_at': now,
          'is_synced': 0,
        },
        where: 'id = ?',
        whereArgs: [property.id],
      );

      // Re-sync rooms
      await txn.delete('rooms', where: 'property_id = ?', whereArgs: [property.id]);
      for (final r in property.rooms) {
        await txn.insert('rooms', {
          'id': '${property.id}_${r.code}',
          'property_id': property.id,
          'code': r.code,
          'status': r.status.name,
          'tenant_name': r.tenantName,
          'rent_amount': r.rentAmount,
          'status_text': r.statusText,
          'updated_at': now,
          'is_synced': 0,
        });
      }
    });
    notifyChanges();
  }

  Future<void> editPropertyDetails(String propertyId, String newName, String newAddress) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final oldProps = await db.query('properties', where: 'id = ?', whereArgs: [propertyId]);
    final oldName = oldProps.isNotEmpty ? (oldProps.first['name'] as String) : '';

    await db.update(
      'properties',
      {
        'name': newName,
        'address': newAddress,
        'updated_at': now,
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [propertyId],
    );

    if (oldName.isNotEmpty && oldName != newName) {
      final tenants = await db.query('tenants', where: 'location LIKE ?', whereArgs: ['%$oldName%']);
      for (final t in tenants) {
        final loc = (t['location'] as String).replaceAll(oldName, newName);
        await db.update('tenants', {'location': loc, 'updated_at': now, 'is_synced': 0}, where: 'id = ?', whereArgs: [t['id']]);
      }
    }
    notifyChanges();
  }

  // ----------------------------------------------------
  // ROOMS CRUD
  // ----------------------------------------------------
  Future<void> insertRoom(String propertyId, RoomUnit room) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.insert(
      'rooms',
      {
        'id': '${propertyId}_${room.code}',
        'property_id': propertyId,
        'code': room.code,
        'status': room.status.name,
        'tenant_name': room.tenantName,
        'rent_amount': room.rentAmount,
        'status_text': room.statusText,
        'updated_at': now,
        'is_synced': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await _recalculateProperty(propertyId);
    notifyChanges();
  }

  Future<void> assignRoom(String propertyId, String roomCode, String tenantName, int rentAmount) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.update(
      'rooms',
      {
        'status': 'occupied',
        'tenant_name': tenantName,
        'rent_amount': rentAmount,
        'status_text': 'Due soon',
        'updated_at': now,
        'is_synced': 0,
      },
      where: 'property_id = ? AND code = ?',
      whereArgs: [propertyId, roomCode],
    );

    await _recalculateProperty(propertyId);
    notifyChanges();
  }

  Future<void> vacateRoom(String propertyId, String roomCode) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.update(
      'rooms',
      {
        'status': 'vacant',
        'tenant_name': null,
        'status_text': null,
        'updated_at': now,
        'is_synced': 0,
      },
      where: 'property_id = ? AND code = ?',
      whereArgs: [propertyId, roomCode],
    );

    await _recalculateProperty(propertyId);
    notifyChanges();
  }

  Future<void> settleTenantMoveOut({
    required String propertyId,
    required String roomCode,
    required int netRefund,
    required int deductions,
    String? notes,
    String? tenantName,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      // 1. Vacate the room
      await txn.update(
        'rooms',
        {
          'status': 'vacant',
          'tenant_name': null,
          'status_text': null,
          'updated_at': now,
          'is_synced': 0,
        },
        where: 'property_id = ? AND code = ?',
        whereArgs: [propertyId, roomCode],
      );

      // 2. Recalculate property
      final rooms = await txn.query('rooms', where: 'property_id = ?', whereArgs: [propertyId]);
      final total = rooms.length;
      final occupied = rooms.where((r) => r['status'] != 'vacant').length;
      final rev = rooms
          .where((r) => r['status'] != 'vacant')
          .fold(0, (sum, r) => sum + ((r['rent_amount'] as int?) ?? 0));

      await txn.update(
        'properties',
        {
          'total_units': total,
          'occupied_units': occupied,
          'monthly_revenue': rev,
          'updated_at': now,
          'is_synced': 0,
        },
        where: 'id = ?',
        whereArgs: [propertyId],
      );

      // 3. Property details for receipt
      final propMaps = await txn.query('properties', where: 'id = ?', whereArgs: [propertyId]);
      final propName = propMaps.isNotEmpty ? (propMaps.first['name'] as String) : 'Property';

      // 4. Record move-out financial settlement
      final effectiveTenantName = tenantName ?? 'Tenant';
      final settlementMethod = netRefund >= 0 ? 'Security Deposit Refund' : 'Move-Out Balance Due';
      final settlementReason = (notes != null && notes.isNotEmpty)
          ? 'Deductions: ₱$deductions ($notes)'
          : 'Deductions: ₱$deductions';

      final paymentId = 'settle_${now}_$roomCode';
      await txn.insert('payments', {
        'id': paymentId,
        'tenant_name': effectiveTenantName,
        'location': 'Unit $roomCode · $propName',
        'amount': netRefund.abs(),
        'method': settlementMethod,
        'date_formatted': DateFormat('MMM d, h:mm a').format(DateTime.now()),
        'reference_no': 'SETTLE-$roomCode',
        'cash_image_name': null,
        'is_voided': 0,
        'void_reason': settlementReason,
        'created_at': now,
        'is_synced': 0,
      });

      // 5. Remove tenant from active tenants
      if (tenantName != null && tenantName.isNotEmpty) {
        await txn.delete('tenants', where: 'name = ?', whereArgs: [tenantName]);
      } else {
        await txn.delete('tenants', where: 'location LIKE ?', whereArgs: ['%$roomCode%']);
      }
    });

    notifyChanges();
  }

  Future<void> updateRoom(String propertyId, String oldCode, RoomUnit updatedRoom) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.update(
      'rooms',
      {
        'id': '${propertyId}_${updatedRoom.code}',
        'code': updatedRoom.code,
        'status': updatedRoom.status.name,
        'tenant_name': updatedRoom.tenantName,
        'rent_amount': updatedRoom.rentAmount,
        'status_text': updatedRoom.statusText,
        'updated_at': now,
        'is_synced': 0,
      },
      where: 'property_id = ? AND code = ?',
      whereArgs: [propertyId, oldCode],
    );

    await _recalculateProperty(propertyId);
    notifyChanges();
  }

  Future<void> deleteRoom(String propertyId, String roomCode) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'rooms',
        where: 'property_id = ? AND code = ?',
        whereArgs: [propertyId, roomCode],
      );
      final rooms = await txn.query('rooms', where: 'property_id = ?', whereArgs: [propertyId]);
      final total = rooms.length;
      final occupied = rooms.where((r) => r['status'] != 'vacant').length;
      final rev = rooms
          .where((r) => r['status'] != 'vacant')
          .fold(0, (sum, r) => sum + ((r['rent_amount'] as int?) ?? 0));

      await txn.update(
        'properties',
        {
          'total_units': total,
          'occupied_units': occupied,
          'monthly_revenue': rev,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
          'is_synced': 0,
        },
        where: 'id = ?',
        whereArgs: [propertyId],
      );
    });
    notifyChanges();
  }

  Future<void> _recalculateProperty(String propertyId) async {
    final db = await database;
    final rooms = await db.query('rooms', where: 'property_id = ?', whereArgs: [propertyId]);

    final total = rooms.length;
    final occupied = rooms.where((r) => r['status'] != 'vacant').length;
    final rev = rooms
        .where((r) => r['status'] != 'vacant')
        .fold(0, (sum, r) => sum + ((r['rent_amount'] as int?) ?? 0));

    await db.update(
      'properties',
      {
        'total_units': total,
        'occupied_units': occupied,
        'monthly_revenue': rev,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [propertyId],
    );
  }

  // ----------------------------------------------------
  // TENANTS CRUD
  // ----------------------------------------------------
  Future<List<TenantBill>> getTenants() async {
    final db = await database;
    final maps = await db.query('tenants', orderBy: 'name ASC');

    return maps.map((t) {
      return TenantBill(
        id: t['id'] as String,
        name: t['name'] as String,
        initials: t['initials'] as String,
        location: t['location'] as String,
        amount: t['amount'] as int,
        statusText: t['status_text'] as String,
        isOverdue: (t['is_overdue'] as int) == 1,
        isPaid: (t['is_paid'] as int) == 1,
        phone: t['phone'] as String?,
        messenger: t['messenger'] as String?,
        automatedReminders: t['automated_reminders'] == null ? true : (t['automated_reminders'] as int) != 0,
        idPhotoPath: t['id_photo_path'] as String?,
        gracePeriodDays: (t['grace_period_days'] as int?) ?? 3,
        lateFeeDaily: (t['late_fee_daily'] as int?) ?? 0,
        lateFeeFlat: (t['late_fee_flat'] as int?) ?? 0,
        isLateFeeWaived: (t['is_late_fee_waived'] as int?) == 1,
      );
    }).toList();
  }

  Future<void> insertTenant(TenantBill tenant) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.insert(
      'tenants',
      {
        'id': tenant.id,
        'name': tenant.name,
        'initials': tenant.initials,
        'location': tenant.location,
        'amount': tenant.amount,
        'status_text': tenant.statusText,
        'is_overdue': tenant.isOverdue ? 1 : 0,
        'is_paid': tenant.isPaid ? 1 : 0,
        'phone': tenant.phone,
        'messenger': tenant.messenger,
        'automated_reminders': tenant.automatedReminders ? 1 : 0,
        'id_photo_path': tenant.idPhotoPath,
        'grace_period_days': tenant.gracePeriodDays,
        'late_fee_daily': tenant.lateFeeDaily,
        'late_fee_flat': tenant.lateFeeFlat,
        'is_late_fee_waived': tenant.isLateFeeWaived ? 1 : 0,
        'updated_at': now,
        'is_synced': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyChanges();
  }

  Future<void> updateTenant(TenantBill tenant) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.update(
      'tenants',
      {
        'name': tenant.name,
        'initials': tenant.initials,
        'location': tenant.location,
        'amount': tenant.amount,
        'status_text': tenant.statusText,
        'is_overdue': tenant.isOverdue ? 1 : 0,
        'is_paid': tenant.isPaid ? 1 : 0,
        'phone': tenant.phone,
        'messenger': tenant.messenger,
        'automated_reminders': tenant.automatedReminders ? 1 : 0,
        'id_photo_path': tenant.idPhotoPath,
        'grace_period_days': tenant.gracePeriodDays,
        'late_fee_daily': tenant.lateFeeDaily,
        'late_fee_flat': tenant.lateFeeFlat,
        'is_late_fee_waived': tenant.isLateFeeWaived ? 1 : 0,
        'updated_at': now,
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [tenant.id],
    );
    notifyChanges();
  }

  Future<void> updateTenantLateFeeRule({
    required String tenantId,
    required int graceDays,
    required int lateFeeDaily,
    required int lateFeeFlat,
    required bool isWaived,
  }) async {
    final db = await database;
    await db.update(
      'tenants',
      {
        'grace_period_days': graceDays,
        'late_fee_daily': lateFeeDaily,
        'late_fee_flat': lateFeeFlat,
        'is_late_fee_waived': isWaived ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [tenantId],
    );
    notifyChanges();
  }

  Future<void> updateTenantIdPhoto({
    required String tenantId,
    required String? idPhotoPath,
  }) async {
    final db = await database;
    await db.update(
      'tenants',
      {
        'id_photo_path': idPhotoPath,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [tenantId],
    );
    notifyChanges();
  }

  Future<void> toggleWaiveTenantLateFee(String tenantId, bool waive) async {
    final db = await database;
    await db.update(
      'tenants',
      {
        'is_late_fee_waived': waive ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'is_synced': 0,
      },
      where: 'id = ?',
      whereArgs: [tenantId],
    );
    notifyChanges();
  }

  Future<void> deleteTenant(String id) async {
    final db = await database;
    await db.delete('tenants', where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  Future<int> postUtilityCharges({
    required String propertyId,
    required String utilityType,
    required Map<String, double> roomCharges,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    int postedCount = 0;

    await db.transaction((txn) async {
      final propMaps = await txn.query('properties', where: 'id = ?', whereArgs: [propertyId]);
      final propName = propMaps.isNotEmpty ? (propMaps.first['name'] as String) : '';

      final rooms = await txn.query('rooms', where: 'property_id = ?', whereArgs: [propertyId]);
      final tenants = await txn.query('tenants');

      for (final entry in roomCharges.entries) {
        final roomCode = entry.key;
        final charge = entry.value.round();
        if (charge <= 0) continue;

        // Find room in property
        final roomMatch = rooms.where((r) => r['code'] == roomCode).toList();
        String? tenantName = roomMatch.isNotEmpty ? roomMatch.first['tenant_name'] as String? : null;

        // Find tenant in tenants table
        Map<String, Object?>? tenantMatch;
        if (tenantName != null && tenantName.isNotEmpty) {
          final matches = tenants.where((t) => (t['name'] as String).toLowerCase() == tenantName.toLowerCase()).toList();
          if (matches.isNotEmpty) tenantMatch = matches.first;
        }

        if (tenantMatch == null) {
          final matches = tenants.where((t) {
            final loc = t['location'] as String;
            return loc.contains(roomCode) && (propName.isEmpty || loc.contains(propName));
          }).toList();
          if (matches.isNotEmpty) tenantMatch = matches.first;
        }

        if (tenantMatch != null) {
          final tenantId = tenantMatch['id'] as String;
          final currentAmount = tenantMatch['amount'] as int;
          final isPaid = (tenantMatch['is_paid'] as int) == 1;

          final newAmount = isPaid ? charge : currentAmount + charge;
          final newIsPaid = 0;
          final newStatusText = '$utilityType Due: ₱$charge';

          await txn.update(
            'tenants',
            {
              'amount': newAmount,
              'is_paid': newIsPaid,
              'status_text': newStatusText,
              'updated_at': now,
              'is_synced': 0,
            },
            where: 'id = ?',
            whereArgs: [tenantId],
          );
          postedCount++;
        }
      }
    });

    if (postedCount > 0) {
      notifyChanges();
    }
    return postedCount;
  }

  // ----------------------------------------------------
  // PAYMENTS CRUD
  // ----------------------------------------------------
  Future<List<PaymentRecord>> getPayments() async {
    final db = await database;
    final maps = await db.query('payments', orderBy: 'created_at DESC');

    return maps.map((p) {
      return PaymentRecord(
        id: p['id'] as String,
        tenantName: p['tenant_name'] as String,
        location: p['location'] as String,
        amount: p['amount'] as int,
        method: p['method'] as String,
        dateFormatted: p['date_formatted'] as String,
        referenceNo: p['reference_no'] as String?,
        cashImageName: p['cash_image_name'] as String?,
        isVoided: (p['is_voided'] as int? ?? 0) == 1,
        voidReason: p['void_reason'] as String?,
      );
    }).toList();
  }

  Future<void> recordPayment({
    required PaymentRecord payment,
    required TenantBill updatedTenant,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      await txn.insert('payments', {
        'id': payment.id,
        'tenant_name': payment.tenantName,
        'location': payment.location,
        'amount': payment.amount,
        'method': payment.method,
        'date_formatted': payment.dateFormatted,
        'reference_no': payment.referenceNo,
        'cash_image_name': payment.cashImageName,
        'is_voided': payment.isVoided ? 1 : 0,
        'void_reason': payment.voidReason,
        'created_at': now,
        'is_synced': 0,
      });

      await txn.update(
        'tenants',
        {
          'name': updatedTenant.name,
          'initials': updatedTenant.initials,
          'location': updatedTenant.location,
          'amount': updatedTenant.amount,
          'status_text': updatedTenant.statusText,
          'is_overdue': updatedTenant.isOverdue ? 1 : 0,
          'is_paid': updatedTenant.isPaid ? 1 : 0,
          'updated_at': now,
          'is_synced': 0,
        },
        where: 'id = ?',
        whereArgs: [updatedTenant.id],
      );
    });
    notifyChanges();
  }

  Future<void> insertPayment(PaymentRecord payment) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.insert('payments', {
      'id': payment.id,
      'tenant_name': payment.tenantName,
      'location': payment.location,
      'amount': payment.amount,
      'method': payment.method,
      'date_formatted': payment.dateFormatted,
      'reference_no': payment.referenceNo,
      'cash_image_name': payment.cashImageName,
      'is_voided': payment.isVoided ? 1 : 0,
      'void_reason': payment.voidReason,
      'created_at': now,
      'is_synced': 0,
    });
    notifyChanges();
  }

  /// Voids a payment record with an audit reason (PRD BR-2 & FR-E6)
  Future<void> voidPayment({
    required String paymentId,
    required String reason,
    String? tenantName,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction((txn) async {
      await txn.update(
        'payments',
        {
          'is_voided': 1,
          'void_reason': reason,
          'is_synced': 0,
        },
        where: 'id = ?',
        whereArgs: [paymentId],
      );

      // If tenantName provided, update tenant status back to unpaid
      if (tenantName != null) {
        await txn.update(
          'tenants',
          {
            'is_paid': 0,
            'status_text': 'Payment Voided',
            'updated_at': now,
            'is_synced': 0,
          },
          where: 'name = ?',
          whereArgs: [tenantName],
        );
      }
    });
    notifyChanges();
  }

  // ----------------------------------------------------
  // SYNC ENGINE HELPERS (For Firebase)
  // ----------------------------------------------------
  Future<List<Map<String, dynamic>>> getUnsynced(String table) async {
    final db = await database;
    return await db.query(table, where: 'is_synced = ?', whereArgs: [0]);
  }

  Future<void> markSynced(String table, String id) async {
    final db = await database;
    await db.update(
      table,
      {'is_synced': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('payments');
      await txn.delete('rooms');
      await txn.delete('tenants');
      await txn.delete('properties');
    });
    notifyChanges();
  }

  // ----------------------------------------------------
  // EXPENSES CRUD
  // ----------------------------------------------------
  Future<List<ExpenseRecord>> getExpenses({String? propertyId}) async {
    final db = await database;
    List<Map<String, Object?>> maps;
    if (propertyId != null && propertyId.isNotEmpty && propertyId != 'ALL') {
      maps = await db.query(
        'expenses',
        where: 'property_id = ?',
        whereArgs: [propertyId],
        orderBy: 'created_at DESC',
      );
    } else {
      maps = await db.query('expenses', orderBy: 'created_at DESC');
    }
    return maps.map((m) => ExpenseRecord.fromMap(m)).toList();
  }

  Future<void> insertExpense(ExpenseRecord expense) async {
    final db = await database;
    await db.insert('expenses', expense.toMap());
    notifyChanges();
  }

  Future<void> deleteExpense(String id) async {
    final db = await database;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  Future<int> getTotalExpenses({String? propertyId}) async {
    final expenses = await getExpenses(propertyId: propertyId);
    return expenses.fold<int>(0, (sum, exp) => sum + exp.amount);
  }

  // ----------------------------------------------------
  // DEPOSIT LIABILITY & ESCROW REPORT (PRD BR-4, FR-E8, FR-H7)
  // ----------------------------------------------------
  Future<DepositLiabilitySummary> getDepositLiabilitySummary() async {
    final properties = await getProperties();
    int totalDeposit = 0;
    int occupiedCount = 0;
    final List<DepositLiabilityItem> items = [];

    for (final p in properties) {
      for (final r in p.rooms) {
        if (r.status != RoomStatus.vacant) {
          occupiedCount++;
          final deposit = r.rentAmount ?? 0;
          totalDeposit += deposit;
          items.add(DepositLiabilityItem(
            roomCode: r.code,
            propertyName: p.name,
            tenantName: r.tenantName,
            depositHeld: deposit,
            status: r.status.name,
          ));
        }
      }
    }

    return DepositLiabilitySummary(
      totalDepositLiability: totalDeposit,
      totalOccupiedUnits: occupiedCount,
      depositItems: items,
    );
  }

  // ----------------------------------------------------
  // MAINTENANCE TICKETS CRUD (PRD Module 7)
  // ----------------------------------------------------
  Future<List<MaintenanceTicket>> getMaintenanceTickets({String? propertyId, String? status}) async {
    final db = await database;
    List<Map<String, Object?>> maps;
    if (propertyId != null && propertyId.isNotEmpty && propertyId != 'ALL') {
      if (status != null && status != 'ALL') {
        maps = await db.query(
          'maintenance_tickets',
          where: 'property_id = ? AND status = ?',
          whereArgs: [propertyId, status],
          orderBy: 'created_at DESC',
        );
      } else {
        maps = await db.query(
          'maintenance_tickets',
          where: 'property_id = ?',
          whereArgs: [propertyId],
          orderBy: 'created_at DESC',
        );
      }
    } else {
      if (status != null && status != 'ALL') {
        maps = await db.query(
          'maintenance_tickets',
          where: 'status = ?',
          whereArgs: [status],
          orderBy: 'created_at DESC',
        );
      } else {
        maps = await db.query('maintenance_tickets', orderBy: 'created_at DESC');
      }
    }
    return maps.map((m) => MaintenanceTicket.fromMap(m)).toList();
  }

  Future<void> insertMaintenanceTicket(MaintenanceTicket ticket) async {
    final db = await database;
    await db.insert('maintenance_tickets', ticket.toMap());
    notifyChanges();
  }

  Future<void> updateMaintenanceTicket(MaintenanceTicket ticket) async {
    final db = await database;
    await db.update(
      'maintenance_tickets',
      ticket.toMap(),
      where: 'id = ?',
      whereArgs: [ticket.id],
    );
    notifyChanges();
  }

  Future<void> deleteMaintenanceTicket(String id) async {
    final db = await database;
    await db.delete('maintenance_tickets', where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  // ----------------------------------------------------
  // DATABASE INTEGRITY & HEALTH CHECK (PRD FR-I4)
  // ----------------------------------------------------
  Future<DatabaseHealthReport> checkDatabaseHealth() async {
    final db = await database;
    String integrityMsg = 'ok';
    bool isHealthy = true;

    try {
      final pragmaRes = await db.rawQuery('PRAGMA integrity_check');
      if (pragmaRes.isNotEmpty) {
        integrityMsg = pragmaRes.first.values.first.toString();
        isHealthy = integrityMsg.toLowerCase() == 'ok';
      }
    } catch (e) {
      integrityMsg = e.toString();
      isHealthy = false;
    }

    final pCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM properties')) ?? 0;
    final rCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM rooms')) ?? 0;
    final tCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM tenants')) ?? 0;
    final payCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM payments')) ?? 0;
    final expCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM expenses')) ?? 0;
    int mtCount = 0;
    try {
      mtCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM maintenance_tickets')) ?? 0;
    } catch (_) {}

    final total = pCount + rCount + tCount + payCount + expCount + mtCount;

    return DatabaseHealthReport(
      isHealthy: isHealthy,
      integrityMessage: integrityMsg,
      propertyCount: pCount,
      roomCount: rCount,
      tenantCount: tCount,
      paymentCount: payCount,
      expenseCount: expCount,
      maintenanceCount: mtCount,
      totalRecords: total,
      databaseVersion: 'SQLite 3 (v1.0.1)',
      checkedAt: DateTime.now(),
    );
  }

  Future<void> vacuumDatabase() async {
    final db = await database;
    await db.rawQuery('VACUUM');
  }

  // ----------------------------------------------------
  // BACKUP & RESTORE
  // ----------------------------------------------------
  Future<String> exportBackupJson() async {
    final db = await database;
    final properties = await db.query('properties');
    final rooms = await db.query('rooms');
    final tenants = await db.query('tenants');
    final payments = await db.query('payments');
    final expenses = await db.query('expenses');
    final maintenance = await db.query('maintenance_tickets');

    final backupData = {
      'app': 'Tenera',
      'version': 1,
      'tenera_backup_version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'properties': properties,
      'rooms': rooms,
      'tenants': tenants,
      'payments': payments,
      'expenses': expenses,
      'maintenance_tickets': maintenance,
    };

    return const JsonEncoder.withIndent('  ').convert(backupData);
  }

  Future<bool> restoreBackupJson(String jsonString) async {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) return false;
      if (!decoded.containsKey('properties') || !decoded.containsKey('rooms')) return false;

      final db = await database;
      await db.transaction((txn) async {
        try {
          await txn.delete('maintenance_tickets');
        } catch (_) {}
        await txn.delete('expenses');
        await txn.delete('payments');
        await txn.delete('rooms');
        await txn.delete('tenants');
        await txn.delete('properties');

        final props = decoded['properties'] as List<dynamic>? ?? [];
        for (final p in props) {
          if (p is Map) {
            await txn.insert('properties', Map<String, dynamic>.from(p));
          }
        }

        final rms = decoded['rooms'] as List<dynamic>? ?? [];
        for (final r in rms) {
          if (r is Map) {
            await txn.insert('rooms', Map<String, dynamic>.from(r));
          }
        }

        final tnts = decoded['tenants'] as List<dynamic>? ?? [];
        for (final t in tnts) {
          if (t is Map) {
            await txn.insert('tenants', Map<String, dynamic>.from(t));
          }
        }

        final pays = decoded['payments'] as List<dynamic>? ?? [];
        for (final pay in pays) {
          if (pay is Map) {
            await txn.insert('payments', Map<String, dynamic>.from(pay));
          }
        }

        final exps = decoded['expenses'] as List<dynamic>? ?? [];
        for (final exp in exps) {
          if (exp is Map) {
            await txn.insert('expenses', Map<String, dynamic>.from(exp));
          }
        }

        final mts = decoded['maintenance_tickets'] as List<dynamic>? ?? [];
        for (final mt in mts) {
          if (mt is Map) {
            await txn.insert('maintenance_tickets', Map<String, dynamic>.from(mt));
          }
        }
      });

      notifyChanges();
      return true;
    } catch (e) {
      debugPrint('restoreBackupJson error: $e');
      return false;
    }
  }
}
