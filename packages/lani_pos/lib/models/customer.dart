class Customer {
  final String id;
  final String name;
  final String phone;
  final String address;
  double totalDebt;

  Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    this.totalDebt = 0.0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'address': address,
      'totalDebt': totalDebt,
    };
  }

  factory Customer.fromMap(Map<String, dynamic> map) {
    return Customer(
      id: map['id'],
      name: map['name'],
      phone: map['phone'],
      address: map['address'],
      totalDebt: ((map['totalDebt'] as num?) ?? 0).toDouble(),
    );
  }
}