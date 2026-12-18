import 'package:flutter/material.dart';

class ExpenseCategory {
  const ExpenseCategory(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

class Categories {
  Categories._();

  static const List<ExpenseCategory> all = [
    ExpenseCategory('food', 'Food', Icons.restaurant),
    ExpenseCategory('groceries', 'Groceries', Icons.shopping_cart),
    ExpenseCategory('transport', 'Transport', Icons.directions_bus),
    ExpenseCategory('fuel', 'Fuel', Icons.local_gas_station),
    ExpenseCategory('stay', 'Stay', Icons.hotel),
    ExpenseCategory('shopping', 'Shopping', Icons.shopping_bag),
    ExpenseCategory('entertainment', 'Fun', Icons.movie),
    ExpenseCategory('drinks', 'Drinks', Icons.local_bar),
    ExpenseCategory('tickets', 'Tickets', Icons.confirmation_number),
    ExpenseCategory('utilities', 'Bills', Icons.bolt),
    ExpenseCategory('health', 'Health', Icons.medical_services),
    ExpenseCategory('gift', 'Gift', Icons.card_giftcard),
    ExpenseCategory('other', 'Other', Icons.receipt_long),
  ];

  static ExpenseCategory byId(String id) =>
      all.firstWhere((c) => c.id == id, orElse: () => all.last);
}
