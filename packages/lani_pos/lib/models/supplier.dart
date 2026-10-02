class Supplier {
  factory Supplier.fromMap(Map<String, dynamic> map) {
    return Supplier(
      id: map['id'] as String,
      name: map['name'] as String,
      phone: map['phone'] as String,
      address: map['address'] as String,
      email: map['email'] as String,
      notes: map['notes'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'address': address,
      'email': email,
      'notes': notes,
    };
  }
  final String id;
  final String name;
  final String phone;
  final String address;
  final String email;
  final String notes;

  Supplier({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.email,
    required this.notes,
  });
}
