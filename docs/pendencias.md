# Muzzi Tennis — Pendências

Decisões em aberto, divergências entre artefatos e definições que faltam para concluir tarefas da EAP. A referência são os artefatos de gerenciamento (Documento de Visão, Cronograma/EAP, Riscos e Modelo de Dados). O `README.md` da raiz está desatualizado e não serve de base.

Ao resolver um item, registre a decisão e a data e mova-o para **Resolvidas**.

**Legenda de prioridade:** 🔴 bloqueia uma tarefa próxima · 🟡 precisa estar resolvido antes da entrega · ⚪ ajuste de documentação

## Abertas

### P01 — Ajustar os tipos de piso do front-end ao modelo de dados 🔴

- **Origem:** decisão D4 em [`db/modelo_dados.md`](db/modelo_dados.md).
- **Situação:** o modelo de dados e o backend usam `saibro`, `rapida`, `grama`, `sintetico` no enum `tipo_piso`. O Flutter ([`frontend/lib/models/tipo_superficie.dart`](../frontend/lib/models/tipo_superficie.dart)) usa `saibro`, `dura`, `gramaSintetica`, `carpete`.
- **Ação:** atualizar o enum do Flutter para os valores do modelo de dados. O backend rejeita qualquer valor fora do enum, então o cadastro e a busca de quadras falham enquanto isso não for feito.
- **Responsáveis:** Front-end, com apoio do Backend (risco R4).
- **Bloqueia:** a integração das tarefas 51 (cadastro) e 56 (consulta) com a API.

### P02 — Sincronizar o diagrama no dbdiagram.io ⚪

- **Situação:** o PDF [`db/modelo_dados.pdf`](db/modelo_dados.pdf) foi editado diretamente para refletir D1, D2 e D6. O projeto original no dbdiagram.io continua com a versão antiga.
- **Ação:** aplicar as mesmas mudanças no dbdiagram.io, para que uma nova exportação não desfaça as correções:
  - remover o NN de `usuarios.senha_hash`;
  - trocar o tipo de `usuarios.status` para `boolean`;
  - remover os enums `status_usuario` e `quem_cancelou`.

## Resolvidas

| ID | Decisão | Impacto na implementação | Data |
|---|---|---|---|
| D1 | O cliente não faz login: é gravado em `usuarios` sem senha (`senha_hash` anulável). | Modelo `Usuario`; a reserva cria ou reutiliza o cliente pelo e-mail. | 21/11/2026 |
| D2 | Enum `quem_cancelou` descartado: `cancelado_por_id` identifica quem cancelou e nulo significa o sistema. | Modelo `Cancelamento`. | 21/11/2026 |
| D6 | `usuarios.status` passa a ser boolean (`true` = ativo). | Modelo `Usuario`; enum `status_usuario` removido. | 22/11/2026 |
| Identificação do cliente | Segue o modelo de dados: `nome` e `email` obrigatórios (o e-mail é único e identifica o cliente), `telefone` opcional. | Tarefa 14: schema da reserva. Tarefas 18/49: o cliente consulta só pelo código da reserva (`GET /reservas/{codigo}`, sem e-mail), como recebe no e-mail; em 01/12/2026, o cancelamento também passou a exigir só o código. O dono consulta as reservas das suas quadras (`GET /quadras/minhas/reservas`, com busca pelo nome da quadra); o administrador não. | 22/11/2026 |
| Pagamento | **Pagamento simulado**, sem provedor externo nesta entrega. Fica isolado em um serviço que pode ser trocado por um provedor real depois. | Tarefas 15, 53 e 54. Na tarefa 15: `app/services/provedor_pagamento.py` (`ProvedorSimulado`, configuração `PAGAMENTO_PROVEDOR`); o campo `resultado_simulado` demonstra a recusa (CT13). Na tarefa 53, a expiração usa o mesmo serviço: `expirar_reservas_vencidas` (rotina em `app/core/agendador.py`). | 22/11/2026 |
| Estorno | Cancelamento feito com pelo menos 24 horas de antecedência devolve **100%** do valor pago. Com menos de 24 horas, o cancelamento é bloqueado (CT06). | Tarefas 16 e 54. Configuração `ESTORNO_PERCENTUAL_DENTRO_PRAZO`. Na tarefa 16: o cancelamento grava o `percentual_estorno` e a resposta traz o `valor_estorno`; reserva ainda não paga pode ser cancelada a qualquer momento, sem estorno. Na tarefa 54: `app/services/estorno_service.py` registra um estorno por pagamento aprovado e o envia ao provedor (`ProvedorPagamento.estornar`); estornos pendentes por falha do provedor são reenviados pela rotina periódica. | 22/11/2026 |
| Validação de fotos (CT09) | Aceitar apenas tipos de arquivo suportados (imagens JPEG, PNG e WebP, até o tamanho máximo). Um arquivo fora da regra é rejeitado e o endpoint devolve um aviso com o motivo. Não há moderação de conteúdo. | Tarefa 12: implementado (verificação pela assinatura do arquivo, 5 MB, até 10 fotos por quadra). | 22/11/2026 |
| Notificação ao dono (CT14) | O dono da quadra recebe um **aviso por e-mail** quando uma reserva é cancelada. | Tarefa 16: implementado em `app/services/notificacao.py` (configurações `SMTP_*` e `EMAIL_REMETENTE`; sem `SMTP_HOST`, o e-mail vai para o log da API). O envio acontece depois da resposta e uma falha não desfaz o cancelamento. | 22/11/2026 |
| E-mails ao cliente (tarefa 69) | O cliente recebe por e-mail a confirmação da reserva com o **código da reserva** e o **link da tela de cancelamento**, que já traz o código (desde 01/12/2026, o código basta para cancelar). | Tarefa 69 (adicionada ao cronograma): `confirmacao_da_reserva_ao_cliente` (na criação) e `confirmacao_do_pagamento_ao_cliente` (no pagamento aprovado) em `app/services/notificacao.py`. O link é `FRONTEND_URL` + `FRONTEND_ROTA_CANCELAMENTO` + `?codigo=...` (padrão `http://localhost:8080/#/cancelar-reserva`). **Falta no front-end:** a rota `/cancelar-reserva` (contrato, seção 6.14.1). | 29/11/2026 |
| Desativação de contas (tarefa 21) | Cliente desativado: as reservas **não pagas** são canceladas, o horário é liberado e o pagamento dá `403 CLIENTE_INATIVO`; as já pagas continuam. Dono desativado: as reservas aguardando pagamento e confirmadas das quadras dele com horário futuro são canceladas, com **estorno de 100%** sem a regra das 24 horas. O motivo vai em `cancelamentos.motivo`, o administrador em `cancelado_por_id`, e cada cliente recebe um e-mail. A reativação não restaura as reservas. | `reserva_service.cancelar_reservas_do_usuario_desativado`, chamado por `usuario_service.alterar_status`; contrato 6.19. Definido pelo usuário em 01/12/2026. | 01/12/2026 |
| Avaliações (tarefas 24 e 25) | O cliente avalia **pelo código da reserva**, sem login, como no cancelamento. Só a reserva **concluída** pode ser avaliada, uma vez, sem edição. A reserva confirmada vira `concluida` quando o horário termina (não havia nada que fizesse essa transição). Na página da quadra, o autor aparece como primeiro nome e inicial do sobrenome ("Ana C."), sem e-mail. A nota média é calculada a cada consulta, com uma casa decimal, sem coluna guardada. Na conclusão, o cliente recebe um **e-mail pedindo a avaliação**, com o link da tela de avaliação (uma vez; não vai a cliente desativado). | `reserva_service.concluir_reservas_encerradas` (na rotina periódica de `app/core/agendador.py`) e `atualizar_situacao` (na consulta e na avaliação); `app/services/avaliacao_service.py`; `notificacao.pedido_de_avaliacao_ao_cliente`, com o link `FRONTEND_URL` + `FRONTEND_ROTA_AVALIACAO` + `?codigo=...` (padrão `http://localhost:8080/#/avaliar-reserva`). **Falta no front-end:** a rota `/avaliar-reserva` (contrato, seção 6.20.1). Contrato 6.20 e 6.21. Interpretação do backend, a confirmar com a equipe. | 01/12/2026 |
| Regras de negócio adicionais | Continuam valendo: horários (slots) de **1 hora** e no máximo **2 reservas por dia por cliente**. | Tarefas 20/52 (slots) e 14 (limite diário). Configurações `DURACAO_SLOT_MINUTOS` e `LIMITE_RESERVAS_DIA_CLIENTE`. Na tarefa 14, o limite foi interpretado como **reservas ativas (aguardando pagamento, confirmadas ou concluídas) para a mesma data do horário**, somando todas as quadras. | 22/11/2026 |
| P03 — Cadastro de donos e administradores | O dono se cadastra sozinho pela tela `/cadastro-login` (link "Cadastre-se aqui" do login), em `POST /auth/registro`. A conta fica **ativa na hora, sem aprovação**: o administrador pode desativá-la depois (CT17/CT18). Administradores **não** têm cadastro público e são criados por script (`app.scripts.criar_usuario --papel administrador`). E-mail já usado, inclusive por cliente, devolve `409 EMAIL_JA_CADASTRADO`. | Endpoint `POST /auth/registro` (fora das tarefas da EAP, necessário para a tela do front-end); contrato v0.3.0, seção 6.4. | 24/11/2026 |
| Atualizar o PDF do modelo de dados | PDF editado com D1, D2 e D6. | Falta só sincronizar o dbdiagram.io (P02). | 22/11/2026 |
