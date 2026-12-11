const int databaseVersion = 7;

class UserRoles {
  static const owner = 'OWNER';
  static const admin = 'ADMIN';
  static const cashier = 'CASHIER';
}

class StockMovementTypes {
  static const sale = 'SALE';
  static const stockIn = 'STOCK_IN';
  static const stockOut = 'STOCK_OUT';
  static const adjustment = 'ADJUSTMENT';
  static const returned = 'RETURN';
}

class ShiftStatuses {
  static const open = 'OPEN';
  static const submittedHandover = 'SUBMITTED_HANDOVER';
  static const receivedByAdmin = 'RECEIVED_BY_ADMIN';
}

class PaymentMethods {
  static const cash = 'TUNAI';
  static const qris = 'QRIS';
  static const transfer = 'TRANSFER';
  static const edc = 'EDC';

  static const values = [cash, qris, transfer, edc];
}

class AttendanceEventTypes {
  static const checkIn = 'CHECK_IN';
  static const checkOut = 'CHECK_OUT';
}

class OpnameStatuses {
  static const open = 'OPEN';
  static const pendingOwnerApproval = 'PENDING_OWNER_APPROVAL';
  static const finalized = 'FINALIZED';
}

class TransactionStatuses {
  static const completed = 'COMPLETED';
}
