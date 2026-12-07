/// Validações dos dados do cliente na reserva, iguais às do backend
/// (`backend/app/schemas/usuario.py`: Nome, Email e Telefone; contrato 6.12).
library;

import 'package:flutter/services.dart';

const int limiteNome = 150;
const int limiteObservacoes = 300;

// Letras de qualquer idioma, espaço, apóstrofo, hífen e ponto.
final _nomePermitido = RegExp(r"^\p{L}+(?:[ '’.\-]+\p{L}*)*$", unicode: true);
final _letra = RegExp(r'\p{L}', unicode: true);
final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _telefonePermitido = RegExp(r'^[\d\s()+\-]+$');

String? validarNome(String? valor) {
  final nome = (valor ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).join(' ');
  if (nome.isEmpty) return 'Informe o nome.';
  if (nome.length > limiteNome) return 'Máximo de $limiteNome caracteres.';
  if (!_nomePermitido.hasMatch(nome)) {
    return 'Use apenas letras, espaços, apóstrofo, hífen e ponto.';
  }
  if (_letra.allMatches(nome).length < 2) return 'O nome deve ter pelo menos 2 letras.';
  return null;
}

String? validarEmail(String? valor) {
  final email = (valor ?? '').trim();
  if (email.isEmpty) return 'Informe o e-mail.';
  if (email.length > 150 || !_email.hasMatch(email)) return 'E-mail inválido.';
  return null;
}

String? validarTelefoneOpcional(String? valor) {
  final telefone = (valor ?? '').trim();
  if (telefone.isEmpty) return null;
  final digitos = telefone.replaceAll(RegExp(r'\D'), '');
  if (!_telefonePermitido.hasMatch(telefone) || digitos.length < 10 || digitos.length > 13) {
    return 'Informe DDD e número, ex.: (31) 99999-9999.';
  }
  return null;
}

/// Formata o telefone enquanto o cliente digita: `(31) 99999-9999` ou
/// `(31) 3333-4444`.
class TelefoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digitos = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digitos.length > 11) digitos = digitos.substring(0, 11);

    final buffer = StringBuffer();
    for (var i = 0; i < digitos.length; i++) {
      if (i == 0) buffer.write('(');
      if (i == 2) buffer.write(') ');
      final separador = digitos.length == 11 ? 7 : 6;
      if (i == separador) buffer.write('-');
      buffer.write(digitos[i]);
    }
    final texto = buffer.toString();
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}
