const int databaseVersion = 3;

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
