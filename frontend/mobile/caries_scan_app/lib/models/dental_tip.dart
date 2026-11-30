/// [DentalTip] ข้อมูลเคล็ดลับการดูแลฟันประจำวัน
class DentalTip {
  final int id;
  final String title;
  final String content;
  final String category;

  DentalTip({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
  });

  factory DentalTip.fromJson(Map<String, dynamic> json) {
    return DentalTip(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      category: json['category'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'category': category,
    };
  }
}
