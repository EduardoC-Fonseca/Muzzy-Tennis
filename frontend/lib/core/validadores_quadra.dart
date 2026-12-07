/// Validações do cadastro de quadra, iguais às do `POST /quadras` (contrato 6.5).
library;

import 'package:flutter/services.dart';

const int limiteNomeQuadra = 150;
const int limiteDescricao = 500;
const int limiteEndereco = 255;
const int limiteNumero = 20;
const int limiteBairroCidade = 100;
const int limiteFotos = 10;
const int tamanhoMaximoFotoBytes = 5 * 1024 * 1024;
const extensoesFoto = ['jpg', 'jpeg', 'png', 'webp'];

const ufs = [
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS', 'MG', 'PA',
  'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', 'SP', 'SE', 'TO',
];

/// Campo de texto obrigatório com limite de caracteres.
String? Function(String?) obrigatorio(int limite) {
  return (valor) {
    final texto = (valor ?? '').trim();
    if (texto.isEmpty) return 'Campo obrigatório.';
    if (texto.length > limite) return 'Máximo de $limite caracteres.';
    return null;
  };
}

String? validarNumeroEndereco(String? valor) {
  if ((valor ?? '').trim().length > limiteNumero) return 'Máximo de $limiteNumero caracteres.';
  return null;
}

/// Preço por hora: maior que zero e com no máximo 2 casas decimais. Aceita vírgula.
String? validarPreco(String? valor) {
  final texto = (valor ?? '').trim().replaceAll(',', '.');
  if (texto.isEmpty) return 'Campo obrigatório.';
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(texto)) {
    return 'Use um valor como 80 ou 80,50 (no máximo 2 casas decimais).';
  }
  final preco = double.parse(texto);
  if (preco <= 0) return 'Deve ser maior que 0.';
  return null;
}

double lerPreco(String valor) => double.parse(valor.trim().replaceAll(',', '.'));

String? validarLimiteJogadores(String? valor) {
  final texto = (valor ?? '').trim();
  if (texto.isEmpty) return 'Campo obrigatório.';
  final numero = int.tryParse(texto);
  if (numero == null) return 'Use um número inteiro.';
  if (numero <= 0) return 'Deve ser maior que 0.';
  return null;
}

String? validarCep(String? valor) {
  final texto = (valor ?? '').trim();
  if (texto.isEmpty) return 'Campo obrigatório.';
  if (!RegExp(r'^\d{5}-?\d{3}$').hasMatch(texto)) return 'CEP inválido. Use o formato 00000-000.';
  return null;
}

/// Motivo para recusar uma foto antes de enviar (as mesmas regras da API,
/// contrato 6.6), ou `null` se ela pode ser enviada.
String? motivoFotoInvalida(String nome, int tamanhoBytes) {
  final partes = nome.toLowerCase().split('.');
  final extensao = partes.length > 1 ? partes.last : '';
  if (!extensoesFoto.contains(extensao)) {
    return 'Tipo de arquivo não suportado. Envie imagens JPEG, PNG ou WebP.';
  }
  if (tamanhoBytes == 0) return 'O arquivo está vazio.';
  if (tamanhoBytes > tamanhoMaximoFotoBytes) return 'O arquivo excede o tamanho máximo de 5 MB.';
  return null;
}

/// Formata o CEP enquanto o dono digita: `35930-000`.
class CepInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digitos = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digitos.length > 8) digitos = digitos.substring(0, 8);
    final texto = digitos.length > 5 ? '${digitos.substring(0, 5)}-${digitos.substring(5)}' : digitos;
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));
  }
}
