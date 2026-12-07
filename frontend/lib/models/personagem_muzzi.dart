/// Personagens do easter egg "Muzzi Open": a equipe do projeto como tenistas.
/// Cada um tem um estilo de jogo, que muda um pouco a velocidade e a força.
library;

class PersonagemMuzzi {
  final String id;
  final String nome;
  final String papel;
  final String apelido;
  final String asset;

  /// De 1 a 5. Velocidade: quanto anda pela quadra. Força: quão rápido devolve.
  final int velocidade;
  final int forca;

  const PersonagemMuzzi({
    required this.id,
    required this.nome,
    required this.papel,
    required this.apelido,
    required this.asset,
    required this.velocidade,
    required this.forca,
  });
}

const personagensMuzzi = <PersonagemMuzzi>[
  PersonagemMuzzi(
    id: 'eduardo',
    nome: 'Eduardo',
    papel: 'Front-end',
    apelido: 'O sacador',
    asset: 'lib/assets/personagem_eduardo.svg',
    velocidade: 3,
    forca: 5,
  ),
  PersonagemMuzzi(
    id: 'davi',
    nome: 'Davi',
    papel: 'Front-end',
    apelido: 'O forehand',
    asset: 'lib/assets/personagem_davi.svg',
    velocidade: 4,
    forca: 4,
  ),
  PersonagemMuzzi(
    id: 'halisson',
    nome: 'Hálisson',
    papel: 'Back-end',
    apelido: 'O estrategista',
    asset: 'lib/assets/personagem_halisson.svg',
    velocidade: 4,
    forca: 3,
  ),
  PersonagemMuzzi(
    id: 'maria_clara',
    nome: 'Maria Clara',
    papel: 'Gerente',
    apelido: 'A campeã',
    asset: 'lib/assets/personagem_maria_clara.svg',
    velocidade: 5,
    forca: 3,
  ),
  PersonagemMuzzi(
    id: 'emerson',
    nome: 'Emerson',
    papel: 'Gerente',
    apelido: 'O focado',
    asset: 'lib/assets/personagem_emerson.svg',
    velocidade: 3,
    forca: 4,
  ),
  PersonagemMuzzi(
    id: 'muzetti',
    nome: 'Prof. Muzetti',
    papel: 'Orientador',
    apelido: 'O técnico',
    asset: 'lib/assets/personagem_muzetti.svg',
    velocidade: 5,
    forca: 5,
  ),
];
