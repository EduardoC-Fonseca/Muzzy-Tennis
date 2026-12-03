import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/services/usuarios_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/services/auth_session.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final UsuariosService _servico = UsuariosService();
  final TextEditingController _nomeController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  late Future<Map<String, dynamic>> _consulta;
  String _papel = 'todos';
  String _situacao = 'todos';
  int _pagina = 1;

  @override
  void initState() {
    super.initState();
    _consulta = _servico.listarUsuarios();
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _consultar({int pagina = 1}) {
    setState(() {
      _pagina = pagina;
      _consulta = _servico.listarUsuarios(
        nome: _nomeController.text,
        email: _emailController.text,
        papel: _papel == 'todos' ? null : _papel,
        status: _situacao == 'todos' ? null : _situacao == 'ativos',
        pagina: pagina,
        porPagina: 20,
      );
    });
  }

  void _limparFiltros() {
    _nomeController.clear();
    _emailController.clear();
    setState(() {
      _papel = 'todos';
      _situacao = 'todos';
      _pagina = 1;
      _consulta = _servico.listarUsuarios();
    });
  }

  InputDecoration _decoracao(String texto) {
    return InputDecoration(
      hintText: texto,
      hintStyle: GoogleFonts.barlow(color: AppTheme.textoCinza),
      filled: true,
      fillColor: AppTheme.fundoPreto,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppTheme.bordaPreta),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppTheme.verdeMuzziTennis),
      ),
    );
  }

  Future<void> _alterarStatusUsuario(Map<String, dynamic> usuario) async {
    final usuarioId = usuario['id'] as int;
    final nome = usuario['nome']?.toString() ?? 'Usuário';
    final ativo = usuario['status'] == true;
    final novoStatus = !ativo;

    if (ativo && usuarioId == AuthSession.instance.usuario?['id']) {
      return;
    }

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (contextoDialogo) => AlertDialog(
        title: Text(novoStatus ? 'Reativar usuário?' : 'Desativar usuário?'),
        content: Text(
          novoStatus ? 'Deseja reativar a conta de $nome? Reservas canceladas anteriormente não serão restauradas.' : 'Deseja desativar a conta de $nome?\n\n'
              'Essa operação pode cancelar reservas e gerar estornos. A reativação da conta não restaura reservas canceladas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contextoDialogo, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(contextoDialogo, true),
            child: Text(novoStatus ? 'Reativar' : 'Desativar'),
          ),
        ],
      ),
    );

    if (confirmado != true || !mounted) return;

    try {
      final resultado = await _servico.alterarStatusUsuario(
        usuarioId: usuarioId,
        ativo: novoStatus,
      );

      if (!mounted) return;
      final reservasCanceladas = resultado['reservas_canceladas'] ?? 0;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            novoStatus ? 'Usuário $nome reativado com sucesso.' : 'Usuário $nome desativado com sucesso. Reservas canceladas: $reservasCanceladas.',
          ),
        ),
      );

      _consultar(pagina: _pagina);
    } 
    catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao alterar a situação do usuário: $erro'),
        ),
      );
    }
  }

  Widget _campoPesquisa(
    String rotulo,
    String dica,
    TextEditingController controller,
  ) {
    return SizedBox(
      width: 240,
      child: TextField(
        controller: controller,
        onSubmitted: (_) => _consultar(),
        style: GoogleFonts.barlow(color: AppTheme.textoBranco),
        decoration: _decoracao(dica).copyWith(labelText: rotulo),
      ),
    );
  }

  Widget _filtros() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _campoPesquisa('Nome', 'Pesquisar nome', _nomeController),
          _campoPesquisa('E-mail', 'Pesquisar e-mail', _emailController),
          SizedBox(
            width: 190,
            child: DropdownButtonFormField<String>(
              key: ValueKey('papel-$_papel'),
              initialValue: _papel,
              dropdownColor: AppTheme.superficiePreta,
              isExpanded: true,
              decoration: _decoracao('Papel').copyWith(labelText: 'Papel'),
              items: const [
                DropdownMenuItem(value: 'todos', child: Text('Todos os papéis')),
                DropdownMenuItem(value: 'administrador', child: Text('Administrador')),
                DropdownMenuItem(value: 'dono_quadra', child: Text('Proprietário')),
              ],
              onChanged: (valor) {
                if (valor != null) setState(() => _papel = valor);
              },
            ),
          ),
          SizedBox(
            width: 170,
            child: DropdownButtonFormField<String>(
              key: ValueKey('situacao-$_situacao'),
              initialValue: _situacao,
              dropdownColor: AppTheme.superficiePreta,
              isExpanded: true,
              decoration: _decoracao('Situação').copyWith(labelText: 'Situação'),
              items: const [
                DropdownMenuItem(value: 'todos', child: Text('Todos')),
                DropdownMenuItem(value: 'ativos', child: Text('Ativos')),
                DropdownMenuItem(value: 'inativos', child: Text('Inativos')),
              ],
              onChanged: (valor) {
                if (valor != null) setState(() => _situacao = valor);
              },
            ),
          ),
          ElevatedButton.icon(
            onPressed: _consultar,
            icon: const Icon(Icons.search_rounded),
            label: const Text('PESQUISAR'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.verdeMuzziTennis,
              foregroundColor: AppTheme.fundoPreto,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _limparFiltros,
            icon: const Icon(Icons.filter_alt_off_outlined),
            label: const Text('LIMPAR'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.textoBranco,
              side: const BorderSide(color: AppTheme.bordaPreta),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
            ),
          ),
        ],
      ),
    );
  }

  String _papelLegivel(dynamic papel) {
    return switch (papel?.toString()) {
      'administrador' => 'Administrador',
      'dono_quadra' => 'Proprietário',
      'cliente' => 'Cliente',
      _ => 'Não informado',
    };
  }

  String _dataLegivel(dynamic data) {
    final valor = data?.toString() ?? '';
    if (valor.length < 10) return '—';
    final partes = valor.substring(0, 10).split('-');
    if (partes.length != 3) return '—';
    return '${partes[2]}/${partes[1]}/${partes[0]}';
  }

  Widget _status(bool ativo) {
    final cor = ativo ? AppTheme.verdeMuzziTennis : AppTheme.laranjaOcupado;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ativo ? const Color(0xFF293B24) : const Color(0xFF432F20),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        ativo ? 'ATIVO' : 'INATIVO',
        style: GoogleFonts.barlowCondensed(
          fontWeight: FontWeight.w800,
          fontSize: 13,
          color: cor,
        ),
      ),
    );
  }

  Widget _celulaTexto(dynamic texto, {double largura = 140, bool negrito = false}) {
    return SizedBox(
      width: largura,
      child: Text(
        (texto == null || texto.toString().trim().isEmpty) ? '—' : texto.toString(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.barlow(
          color: AppTheme.textoBranco,
          fontSize: 14,
          fontWeight: negrito ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
  }

  Widget _tabela(List<Map<String, dynamic>> usuarios) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Scrollbar(
          thumbVisibility: false,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                columnSpacing: 24,
                headingTextStyle: GoogleFonts.barlowCondensed(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.verdeMuzziTennis,
                ),
                dataRowMinHeight: 60,
                dataRowMaxHeight: 76,
                columns: const [
                  DataColumn(label: Text('ID')),
                  DataColumn(label: Text('NOME')),
                  DataColumn(label: Text('E-MAIL')),
                  DataColumn(label: Text('TELEFONE')),
                  DataColumn(label: Text('PAPEL')),
                  DataColumn(label: Text('SITUAÇÃO')),
                  DataColumn(label: Text('CADASTRO')),
                  DataColumn(label: Text('AÇÕES')),
                ],
                rows: usuarios.map((usuario) {
                  final ativo = usuario['status'] == true;
                  final usuarioAtualId = AuthSession.instance.usuario?['id'];
                  final ehPropriaConta = usuarioAtualId != null && usuario['id'] == usuarioAtualId;
                  return DataRow(
                    cells: [
                      DataCell(Text(usuario['id']?.toString() ?? '—')),
                      DataCell(_celulaTexto(usuario['nome'], largura: 175, negrito: true)),
                      DataCell(_celulaTexto(usuario['email'], largura: 210)),
                      DataCell(_celulaTexto(usuario['telefone'], largura: 125)),
                      DataCell(_celulaTexto(_papelLegivel(usuario['papel']), largura: 110)),
                      DataCell(_status(ativo)),
                      DataCell(
                        _celulaTexto(
                          _dataLegivel(usuario['criado_em']),
                          largura: 100,
                        ),
                      ),
                      DataCell(
                        ehPropriaConta ? const Text('Sua conta') : TextButton(
                          onPressed: () => _alterarStatusUsuario(usuario),
                            child: Text(
                                ativo ? 'Desativar' : 'Reativar',
                            ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _conteudo() {
    return FutureBuilder<Map<String, dynamic>>(
      future: _consulta,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(48),
            child: Center(
              child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis),
            ),
          );
        }

        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              children: [
                const Icon(Icons.error_outline, size: 36, color: AppTheme.laranjaOcupado),
                const SizedBox(height: 12),
                Text(
                  snapshot.error.toString().replaceFirst('Exception: ', ''),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.barlow(color: AppTheme.textoBranco),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => _consultar(pagina: _pagina),
                  child: const Text('TENTAR NOVAMENTE'),
                ),
              ],
            ),
          );
        }

        final dados = snapshot.data!;
        final usuarios = (dados['itens'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
        final total = dados['total'] as int;
        final totalPaginas = dados['total_paginas'] as int;

        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppTheme.superficiePreta,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.bordaPreta),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'USUÁRIOS CADASTRADOS',
                        style: GoogleFonts.barlowCondensed(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textoBranco,
                        ),
                      ),
                    ),
                    Text(
                      '$total encontrado(s)',
                      style: GoogleFonts.barlow(color: AppTheme.textoCinza),
                    ),
                    const SizedBox(width: 16),
                    IconButton(
                      tooltip: 'Atualizar listagem',
                      onPressed: () => _consultar(pagina: _pagina),
                      icon: const Icon(Icons.refresh_rounded,
                          color: AppTheme.verdeMuzziTennis),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.bordaPreta),
              if (usuarios.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(48),
                  child: Text(
                    'Nenhum usuário encontrado com os filtros selecionados.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.barlow(color: AppTheme.textoCinza),
                  ),
                )
              else
                _tabela(usuarios),
              const Divider(height: 1, color: AppTheme.bordaPreta),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Página anterior',
                      onPressed: _pagina > 1 ? () => _consultar(pagina: _pagina - 1) : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Text(
                      'Página $_pagina de ${totalPaginas == 0 ? 1 : totalPaginas}',
                      style: GoogleFonts.barlow(color: AppTheme.textoBranco),
                    ),
                    IconButton(
                      tooltip: 'Próxima página',
                      onPressed: _pagina < totalPaginas ? () => _consultar(pagina: _pagina + 1) : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.fundoPreto,
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(48, 24, 48, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ÁREA ADMINISTRATIVA',
                    style: GoogleFonts.barlowCondensed(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      color: AppTheme.verdeMuzziTennis,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'GERENCIAMENTO DE USUÁRIOS',
                    style: GoogleFonts.barlowCondensed(
                      fontSize: 48,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.textoBranco,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Consulte e filtre os usuários cadastrados no Muzzi Tennis.',
                    style: GoogleFonts.barlow(
                      fontSize: 16,
                      color: AppTheme.textoCinza,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _filtros(),
                  const SizedBox(height: 20),
                  _conteudo(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}