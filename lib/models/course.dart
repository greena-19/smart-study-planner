import 'package:cloud_firestore/cloud_firestore.dart';

class Course {
  final String id;
  final String name;
  final String color;
  final String term;

  const Course({
    required this.id,
    required this.name,
    required this.color,
    required this.term,
  });

  factory Course.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data()!;

    return Course(
      id: document.id,
      name: data['name'] as String,
      color: data['color'] as String,
      term: data['term'] as String,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {'name': name.trim(), 'color': color, 'term': term.trim()};
  }

  Course copyWith({String? name, String? color, String? term}) {
    return Course(
      id: id,
      name: name ?? this.name,
      color: color ?? this.color,
      term: term ?? this.term,
    );
  }
}
