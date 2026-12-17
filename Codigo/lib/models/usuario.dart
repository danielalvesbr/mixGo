class Usuario {
  final int? id;
  final String nome;
  final String email;

  // Construtor
  Usuario({this.id, required this.nome, required this.email});

  // Transforma Map -> Objeto (Para ler do banco)
  factory Usuario.fromMap(Map<String, dynamic> map) {
    return Usuario(
      id: map['id'] as int?,
      nome: map['nome'] as String,
      email: map['email'] as String,
    );
  }
}
