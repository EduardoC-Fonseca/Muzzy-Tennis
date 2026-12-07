import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/core/validadores_quadra.dart';
import 'package:muzzi_tennis/models/tipo_superficie.dart';
import 'package:muzzi_tennis/services/auth_session.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/quadras_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';

/// Cadastro de quadra pelo dono (tarefas 32 e 51; HU03, CT07 a CT10; contrato 6.5
/// e 6.6). Só para dono de quadra logado; com `DADOS_EXEMPLO=true`, abre sem login.
class CadastroQuadrasPage extends StatelessWidget {
  const CadastroQuadrasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthSession.instance,
      builder: (context, _) {
        final sessao = AuthSession.instance;
        final liberado = sessao.ehDonoQuadra || usarDadosExemplo;
        return Scaffold(
          backgroundColor: AppTheme.fundoPreto,
          body: Column(
            children: [
              const AppNavebar(),
              Expanded(
                child: liberado
                    ? const _FormularioCadastroQuadra()
                    : _AcessoRestrito(autenticado: sessao.autenticado),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AcessoRestrito extends StatelessWidget {
  final bool autenticado;

  const _AcessoRestrito({required this.autenticado});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ANUNCIE SUA QUADRA',
              style: GoogleFonts.barlowCondensed(
                fontSize: 42,
                fontWeight: FontWeight.w900,
                color: AppTheme.textoBranco,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              autenticado
                  ? 'Só contas de proprietário de quadra podem cadastrar quadras.'
                  : 'Entre com sua conta de proprietário para cadastrar uma quadra.',
              textAlign: TextAlign.center,
              style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoCinza),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.pushNamed(context, autenticado ? '/' : '/login'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.verdeMuzziTennis,
                foregroundColor: AppTheme.fundoPreto,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              ),
              child: Text(autenticado ? 'VOLTAR AO INÍCIO' : 'ENTRAR'),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _Foto = ({String nome, Uint8List bytes});

class _FormularioCadastroQuadra extends StatefulWidget {
  const _FormularioCadastroQuadra();

  @override
  State<_FormularioCadastroQuadra> createState() => _FormularioCadastroQuadraState();
}

class _FormularioCadastroQuadraState extends State<_FormularioCadastroQuadra> {
  final _servico = QuadraService();
  final _formKey = GlobalKey<FormState>();

  final _nome = TextEditingController();
  final _descricao = TextEditingController();
  final _limite = TextEditingController();
  final _preco = TextEditingController();
  final _cep = TextEditingController();
  final _endereco = TextEditingController();
  final _numero = TextEditingController();
  final _bairro = TextEditingController();
  final _cidade = TextEditingController();

  TipoSuperficie? _piso;
  String? _uf = 'MG';
  bool _coberta = false;
  bool _tentouEnviar = false;

  final List<_Foto> _fotos = [];
  final List<String> _fotosRecusadas = [];

  bool _enviando = false;
  String? _etapaEnvio;
  String? _erroGeral;
  Map<String, String> _errosServidor = const {};

  // Resultado do cadastro.
  Map<String, dynamic>? _quadraCriada;
  int _fotosEnviadas = 0;
  List<String> _rejeicoesServidor = const [];
  String? _erroFotos;

  @override
  void dispose() {
    for (final controller in [_nome, _descricao, _limite, _preco, _cep, _endereco, _numero, _bairro, _cidade]) {
      controller.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ fotos

  Future<void> _escolherFotos() async {
    try {
      final selecionados = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensoesFoto,
      );
      if (selecionados.isEmpty || !mounted) return;

      final recusadas = <String>[];
      final aceitas = <_Foto>[];
      for (final arquivo in selecionados) {
        final bytes = await arquivo.readAsBytes();
        final motivo = motivoFotoInvalida(arquivo.name, bytes.lengthInBytes);
        if (motivo != null) {
          recusadas.add('${arquivo.name}: $motivo');
        } else if (_fotos.length + aceitas.length >= limiteFotos) {
          recusadas.add('${arquivo.name}: o limite é de $limiteFotos fotos por quadra.');
        } else {
          aceitas.add((nome: arquivo.name, bytes: bytes));
        }
      }
      if (!mounted) return;
      setState(() {
        _fotos.addAll(aceitas);
        _fotosRecusadas
          ..clear()
          ..addAll(recusadas);
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _fotosRecusadas
          ..clear()
          ..add('Não foi possível abrir os arquivos: $erro');
      });
    }
  }

  // --------------------------------------------------------- cadastro

  Future<void> _cadastrar() async {
    setState(() {
      _tentouEnviar = true;
      _erroGeral = null;
      _errosServidor = const {};
    });
    final formularioOk = _formKey.currentState?.validate() ?? false;
    if (!formularioOk || _piso == null || _uf == null) {
      setState(() => _erroGeral = 'Corrija os campos destacados.');
      return;
    }

    final dados = <String, Object?>{
      'nome': _nome.text.trim(),
      'descricao': _descricao.text.trim(),
      'tipo_piso': _piso!.api,
      'coberta': _coberta,
      'limite_jogadores': int.parse(_limite.text.trim()),
      'preco_hora': lerPreco(_preco.text),
      'endereco': _endereco.text.trim(),
      'numero': _numero.text.trim().isEmpty ? null : _numero.text.trim(),
      'bairro': _bairro.text.trim(),
      'cidade': _cidade.text.trim(),
      'estado': _uf,
      'cep': _cep.text.trim(),
    };

    setState(() {
      _enviando = true;
      _etapaEnvio = 'Salvando a quadra...';
    });
    try {
      final quadra = await _servico.criarQuadra(dados);
      var enviadas = 0;
      var rejeicoes = <String>[];
      String? erroFotos;

      if (_fotos.isNotEmpty) {
        if (mounted) setState(() => _etapaEnvio = 'Enviando ${_fotos.length} foto(s)...');
        try {
          final resposta = await _servico.enviarFotosQuadra((quadra['id'] as num).toInt(), _fotos);
          enviadas = (resposta['fotos'] as List).length;
          rejeicoes = (resposta['rejeitadas'] as List)
              .whereType<Map>()
              .map((item) => '${item['nome_arquivo'] ?? 'Arquivo'}: ${item['motivo'] ?? 'foto recusada.'}')
              .toList();
        } catch (erro) {
          // A quadra já foi criada: as fotos podem ser enviadas depois em "Minhas quadras".
          erroFotos = erro.toString().replaceFirst('Exception: ', '');
        }
      }

      if (!mounted) return;
      setState(() {
        _quadraCriada = quadra;
        _fotosEnviadas = enviadas;
        _rejeicoesServidor = rejeicoes;
        _erroFotos = erroFotos;
      });
    } on QuadraApiException catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroGeral = erro.mensagem;
        _errosServidor = erro.erros;
      });
    } finally {
      if (mounted) {
        setState(() {
          _enviando = false;
          _etapaEnvio = null;
        });
      }
    }
  }

  void _cadastrarOutra() {
    for (final controller in [_nome, _descricao, _limite, _preco, _cep, _endereco, _numero, _bairro, _cidade]) {
      controller.clear();
    }
    setState(() {
      _piso = null;
      _uf = 'MG';
      _coberta = false;
      _tentouEnviar = false;
      _fotos.clear();
      _fotosRecusadas.clear();
      _quadraCriada = null;
      _fotosEnviadas = 0;
      _rejeicoesServidor = const [];
      _erroFotos = null;
      _erroGeral = null;
      _errosServidor = const {};
    });
  }

  // ------------------------------------------------------------- telas

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ÁREA DO PROPRIETÁRIO',
                style: GoogleFonts.barlowCondensed(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  color: AppTheme.verdeMuzziTennis,
                ),
              ),
              Text(
                'CADASTRAR QUADRA',
                style: GoogleFonts.barlowCondensed(
                  fontSize: 48,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.textoBranco,
                ),
              ),
              const SizedBox(height: 20),
              if (_quadraCriada != null) _sucesso(_quadraCriada!) else _formulario(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _formulario() {
    final tamanhoDescricao = _descricao.text.length;
    final descricaoNoLimite = tamanhoDescricao >= limiteDescricao;
    return Form(
      key: _formKey,
      autovalidateMode: _tentouEnviar ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Secao(
            titulo: 'Dados da quadra',
            icone: Icons.sports_tennis,
            children: [
              _campoTexto(_nome, 'nome', 'Nome da quadra', obrigatorio(limiteNomeQuadra),
                  limite: limiteNomeQuadra, dica: 'Ex.: Arena Central'),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descricao,
                enabled: !_enviando,
                maxLength: limiteDescricao,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
                validator: obrigatorio(limiteDescricao),
                forceErrorText: _errosServidor['descricao'],
                decoration: _decoracao('Descrição', Icons.notes_outlined).copyWith(
                  hintText: 'Conte como é a quadra: iluminação, vestiário, estacionamento...',
                  alignLabelWithHint: true,
                  counterText: '$tamanhoDescricao/$limiteDescricao',
                  helperText: descricaoNoLimite ? 'Limite de $limiteDescricao caracteres atingido.' : null,
                  helperStyle: GoogleFonts.barlow(color: AppTheme.amareloAviso),
                ),
              ),
              const SizedBox(height: 16),
              _linha(
                DropdownButtonFormField<TipoSuperficie>(
                  initialValue: _piso,
                  isExpanded: true,
                  decoration: _decoracao('Tipo de piso', Icons.layers_outlined),
                  validator: (valor) => valor == null ? 'Campo obrigatório.' : _errosServidor['tipo_piso'],
                  items: [
                    for (final tipo in TipoSuperficie.values)
                      DropdownMenuItem(value: tipo, child: Text(tipo.descricao)),
                  ],
                  onChanged: _enviando ? null : (valor) => setState(() => _piso = valor),
                ),
                _InterruptorCoberta(
                  valor: _coberta,
                  onChanged: _enviando ? null : (valor) => setState(() => _coberta = valor),
                ),
              ),
              const SizedBox(height: 16),
              _linha(
                _campoTexto(_limite, 'limite_jogadores', 'Limite de jogadores', validarLimiteJogadores,
                    teclado: TextInputType.number, icone: Icons.group_outlined, dica: 'Ex.: 4'),
                _campoTexto(_preco, 'preco_hora', 'Preço por hora (R\$)', validarPreco,
                    teclado: const TextInputType.numberWithOptions(decimal: true),
                    icone: Icons.payments_outlined,
                    dica: 'Ex.: 80,00'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _Secao(
            titulo: 'Endereço',
            icone: Icons.place_outlined,
            children: [
              _linha(
                _campoTexto(_cep, 'cep', 'CEP', validarCep,
                    teclado: TextInputType.number,
                    formatadores: [CepInputFormatter()],
                    icone: Icons.markunread_mailbox_outlined,
                    dica: '35930-000'),
                DropdownButtonFormField<String>(
                  initialValue: _uf,
                  isExpanded: true,
                  decoration: _decoracao('Estado (UF)', Icons.map_outlined),
                  validator: (valor) => valor == null ? 'Campo obrigatório.' : _errosServidor['estado'],
                  items: [for (final uf in ufs) DropdownMenuItem(value: uf, child: Text(uf))],
                  onChanged: _enviando ? null : (valor) => setState(() => _uf = valor),
                ),
              ),
              const SizedBox(height: 16),
              _linha(
                _campoTexto(_endereco, 'endereco', 'Rua ou avenida', obrigatorio(limiteEndereco),
                    limite: limiteEndereco, icone: Icons.signpost_outlined),
                _campoTexto(_numero, 'numero', 'Número (opcional)', validarNumeroEndereco,
                    limite: limiteNumero, icone: Icons.tag),
              ),
              const SizedBox(height: 16),
              _linha(
                _campoTexto(_bairro, 'bairro', 'Bairro', obrigatorio(limiteBairroCidade),
                    limite: limiteBairroCidade, icone: Icons.holiday_village_outlined),
                _campoTexto(_cidade, 'cidade', 'Cidade', obrigatorio(limiteBairroCidade),
                    limite: limiteBairroCidade, icone: Icons.location_city_outlined, dica: 'Ex.: João Monlevade'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _secaoFotos(),
          if (_erroGeral != null) ...[
            const SizedBox(height: 16),
            Text(_erroGeral!, style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.vermelhoErro)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: _enviando ? null : _cadastrar,
              style: _estiloBotao,
              child: _enviando
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.fundoPreto),
                        ),
                        const SizedBox(width: 12),
                        Text(_etapaEnvio ?? 'Enviando...'),
                      ],
                    )
                  : const Text('CADASTRAR QUADRA'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'A quadra fica ativa e aparece na busca assim que for cadastrada.',
            style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
          ),
        ],
      ),
    );
  }

  Widget _secaoFotos() {
    return _Secao(
      titulo: 'Fotos (opcional)',
      icone: Icons.photo_library_outlined,
      children: [
        Text(
          'JPEG, PNG ou WebP, até 5 MB cada e no máximo $limiteFotos fotos. A primeira vira a capa.',
          style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < _fotos.length; i++) _miniatura(i),
            if (_fotos.length < limiteFotos)
              InkWell(
                onTap: _enviando ? null : _escolherFotos,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 120,
                  height: 90,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.verdeMuzziTennis),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add_photo_alternate_outlined, color: AppTheme.verdeMuzziTennis),
                      const SizedBox(height: 4),
                      Text('Adicionar', style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoBranco)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (_fotosRecusadas.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ListaAvisos(titulo: 'Fotos não adicionadas:', itens: _fotosRecusadas),
        ],
      ],
    );
  }

  Widget _miniatura(int indice) {
    final foto = _fotos[indice];
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(foto.bytes, width: 120, height: 90, fit: BoxFit.cover),
        ),
        if (indice == 0)
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.verdeMuzziTennis,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'CAPA',
                style: GoogleFonts.barlowCondensed(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.fundoPreto,
                ),
              ),
            ),
          ),
        Positioned(
          right: 2,
          top: 2,
          child: IconButton.filled(
            tooltip: 'Remover ${foto.nome}',
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(backgroundColor: AppTheme.fundoPreto.withValues(alpha: 0.8)),
            onPressed: _enviando ? null : () => setState(() => _fotos.removeAt(indice)),
            icon: const Icon(Icons.close, color: AppTheme.textoBranco),
          ),
        ),
      ],
    );
  }

  Widget _sucesso(Map<String, dynamic> quadra) {
    final id = (quadra['id'] as num).toInt();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Secao(
          titulo: 'Quadra cadastrada!',
          icone: Icons.check_circle_rounded,
          children: [
            Text(
              '${quadra['nome']} já está ativa e aparece para os clientes na busca.',
              style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoBranco, height: 1.4),
            ),
            const SizedBox(height: 8),
            Text(
              _fotos.isEmpty
                  ? 'Nenhuma foto enviada. Você pode adicionar fotos em "Minhas quadras".'
                  : '$_fotosEnviadas de ${_fotos.length} foto(s) enviada(s).',
              style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
            ),
            if (_rejeicoesServidor.isNotEmpty) ...[
              const SizedBox(height: 12),
              _ListaAvisos(titulo: 'Fotos recusadas pelo servidor:', itens: _rejeicoesServidor),
            ],
            if (_erroFotos != null) ...[
              const SizedBox(height: 12),
              _ListaAvisos(
                titulo: 'As fotos não foram enviadas:',
                itens: [_erroFotos!, 'Tente de novo pelo botão "Editar" em "Minhas quadras".'],
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Para receber reservas, a quadra também precisa de horários disponíveis.',
              style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.amareloAviso),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton(
              onPressed: () => Navigator.pushNamed(context, '/quadra?id=$id'),
              style: _estiloBotao,
              child: const Text('VER PÁGINA DA QUADRA'),
            ),
            if (AuthSession.instance.ehDonoQuadra)
              OutlinedButton(
                onPressed: () => Navigator.pushReplacementNamed(context, '/minhas-quadras'),
                style: _estiloContorno,
                child: const Text('MINHAS QUADRAS'),
              ),
            OutlinedButton(
              onPressed: _cadastrarOutra,
              style: _estiloContorno,
              child: const Text('CADASTRAR OUTRA'),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ peças

  Widget _campoTexto(
    TextEditingController controller,
    String campoApi,
    String rotulo,
    String? Function(String?) validador, {
    int? limite,
    TextInputType? teclado,
    List<TextInputFormatter>? formatadores,
    IconData? icone,
    String? dica,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_enviando,
      maxLength: limite,
      keyboardType: teclado,
      inputFormatters: formatadores,
      validator: validador,
      forceErrorText: _errosServidor[campoApi],
      decoration: _decoracao(rotulo, icone).copyWith(hintText: dica, counterText: ''),
    );
  }

  Widget _linha(Widget primeiro, Widget segundo) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [primeiro, const SizedBox(height: 16), segundo],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: primeiro),
            const SizedBox(width: 16),
            Expanded(child: segundo),
          ],
        );
      },
    );
  }

  InputDecoration _decoracao(String rotulo, IconData? icone) => InputDecoration(
        labelText: rotulo,
        prefixIcon: icone == null ? null : Icon(icone),
        border: const OutlineInputBorder(),
      );

  ButtonStyle get _estiloBotao => ElevatedButton.styleFrom(
        backgroundColor: AppTheme.verdeMuzziTennis,
        foregroundColor: AppTheme.fundoPreto,
        disabledBackgroundColor: AppTheme.bordaPreta,
        disabledForegroundColor: AppTheme.textoCinza,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        textStyle: GoogleFonts.barlowCondensed(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1),
      );

  ButtonStyle get _estiloContorno => OutlinedButton.styleFrom(
        foregroundColor: AppTheme.textoBranco,
        side: const BorderSide(color: AppTheme.verdeMuzziTennis),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        textStyle: GoogleFonts.barlowCondensed(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1),
      );
}

class _Secao extends StatelessWidget {
  final String titulo;
  final IconData icone;
  final List<Widget> children;

  const _Secao({required this.titulo, required this.icone, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: AppTheme.verdeMuzziTennis),
              const SizedBox(width: 10),
              Text(
                titulo,
                style: GoogleFonts.barlowCondensed(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textoBranco,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    );
  }
}

class _InterruptorCoberta extends StatelessWidget {
  final bool valor;
  final ValueChanged<bool>? onChanged;

  const _InterruptorCoberta({required this.valor, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.textoCinza.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(valor ? Icons.roofing : Icons.wb_sunny_outlined, color: AppTheme.textoCinza),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              valor ? 'Quadra coberta' : 'Quadra descoberta',
              style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoBranco),
            ),
          ),
          Switch(value: valor, activeThumbColor: AppTheme.verdeMuzziTennis, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _ListaAvisos extends StatelessWidget {
  final String titulo;
  final List<String> itens;

  const _ListaAvisos({required this.titulo, required this.itens});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.vermelhoErro.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.vermelhoErro),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: GoogleFonts.barlow(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textoBranco),
          ),
          const SizedBox(height: 4),
          for (final item in itens)
            Text('• $item', style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoBranco, height: 1.4)),
        ],
      ),
    );
  }
}
