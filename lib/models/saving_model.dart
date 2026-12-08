class SavingModel {
  final int id;
  final String userId;
  final String name;
  final double amount;
  final String? location;
  final String? notes;
  final DateTime createdAt; 
  final int? posId;

  /// Tanggal setor/ambil (kolom `entry_date`); cadangan: tanggal `created_at`.
  final DateTime entryDate;

  SavingModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.amount,
    required this.createdAt, 
    DateTime? entryDate,
    this.posId,
    this.location,
    this.notes,
  }) : entryDate = entryDate ?? DateTime(createdAt.year, createdAt.month, createdAt.day);

  factory SavingModel.fromJson(Map<String, dynamic> json) {
    final entry = json['entry_date'] == null ? null : DateTime.parse(json['entry_date']);
    return SavingModel(
      id: json['id'],
      userId: json['user_id'],
      name: json['name'],
      amount: (json['amount'] as num).toDouble(),
      location: json['location'],
      notes: json['notes'],
      // [NEW] Mengambil data tanggal dari Supabase, jika kosong pakai waktu saat ini
      createdAt: json['created_at'] != null 
          ? DateTime.parse(json['created_at']) 
          : DateTime.now(),
      entryDate: entry,
      posId: json['pos_id'] as int?,
    );
  }
}