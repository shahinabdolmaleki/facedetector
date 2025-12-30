class User {
  final String name;
  final List<double> embedding;
  final String imagePath; // اضافه شده: مسیر عکس در حافظه

  User({
    required this.name, 
    required this.embedding, 
    required this.imagePath
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'embedding': embedding,
    'imagePath': imagePath,
  };

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      name: json['name'],
      embedding: List<double>.from(json['embedding']),
      imagePath: json['imagePath'] ?? '', // هندل کردن نال
    );
  }
}