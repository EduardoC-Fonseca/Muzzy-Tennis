enum TipoSuperficie {
  saibro('saibro', 'Saibro'),
  rapida('rapida', 'Rápida'),
  grama('grama', 'Grama'),
  sintetico('sintetico', 'Sintética');

  final String api;
  final String descricao;

  const TipoSuperficie(this.api, this.descricao);

  /// Converte o valor do enum `tipo_piso` da API. Devolve `null` para valores
  /// desconhecidos, para a tela não quebrar se o backend ganhar um tipo novo.
  static TipoSuperficie? fromApi(String? valor) {
    for (final tipo in values) {
      if (tipo.api == valor) return tipo;
    }
    return null;
  }
}