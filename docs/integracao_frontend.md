# Muzzi Tennis — Contrato de Integração Front-end ↔ Backend

Contrato da API REST consumida pelo front-end Flutter: convenções, autenticação, formato de erros, enums, endpoints e o mapeamento dos campos das telas. Mitiga o risco **R4** (falhas na integração entre front-end e backend) de [`gerenciamento/documento_riscos.md`](gerenciamento/documento_riscos.md).

> **Regra de manutenção:** este documento é atualizado **no mesmo commit** de qualquer mudança no backend que afete a integração: endpoint novo ou alterado, campo, regra de validação, código de erro ou enum. Cada mudança entra no [Histórico de alterações](#histórico-de-alterações).
>
> A referência executável é o OpenAPI gerado pela API (`/docs` e `/openapi.json`). Se houver divergência entre ele e este documento, o código vale e o documento deve ser corrigido.

**Versão do contrato:** 0.21.0 · **Última atualização:** 01/12/2026

---

## 1. Ambiente

| Item | Valor (desenvolvimento) |
|---|---|
| URL base da API | `http://localhost:8000/api` (sem versão no caminho) |
| Front pelo `docker-compose.yml` da raiz | `http://localhost:8080`. O nginx do front repassa `/api/` e `/uploads/` para a API, então o app usa caminhos relativos (`Uri.base.resolve('/api/...')`) e fica na mesma origem da API |
| Documentação interativa (Swagger) | `http://localhost:8000/docs` |
| Especificação OpenAPI | `http://localhost:8000/openapi.json` |
| Arquivos enviados (fotos) | `http://localhost:8000` + campo `url` (ex.: `http://localhost:8000/uploads/quadras/1/abc.jpg`) |
| CORS | Origens liberadas por `CORS_ORIGINS` no `.env` do backend (padrão: `localhost:3000`, `localhost:8080`, `127.0.0.1:8080`) |

> **Flutter web:** rode com uma porta fixa liberada no CORS, por exemplo `flutter run -d chrome --web-port 8080`. Para usar outra porta, inclua a origem em `CORS_ORIGINS`.

Recomendação: centralizar a URL base num único lugar do app (ex.: `const apiBaseUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8000/api');`).

## 2. Convenções

| Assunto | Regra |
|---|---|
| Formato | JSON UTF-8 (`Content-Type: application/json`), exceto o login (form-urlencoded) e o envio de fotos (multipart). |
| Nomes de campos | `snake_case`, iguais ao [modelo de dados](db/modelo_dados.md). |
| IDs | Inteiros. |
| Datas e horas (registros) | Momentos como `criado_em` vêm em ISO 8601 no **horário de Brasília** (`FUSO_HORARIO`), com o deslocamento explícito (ex.: `2026-11-30T12:25:35.132006-03:00`). Para exibir, basta formatar a data e a hora do texto; `DateTime.parse(s)` também lê o deslocamento e devolve o instante correto (em UTC no Dart). O banco continua guardando UTC. |
| Datas e horas dos horários de quadra | `data` em `AAAA-MM-DD` e `hora_inicio`/`hora_fim` em `HH:MM`, **sem fuso**: já são o horário local da quadra (`America/Sao_Paulo`). **Não converta**. Na entrada, a hora aceita `HH:MM` ou `HH:MM:SS` (os segundos são descartados). |
| Valores monetários | Na resposta, sempre **número** (ex.: `95.5`). Na requisição, aceita número ou texto (`80`, `"80.00"`), com no máximo 2 casas decimais. |
| Enums | Texto minúsculo, exatamente como na [seção 5](#5-enums). Qualquer outro valor é rejeitado. |
| Listagens paginadas | Parâmetros `pagina` (a partir de 1, padrão 1) e `por_pagina` (1–100, padrão 20). Resposta: `{"itens": [...], "total": 42, "pagina": 1, "por_pagina": 20, "total_paginas": 3}`. Uma página além da última devolve `itens: []`, não erro. |
| Campos opcionais | Podem ser omitidos ou enviados como `null`. Na resposta, o campo sempre aparece (com `null` quando vazio). |
| Campos desconhecidos | Nos corpos de criação, campos fora do contrato são **rejeitados** (422), o que evita erros de digitação silenciosos. |
| Espaços | O backend remove espaços no início e no fim dos textos. Um texto só de espaços conta como vazio. |

## 3. Autenticação

| Perfil | Faz login? | Como acessa |
|---|---|---|
| `cliente` | **Não** | Reserva e paga informando os dados de identificação e o código da reserva (6.12 e 6.13). |
| `dono_quadra` | Sim | Cria a própria conta em `POST /auth/registro` (ver 6.4) e depois faz login. Sessão JWT. |
| `administrador` | Sim | Conta criada só pela equipe, por script (não há cadastro público). Sessão JWT. |

O JWT pode chegar à API de **duas formas**. Se as duas vierem, vale o cabeçalho `Authorization`.

| Forma | Quem usa | CSRF |
|---|---|---|
| Cookie HttpOnly `muzzi_session`, gravado pelo login | **Front web (Flutter)**. O navegador envia o cookie sozinho; o app não lê nem guarda o token | Escritas (`POST`, `PUT`, `PATCH`, `DELETE`) exigem o cabeçalho `X-CSRF-Token` |
| Cabeçalho `Authorization: Bearer <token>`, com o `access_token` do corpo do login | Swagger (botão *Authorize*), testes, clientes que não são navegador | Não exigido (não há cookie) |

### Fluxo do front web (cookie)

1. `POST /auth/login` com `username` (e-mail) e `password` em **form-urlencoded** (padrão OAuth2), não JSON. A resposta grava o cookie e traz o token CSRF no cabeçalho `X-CSRF-Token`.
2. Leituras (`GET`) só precisam do cookie, que o navegador envia sozinho.
3. Escritas: envie `X-CSRF-Token: <token>`. Se o app recarregar e perder o token, recupere com `GET /auth/csrf` (6.3.1). Sem ele, a resposta é `403 CSRF_INVALIDO`.
4. A sessão expira em **60 minutos** (`ACCESS_TOKEN_EXPIRE_MINUTES`). Ao receber `401`, mande o usuário para o login.
5. Conta desativada pelo administrador recebe `403` com `code = USUARIO_INATIVO`, **mesmo com uma sessão ainda válida** (CT17). Mostre a mensagem e encerre a sessão.
6. Sair: `POST /auth/logout` com `X-CSRF-Token` (6.3.2).

O login recusa navegadores em origens não liberadas (`403 ORIGEM_NAO_PERMITIDA`). São aceitas: a mesma origem da API, as origens de `CORS_ORIGINS` e requisições sem cabeçalho `Origin`.

```dart
final resp = await http.post(
  Uri.parse('$apiBaseUrl/auth/login'),
  body: {'username': email, 'password': senha}, // Map → form-urlencoded
);
final csrf = resp.headers['x-csrf-token']; // guardar em memória para as escritas
// Fora do navegador (sem cookie): jsonDecode(resp.body)['access_token'] → Authorization: Bearer
```

## 4. Formato de erros

Toda resposta de erro (4xx) tem o mesmo formato:

```json
{ "detail": "Mensagem legível para o usuário.", "code": "CODIGO_ESTAVEL" }
```

- `detail`: mensagem em português, pronta para exibir.
- `code`: identificador estável. **Decida o comportamento da tela pelo `code`**, nunca pelo texto do `detail`, que pode mudar.
- Alguns erros trazem campos extras, como `erros` e `rejeitadas`, descritos abaixo.

### 4.1 Erro de validação (`422`, `code = VALIDACAO`)

Indica quais campos corrigir (CT08). `campo` é o nome do campo do contrato; em listas, inclui o índice (ex.: `fotos.0`).

```json
{
  "detail": "Dados inválidos.",
  "code": "VALIDACAO",
  "erros": [
    { "campo": "descricao", "mensagem": "Máximo de 500 caracteres." },
    { "campo": "cep", "mensagem": "CEP inválido. Use o formato 00000-000." }
  ]
}
```

Sugestão: converter `erros` num `Map<String, String>` e usar como `errorText` de cada `TextFormField`.

### 4.2 Códigos de erro

| HTTP | `code` | Quando | Sugestão na interface |
|---|---|---|---|
| 401 | `NAO_AUTENTICADO` | Sem token (`"Faça login para acessar este recurso."`), token inválido ou expirado | Redirecionar para o login |
| 401 | `CREDENCIAIS_INVALIDAS` | Login com e-mail ou senha errados | Mensagem no formulário de login |
| 403 | `USUARIO_INATIVO` | Conta desativada pelo administrador (no login ou em qualquer requisição com um token já emitido) | Mensagem e logout |
| 403 | `ACESSO_NEGADO` | Perfil sem permissão, ou recurso de outro proprietário | Mensagem "sem permissão" |
| 403 | `CSRF_INVALIDO` | Escrita autenticada por cookie sem `X-CSRF-Token` válido | Buscar o token em `GET /auth/csrf` e repetir |
| 403 | `ORIGEM_NAO_PERMITIDA` | Login vindo de uma origem fora de `CORS_ORIGINS` | Erro de configuração: liberar a origem no backend |
| 404 | `NAO_ENCONTRADO` | Recurso genérico ou endereço inexistente | — |
| 405 | `METODO_NAO_PERMITIDO` | Método HTTP errado para o endereço (ex.: `PUT` onde só há `GET`) | Erro de programação: revisar a chamada |
| 404 | `QUADRA_NAO_ENCONTRADA` | Quadra inexistente | — |
| 404 | `HORARIO_NAO_ENCONTRADO` | Horário inexistente ou de outra quadra | — |
| 409 | `HORARIO_RESERVADO` | Tentativa de alterar ou remover um horário reservado (CT12) | Explicar que horários reservados são preservados |
| 409 | `HORARIO_PASSADO` | Tentativa de alterar, remover ou reservar um horário que já começou | Esconder as ações de horários passados |
| 409 | `HORARIO_INDISPONIVEL` | Reserva de um horário que outro cliente reservou ou que o dono bloqueou (CT02, ver 6.12) | Recarregar a disponibilidade e pedir outro horário |
| 422 | `LIMITE_JOGADORES_EXCEDIDO` | Reserva acima do limite de jogadores da quadra; traz `limite_jogadores` (CT04) | Erro no campo, com o máximo |
| 422 | `LIMITE_RESERVAS_DIA` | Cliente com 2 reservas ativas na mesma data; traz `limite` | Mensagem `detail` |
| 403 | `CLIENTE_INATIVO` | Reserva, pagamento ou avaliação com o e-mail de um cliente desativado | Mensagem `detail` |
| 409 | `RESERVA_CONFLITO` | Duas primeiras reservas simultâneas com o mesmo e-mail novo (raro) | Repetir o envio |
| 402 | `PAGAMENTO_RECUSADO` | Pagamento não aprovado (CT13, ver 6.13) | Mostrar `detail` e oferecer nova tentativa |
| 404 | `RESERVA_NAO_ENCONTRADA` | Código de reserva inexistente (consulta, pagamento, cancelamento e avaliação) | Pedir para conferir o código |
| 409 | `RESERVA_EXPIRADA` | Prazo para pagar terminou (CT03); o horário foi liberado | Reservar de novo |
| 409 | `RESERVA_JA_CONFIRMADA` | Pagamento de uma reserva já paga | Mostrar a reserva confirmada |
| 409 | `RESERVA_CANCELADA` / `RESERVA_CONCLUIDA` | Pagamento ou cancelamento de reserva já cancelada ou concluída | Mostrar `detail` |
| 422 | `PRAZO_CANCELAMENTO_EXCEDIDO` | Cancelamento de reserva confirmada a menos de 24 horas do início (CT06, ver 6.14); traz `antecedencia_minima_horas` | Mostrar `detail` |
| 422 | `AVALIACAO_NAO_PERMITIDA` | Avaliação de reserva que não está concluída (CT20, ver 6.20); traz `status_reserva` | Mostrar `detail`: só quem usou a quadra avalia |
| 409 | `AVALIACAO_JA_REALIZADA` | A reserva já foi avaliada (uma avaliação por reserva) | Mostrar a avaliação já feita (`GET /reservas/{codigo}`) |
| 409 | `HORARIO_COM_HISTORICO` | Remover um horário que já teve reservas (canceladas ou expiradas) | Sugerir bloquear o horário |
| 409 | `HORARIO_JA_CADASTRADO` | Geração simultânea criou o mesmo horário (raro) | Repetir a operação |
| 422 | `PERIODO_SEM_DATAS` | Nenhuma data do período cai nos dias da semana escolhidos | Mensagem no formulário |
| 422 | `PERIODO_INVALIDO` | Na listagem de horários ou de reservas, `data_fim` antes de `data_inicio` (nos horários, também período acima de 92 dias) | Ajustar o filtro |
| 404 | `FOTO_NAO_ENCONTRADA` | Foto inexistente ou de outra quadra | — |
| 404 | `USUARIO_NAO_ENCONTRADO` | Usuário inexistente na gestão de usuários (ver 6.19) | — |
| 422 | `DESATIVAR_PROPRIA_CONTA` | O administrador tentou desativar a própria conta (ver 6.19) | Esconder a ação na linha do próprio administrador |
| 409 | `EMAIL_JA_CADASTRADO` | Cadastro de dono com e-mail já usado por outra conta (ver 6.4) | Erro no campo e-mail, com link para o login |
| 422 | `VALIDACAO` | Campos inválidos ou ausentes (ver 4.1) | Erro em cada campo |
| 422 | `FOTOS_REJEITADAS` | Nenhuma foto do envio foi aceita (ver 6.6) | Listar `rejeitadas[].motivo` |

## 5. Enums

| Enum | Valores | Rótulo sugerido na tela |
|---|---|---|
| `papel_usuario` | `cliente`, `dono_quadra`, `administrador` | Cliente, Dono de quadra, Administrador |
| `tipo_piso` | `saibro`, `rapida`, `grama`, `sintetico` | Saibro, Rápida, Grama, Sintética |
| `status_horario` | `disponivel`, `reservado`, `bloqueado` | Disponível, Reservado, Bloqueado |
| `status_reserva` | `aguardando_pagamento`, `confirmada`, `cancelada`, `expirada`, `concluida` | Aguardando pagamento, Confirmada, Cancelada, Expirada, Concluída (a confirmada vira `concluida` quando o horário termina; ver 6.20) |
| `status_pagamento` | `pendente`, `pago`, `falhou`, `estornado`, `estornado_parcialmente` | Pendente, Pago, Recusado, Estornado, Estornado parcialmente |
| `metodo_pagamento` | `pix`, `cartao_credito`, `cartao_debito` | Pix, Cartão de crédito, Cartão de débito |
| `status_estorno` | `pendente`, `processado`, `recusado` | Em processamento, Devolvido, Não devolvido |

> ⚠️ **Pendência P01** ([`pendencias.md`](pendencias.md)): o enum `TipoSuperficie` do Flutter (`saibro`, `dura`, `gramaSintetica`, `carpete`) **não** corresponde a `tipo_piso`. Sugestão de substituição:
>
> ```dart
> enum TipoPiso {
>   saibro('saibro', 'Saibro'),
>   rapida('rapida', 'Rápida'),
>   grama('grama', 'Grama'),
>   sintetico('sintetico', 'Sintética');
>
>   final String api;        // valor enviado/recebido na API
>   final String descricao;  // rótulo exibido
>   const TipoPiso(this.api, this.descricao);
>
>   static TipoPiso fromApi(String v) => values.firstWhere((e) => e.api == v);
> }
> ```

`usuarios.status` é **boolean** (`true` = ativo), não um enum.

## 6. Endpoints

Legenda: ✅ disponível · 🕒 planejado (ver [seção 8](#8-endpoints-planejados))

### 6.1 `GET /health` ✅

Verifica a API e o banco. Público.

```json
200 { "status": "ok", "banco": "ok" }
```
`banco` vale `"indisponivel"` se o MySQL não responder.

### 6.2 `POST /auth/login` ✅

Público. Corpo **`application/x-www-form-urlencoded`**:

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `username` | texto | sim | E-mail do usuário |
| `password` | texto | sim | Senha |

```json
200 { "access_token": "eyJhbGciOi...", "token_type": "bearer" }
```
Cabeçalhos da resposta: `Set-Cookie: muzzi_session=...; HttpOnly; Path=/api; SameSite=lax` e `X-CSRF-Token: <token>`. O front web usa o cookie e o `X-CSRF-Token`; o `access_token` do corpo serve para o Bearer.

Erros: `401 CREDENCIAIS_INVALIDAS`, `403 USUARIO_INATIVO`, `403 ORIGEM_NAO_PERMITIDA`, `422 VALIDACAO`.

### 6.3 `GET /auth/me` ✅

Requer token. Devolve o usuário autenticado (`UsuarioPublico`):

```json
200 {
  "id": 1, "nome": "Admin Dev", "email": "admin@muzzi.local", "telefone": null,
  "papel": "administrador", "status": true, "criado_em": "2026-11-21T23:02:20-03:00"
}
```
Use `papel` para decidir quais telas exibir.

#### 6.3.1 `GET /auth/csrf` ✅ — Token CSRF da sessão

Requer sessão. Devolve o mesmo token do cabeçalho `X-CSRF-Token` do login, para quando o app recarrega a página.

```json
200 { "csrf_token": "3f9a..." }
```

#### 6.3.2 `POST /auth/logout` ✅ — Encerrar sessão

Requer sessão e, pelo cookie, o cabeçalho `X-CSRF-Token`. Resposta `204`, apagando o cookie. Com Bearer, basta descartar o token no cliente.

### 6.4 `POST /auth/registro` ✅ — Cadastro de dono de quadra

Público (sem token). Usado pela tela `/cadastro-login`, aberta pelo link "Cadastre-se aqui" do login. Cria sempre uma conta de **dono de quadra**, já ativa, sem aprovação do administrador. Administradores não se cadastram por aqui.

Corpo JSON:

| Campo | Tipo | Obrigatório | Regras | Exemplo |
|---|---|---|---|---|
| `nome` | texto | sim | até 150 caracteres e pelo menos 2 letras. Só letras (com acento), espaço, apóstrofo, hífen e ponto: recusa números e símbolos. Espaços repetidos viram um só | `"Maria Souza"`, `"D'Ávila"` |
| `email` | texto | sim | formato de e-mail, até 150; gravado em minúsculas; **único** | `"maria@email.com"` |
| `telefone` | texto | não | DDD + número (10 a 13 dígitos); aceita `( ) - +` e espaços; `""` vira `null` | `"(31) 99999-9999"` |
| `senha` | texto | sim | **8 a 128** caracteres; não pode ser só espaços; não é aparada | `"minha-senha-123"` |

Não há campo `papel`: enviá-lo dá `422` ("Campo não permitido."). A **confirmação de senha** é validada só na tela; não envie esse campo.

```json
201 {
  "id": 4, "nome": "Maria Souza", "email": "maria@email.com", "telefone": "(31) 99999-9999",
  "papel": "dono_quadra", "status": true, "criado_em": "2026-11-24T11:10:00-03:00"
}
```
A resposta **não traz token**. Para entrar direto após o cadastro, chame `POST /auth/login` com o e-mail e a senha digitados.

Erros:
- `422 VALIDACAO`: campos ausentes ou inválidos, com `erros[]` por campo.
- `409 EMAIL_JA_CADASTRADO`: o e-mail já pertence a outra conta. Isso inclui um **cliente que já reservou** com esse e-mail, porque o e-mail é único em `usuarios`.

### 6.5 `POST /quadras` ✅ — Cadastrar quadra

**Tarefa 12 · HU03 · CT07, CT08, CT10.** Requer token de **`dono_quadra`**; administrador e cliente recebem `403 ACESSO_NEGADO`. A quadra fica vinculada ao dono autenticado (não envie `dono_id`).

**Corpo (JSON):**

| Campo | Tipo | Obrigatório | Regras | Exemplo |
|---|---|---|---|---|
| `nome` | texto | sim | 1–150 caracteres | `"Quadra Central"` |
| `descricao` | texto | sim | 1–**500** caracteres (CT10) | `"Quadra coberta com iluminação."` |
| `tipo_piso` | enum `tipo_piso` | sim | ver seção 5 | `"saibro"` |
| `coberta` | boolean | não (padrão `false`) | | `true` |
| `limite_jogadores` | inteiro | sim | > 0 (capacidade máxima) | `4` |
| `preco_hora` | número | sim | > 0, até 2 casas decimais (valor do aluguel por hora) | `80.00` |
| `endereco` | texto | sim | 1–255 (logradouro) | `"Rua das Flores"` |
| `numero` | texto | não | até 20; `""` vira `null` | `"100"` |
| `bairro` | texto | sim | 1–100 | `"Centro"` |
| `cidade` | texto | sim | 1–100 | `"João Monlevade"` |
| `estado` | texto | sim | sigla de UF válida; aceita minúsculas e devolve em maiúsculas | `"MG"` |
| `cep` | texto | sim | `00000-000` ou `00000000`; devolve sempre `00000-000` | `"35930-000"` |

**Resposta `201` (`QuadraPublica`):**

```json
{
  "id": 1, "dono_id": 2, "nome": "Quadra Central",
  "descricao": "Quadra coberta com iluminação.", "tipo_piso": "saibro", "coberta": true,
  "limite_jogadores": 4, "preco_hora": 80.0,
  "endereco": "Rua das Flores", "numero": "100", "bairro": "Centro",
  "cidade": "João Monlevade", "estado": "MG", "cep": "35930-000",
  "ativa": true, "fotos": [],
  "criado_em": "2026-11-23T20:03:57.621568-03:00", "atualizado_em": "2026-11-23T20:03:57.621575-03:00"
}
```

**Erros:** `401 NAO_AUTENTICADO`, `403 ACESSO_NEGADO`, `422 VALIDACAO`.

Mensagens de validação mais comuns: `Campo obrigatório.` · `Máximo de 500 caracteres.` · `Deve ser maior que 0.` · `Use no máximo 2 casas decimais.` · `UF inválida. Use a sigla do estado, ex.: MG.` · `CEP inválido. Use o formato 00000-000.` · `Valor inválido. Opções: 'saibro', 'rapida', 'grama' ou 'sintetico'.`

### 6.6 `POST /quadras/{quadra_id}/fotos` ✅ — Enviar fotos

**Tarefa 12 · CT09.** Requer token do **dono da quadra** ou de um **administrador**. Corpo **`multipart/form-data`** com um ou mais arquivos no campo **`fotos`** (repita o campo para cada arquivo).

**Regras de validação** (o tipo é verificado pelo **conteúdo** do arquivo, não pela extensão):

| Regra | `code` da rejeição | Motivo devolvido |
|---|---|---|
| Tipos aceitos: JPEG, PNG, WebP | `TIPO_NAO_SUPORTADO` | Tipo de arquivo não suportado. Envie imagens JPEG, PNG ou WebP. |
| Tamanho máximo: **5 MB** por arquivo (`UPLOAD_MAX_BYTES`) | `ARQUIVO_MUITO_GRANDE` | O arquivo excede o tamanho máximo de 5 MB. |
| Arquivo não pode estar vazio | `ARQUIVO_VAZIO` | O arquivo está vazio. |
| Máximo de **10 fotos por quadra** (`FOTOS_MAX_POR_QUADRA`) | `LIMITE_FOTOS` | A quadra já atingiu o limite de 10 fotos. |

**Comportamento:** os arquivos válidos são salvos mesmo quando outros são rejeitados. Os rejeitados voltam em `rejeitadas`, que funciona como aviso para o usuário.

**Resposta `201`** (pelo menos uma foto aceita):

```json
{
  "fotos": [
    { "id": 1, "url": "/uploads/quadras/1/6434b98...png", "nome_arquivo": "frente.png",
      "tipo_arquivo": "image/png", "tamanho_bytes": 183204, "principal": true, "ordem": 0 }
  ],
  "rejeitadas": [
    { "nome_arquivo": "contrato.pdf", "code": "TIPO_NAO_SUPORTADO",
      "motivo": "Tipo de arquivo não suportado. Envie imagens JPEG, PNG ou WebP." }
  ]
}
```

**Resposta `422`** (nenhuma foto aceita): `code = FOTOS_REJEITADAS`, com a mesma lista `rejeitadas`.

- `url` é relativa ao servidor; monte a URL completa com o host da API (seção 1).
- A primeira foto de uma quadra vira a `principal` (capa). `ordem` começa em 0 e continua nos próximos envios.
- Outros erros: `401`, `403 ACESSO_NEGADO` (quadra de outro dono), `404 QUADRA_NAO_ENCONTRADA`, `422 VALIDACAO` (requisição sem arquivos: `campo = "fotos"`).

```dart
final req = http.MultipartRequest('POST', Uri.parse('$apiBaseUrl/quadras/$id/fotos'))
  ..headers['X-CSRF-Token'] = csrf; // web: o cookie vai sozinho. Fora do navegador: Authorization: Bearer
for (final f in arquivosSelecionados) {          // ex.: file_picker com withData: true
  req.files.add(http.MultipartFile.fromBytes('fotos', f.bytes!, filename: f.name));
}
final resp = await http.Response.fromStream(await req.send());
```

### 6.7 `DELETE /quadras/{quadra_id}/fotos/{foto_id}` ✅ — Remover foto

Requer token do dono da quadra ou de um administrador. Responde **`204`** sem corpo. Se a foto removida era a `principal`, a próxima (menor `ordem`) é promovida automaticamente.

Erros: `401`, `403 ACESSO_NEGADO`, `404 QUADRA_NAO_ENCONTRADA`, `404 FOTO_NAO_ENCONTRADA`.

### 6.8 `GET /quadras` ✅ — Buscar quadras

Público (sem token). Lista as quadras **ativas de donos ativos**, ordenadas por `nome`, paginadas. Atende a barra de busca da página inicial e a tela `/quadras` (tarefas 45 e 56 do front-end).

Parâmetros de consulta (todos opcionais):

| Parâmetro | Tipo | Regras | Exemplo |
|---|---|---|---|
| `cidade` | texto | até 100. Casa **por palavras**: cada palavra precisa aparecer no nome da cidade, em qualquer ordem. Não diferencia maiúsculas e **ignora acentos** (`joao monlevade` encontra "João Monlevade"). Espaços extras são ignorados. | `monlevade` |
| `tipo_piso` | enum `tipo_piso` | ver seção 5; omitir = qualquer tipo | `saibro` |
| `coberta` | boolean | `true` / `false`; omitir = todas | `true` |
| `pagina` | inteiro | ≥ 1, padrão 1 | `1` |
| `por_pagina` | inteiro | 1–100, padrão 20 | `20` |

Exemplo: `GET /quadras?cidade=monlevade&tipo_piso=saibro`

```json
200 {
  "itens": [
    {
      "id": 1, "nome": "Quadra Central", "tipo_piso": "saibro", "coberta": true,
      "limite_jogadores": 4, "preco_hora": 80.0, "bairro": "Centro",
      "cidade": "João Monlevade", "estado": "MG", "ativa": true,
      "foto_principal": "/uploads/quadras/1/abc.jpg"
    }
  ],
  "total": 1, "pagina": 1, "por_pagina": 20, "total_paginas": 1
}
```
`foto_principal` é `null` quando a quadra não tem fotos. Para exibir, use `http://localhost:8000` + o valor. A lista **não** traz a descrição, o endereço completo nem todas as fotos: busque o detalhe (6.9) ao abrir a quadra.

Erros: `422 VALIDACAO` (ex.: `tipo_piso` fora do enum, `por_pagina` acima de 100).

> Enquanto a pendência **P01** não for resolvida, o enum `TipoSuperficie` do Flutter (`dura`, `gramaSintetica`, `carpete`) gera `422` no filtro `tipo_piso`. Use os valores da seção 5.

### 6.9 `GET /quadras/{quadra_id}` ✅ — Detalhes da quadra

Público. Devolve a quadra completa no mesmo formato do `201` de `POST /quadras` (6.5): descrição, endereço, `cep`, `dono_id`, `ativa`, datas e **todas as fotos** (`fotos[]`, ordenadas por `ordem`, com a `principal` marcada).

- Quadra **inativa** ou de dono desativado responde `404` para quem não está logado e para outros donos. O **próprio dono** e o **administrador** a veem normalmente se enviarem o token.
- O token é opcional, mas, se for enviado e estiver inválido ou expirado, a resposta é `401 NAO_AUTENTICADO`, não a versão pública. Ao receber `401`, descarte o token e repita sem ele (ou mande para o login).

Erros: `404 QUADRA_NAO_ENCONTRADA`, `401 NAO_AUTENTICADO` (token inválido), `422 VALIDACAO` (`quadra_id` não numérico).

> A disponibilidade de horários fica em `GET /quadras/{id}/horarios` (6.11.2), e as avaliações com a nota média em `GET /quadras/{id}/avaliacoes` (6.21).

### 6.10 `GET /quadras/minhas` ✅ — Quadras do dono autenticado

Requer token de **dono de quadra** (administrador recebe `403 ACESSO_NEGADO`). Mesmos parâmetros e mesmo formato de resposta de `GET /quadras` (6.8), mas lista **só as quadras do dono, inclusive as inativas** (veja `ativa` em cada item). Use na área do dono para listar as quadras e abrir o detalhe ou o envio de fotos (tarefa 35 do front-end).

Erros: `401`, `403 ACESSO_NEGADO`, `422 VALIDACAO`.

### 6.11 Horários da quadra ✅ — gerenciamento pelo dono (tarefa 20) e disponibilidade (tarefa 52)

Cada horário é um intervalo de **1 hora** (`DURACAO_SLOT_MINUTOS`) numa data, com status `disponivel`, `reservado` ou `bloqueado`. A listagem (6.11.2) é **pública** e mostra ao cliente os horários livres. As demais rotas exigem token do **dono da quadra** ou de um **administrador**: outro dono recebe `403 ACESSO_NEGADO`, e quadra inexistente dá `404 QUADRA_NAO_ENCONTRADA`.

Objeto **`HorarioPublico`**:

```json
{
  "id": 10, "quadra_id": 1, "data": "2026-12-07", "hora_inicio": "08:00", "hora_fim": "09:00",
  "preco": null, "preco_efetivo": 80.0, "status": "disponivel"
}
```
`preco` é o preço próprio do horário. Quando é `null`, vale o preço da quadra. **`preco_efetivo`** é o que o cliente paga; exiba sempre esse campo.

#### 6.11.1 `POST /quadras/{quadra_id}/horarios` — Gerar horários em lote

Para cada data do período cujo dia da semana esteja em `dias_semana`, cria horários consecutivos de 1 hora, da abertura até o fechamento. Uma sobra menor que 1 hora é descartada: por exemplo, de 08:00 a 10:45 são criados 08:00 e 09:00. Para criar **um único horário**, use a mesma data no início e no fim e um intervalo de 1 hora.

| Campo | Tipo | Obrigatório | Regras | Exemplo |
|---|---|---|---|---|
| `data_inicio` | data | sim | `AAAA-MM-DD`, hoje ou depois | `"2026-12-07"` |
| `data_fim` | data | sim | ≥ `data_inicio`; período de até **92 dias** | `"2026-12-31"` |
| `dias_semana` | lista de inteiros | não (padrão: todos) | **1 = segunda … 7 = domingo**, igual ao `DateTime.weekday` do Dart; repetições são ignoradas | `[1, 2, 3, 4, 5]` |
| `hora_abertura` | hora | sim | `HH:MM` | `"08:00"` |
| `hora_fechamento` | hora | sim | `HH:MM`, pelo menos 1 hora depois da abertura (no mesmo dia) | `"22:00"` |
| `preco` | número | não | > 0, até 2 casas. Omitir = usa o preço da quadra | `100` |

```json
201 {
  "criados": [ HorarioPublico, ... ],
  "ignorados": [
    { "data": "2026-12-07", "hora_inicio": "10:00", "hora_fim": "11:00",
      "code": "HORARIO_JA_CADASTRADO", "motivo": "Já existe um horário com este início." }
  ]
}
```
Horários que não podem ser criados **não impedem os outros**. Eles voltam em `ignorados`, com um destes `code`:

| `code` | Motivo |
|---|---|
| `HORARIO_JA_CADASTRADO` | Já existe um horário com este início. |
| `HORARIO_SOBREPOSTO` | Sobrepõe o horário HH:MM–HH:MM (ex.: já existe 10:30–11:30). |
| `HORARIO_PASSADO` | O horário já passou (só ocorre para a data de hoje). |

Por isso a geração pode ser **repetida sem duplicar** nada. `criados` pode até vir vazio, se tudo já existia.

Erros:
- `422 VALIDACAO`: data no passado, período invertido ou maior que 92 dias, fechamento menos de 1 hora depois da abertura, dia da semana fora de 1–7 ou preço ≤ 0.
- `422 PERIODO_SEM_DATAS`: o período não contém nenhum dos dias escolhidos.

#### 6.11.2 `GET /quadras/{quadra_id}/horarios` — Disponibilidade (público) ou horários (dono)

Parâmetros: `data_inicio` (padrão: hoje), `data_fim` (padrão: `data_inicio` + 6 dias; período de até 92 dias) e `status` (opcional). Devolve uma **lista** de `HorarioPublico`, ordenada por data e hora. Não é paginada, porque o período já limita o tamanho.

O conteúdo depende de quem pergunta:

| Quem | O que vem |
|---|---|
| **Público**: sem login, ou logado sem ser dono desta quadra | Só horários **`disponivel`** que **ainda não começaram**. É a disponibilidade para o cliente escolher e reservar |
| **Dono da quadra ou administrador** | Todos os status (`disponivel`, `reservado`, `bloqueado`), inclusive os que já passaram |

- Quadra inativa, ou de dono inativo, dá `404 QUADRA_NAO_ENCONTRADA` para o público. O dono e o administrador continuam vendo os horários dela.
- O público pode enviar `status=disponivel`. Com `reservado` ou `bloqueado`, a resposta é `403 ACESSO_NEGADO`.
- Um horário que começa agora (ex.: 14:00 às 14:00) já não aparece para o público.

Erros: `404 QUADRA_NAO_ENCONTRADA`, `403 ACESSO_NEGADO` (público filtrando status internos), `401 NAO_AUTENTICADO` (token enviado, mas inválido), `422 PERIODO_INVALIDO`, `422 VALIDACAO` (data ou status mal formatados).

> **Conflitos na reserva (CT02, RNF01).** A disponibilidade é uma fotografia do momento: entre a consulta e a reserva, outro cliente pode reservar o mesmo horário. A criação da reserva (`POST /reservas`, 6.12) revalida e trava o horário no banco. Se ele não estiver mais livre, a resposta será `409 HORARIO_INDISPONIVEL`; se já tiver começado, `409 HORARIO_PASSADO`. Nesses casos, recarregue a disponibilidade e peça outro horário.

#### 6.11.3 `PATCH /quadras/{quadra_id}/horarios/{horario_id}` — Bloquear, desbloquear ou mudar o preço

Envie **só o que muda**:

| Campo | Tipo | Regras |
|---|---|---|
| `status` | enum `StatusHorarioAlteravel` | `disponivel` ou `bloqueado`. `reservado` é definido só pelas reservas. Omitir mantém o status; `null` é rejeitado |
| `preco` | número ou `null` | > 0; `null` volta a usar o preço da quadra |

Resposta `200` com o `HorarioPublico` atualizado.

Erros:
- `409 HORARIO_RESERVADO`: horários reservados são preservados (CT12).
- `409 HORARIO_PASSADO`.
- `404 HORARIO_NAO_ENCONTRADO`.
- `422 VALIDACAO`: corpo vazio, `status` inválido ou campo desconhecido.

#### 6.11.4 `DELETE /quadras/{quadra_id}/horarios/{horario_id}` — Remover horário

Remove um horário **livre e futuro**. Responde `204`.

Erros:
- `409 HORARIO_RESERVADO`.
- `409 HORARIO_PASSADO`.
- `409 HORARIO_COM_HISTORICO`: o horário já teve reservas, canceladas ou expiradas, e o histórico precisa ser mantido. Nesse caso, **bloqueie** o horário com o PATCH.
- `404 HORARIO_NAO_ENCONTRADO`.

### 6.12 `POST /reservas` ✅ — Reservar um horário (cliente, sem login)

Público: **não** exige login nem `X-CSRF-Token`. O cliente escolhe um horário da disponibilidade (6.11.2) e se identifica pelo nome e pelo e-mail. Corpo JSON:

| Campo | Tipo | Obrigatório | Regras |
|---|---|---|---|
| `quadra_id` | inteiro | sim | Quadra do horário |
| `horario_id` | inteiro | sim | `id` de um horário `disponivel` dessa quadra |
| `quantidade_jogadores` | inteiro | sim | ≥ 1 e até o `limite_jogadores` da quadra (CT04) |
| `nome` | texto | sim | mesma regra do cadastro de dono (6.4): até 150 caracteres, pelo menos 2 letras, só letras, espaço, apóstrofo, hífen e ponto |
| `email` | texto | sim | identifica o cliente; gravado em minúsculas |
| `telefone` | texto | não | DDD + número, ex.: `(31) 99999-9999` |
| `observacoes` | texto | não | até 300 caracteres |

Resposta **`201`**, `ReservaPublica`:

```json
{
  "codigo": "MZ-7K4P2QXA",
  "status": "aguardando_pagamento",
  "quantidade_jogadores": 2,
  "valor_total": 80.0,
  "observacoes": null,
  "expira_em": "2026-11-27T12:49:55-03:00",
  "confirmada_em": null,
  "criado_em": "2026-11-27T11:49:55-03:00",
  "quadra": { "id": 3, "nome": "Quadra Central", "endereco": "Rua das Flores", "numero": "100",
              "bairro": "Centro", "cidade": "João Monlevade", "estado": "MG" },
  "horario": { "id": 41, "data": "2026-11-28", "hora_inicio": "10:00", "hora_fim": "11:00" },
  "cliente": { "nome": "Ana Cliente", "email": "ana@exemplo.com", "telefone": "(31) 98888-7777" }
}
```

- **`codigo`** identifica a reserva no pagamento (6.13) e, nas próximas tarefas, na consulta e no cancelamento. Mostre-o com destaque e peça ao cliente que o guarde. Ele não tem letras e números fáceis de confundir (`0`/`O`, `1`/`I`/`L`).
- A reserva nasce **`aguardando_pagamento`** e já **ocupa o horário**, que some da disponibilidade. O cliente tem até **`expira_em`** (horário de Brasília; padrão de 60 minutos, `RESERVA_PRAZO_PAGAMENTO_MINUTOS`) para pagar; depois disso a reserva expira e o horário volta a ficar livre (CT03). Uma rotina do backend expira as reservas vencidas a cada minuto (`EXPIRACAO_INTERVALO_SEGUNDOS`, padrão 60), então o horário pode levar até esse intervalo para reaparecer na disponibilidade; uma tentativa de pagamento depois do prazo expira a reserva na hora (6.13). Mostre a contagem regressiva convertendo para o horário local e, quando ela zerar, trate a reserva como expirada.
- **`valor_total`** é o `preco_efetivo` do horário, e não depende da quantidade de jogadores.
- **Cliente pelo e-mail (D1):** na primeira reserva, o cliente é criado sem senha. Nas próximas, o mesmo e-mail é reaproveitado, e o nome e o telefone já gravados **não** são alterados: `cliente` na resposta mostra os dados gravados.
- **Limite diário:** cada cliente pode ter no máximo **2 reservas ativas para a mesma data** (`LIMITE_RESERVAS_DIA_CLIENTE`), somando todas as quadras. Contam as reservas aguardando pagamento, confirmadas e concluídas; as canceladas e expiradas não contam.

Erros, na ordem em que são verificados:

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 422 | `VALIDACAO` | Campos inválidos ou ausentes (4.1) | Erro em cada campo |
| 404 | `HORARIO_NAO_ENCONTRADO` | Horário inexistente, de outra quadra ou de quadra inativa | Voltar à disponibilidade |
| 409 | `HORARIO_PASSADO` | O horário já começou | Recarregar a disponibilidade |
| 409 | `HORARIO_INDISPONIVEL` | Outro cliente reservou antes, ou o dono bloqueou (CT02) | Avisar e recarregar a disponibilidade |
| 422 | `LIMITE_JOGADORES_EXCEDIDO` | `quantidade_jogadores` acima do limite; o corpo traz `limite_jogadores` (CT04) | Erro no campo, com o máximo |
| 403 | `CLIENTE_INATIVO` | E-mail de um cliente desativado pelo administrador | Mensagem `detail` |
| 422 | `LIMITE_RESERVAS_DIA` | O cliente já tem 2 reservas ativas nessa data; o corpo traz `limite` | Mensagem `detail` |
| 409 | `RESERVA_CONFLITO` | Duas primeiras reservas simultâneas com o mesmo e-mail novo (raro) | Repetir o envio |
| 402 | `PAGAMENTO_RECUSADO` | Pagamento não aprovado (CT13, ver 6.13) | Mostrar `detail` e oferecer nova tentativa |
| 404 | `RESERVA_NAO_ENCONTRADA` | Código de reserva inexistente | Pedir para conferir o código |
| 409 | `RESERVA_EXPIRADA` | Prazo para pagar terminou (CT03); o horário foi liberado | Reservar de novo |
| 409 | `RESERVA_JA_CONFIRMADA` | Pagamento de uma reserva já paga | Mostrar a reserva confirmada |
| 409 | `RESERVA_CANCELADA` / `RESERVA_CONCLUIDA` | Pagamento de reserva cancelada ou concluída | Mostrar `detail` |

```json
422 { "detail": "Esta quadra permite no máximo 4 jogadores.", "code": "LIMITE_JOGADORES_EXCEDIDO", "limite_jogadores": 4 }
```

> **E-mail ao cliente (tarefa 69).** Depois de responder `201`, a API envia ao e-mail da reserva o **código da reserva**, a quadra com o endereço, a data e o horário, os jogadores, o valor, o prazo para pagar (no horário local) e o **link da tela de cancelamento** (ver 6.14). Sem `SMTP_HOST`, o e-mail aparece no log da API. Uma falha no envio não desfaz a reserva.

### 6.13 `POST /reservas/{codigo}/pagamento` ✅ — Pagar a reserva (simulado, sem login)

Público: não exige login nem `X-CSRF-Token`. O `codigo` é o recebido na criação (6.12), sem diferenciar maiúsculas. O pagamento é **simulado**: nenhum dado de cartão é enviado nem guardado, e nenhum serviço externo é chamado. Corpo JSON:

| Campo | Tipo | Obrigatório | Regras |
|---|---|---|---|
| `metodo` | enum `metodo_pagamento` | sim | `pix`, `cartao_credito` ou `cartao_debito` |
| `resultado_simulado` | `"aprovado"` ou `"recusado"` | não | Padrão `"aprovado"`. Envie `"recusado"` para demonstrar um pagamento não aprovado (CT13) |

Resposta **`201`** com o pagamento aprovado e a reserva **`confirmada`** (CT01):

```json
{
  "pagamento": { "codigo_transacao": "SIM-3F9A1C...", "metodo": "pix", "valor": 80.0,
                 "status": "pago", "pago_em": "2026-11-27T12:02:10-03:00", "criado_em": "2026-11-27T12:02:10-03:00" },
  "reserva": { "codigo": "MZ-7K4P2QXA", "status": "confirmada", "confirmada_em": "2026-11-27T12:02:10-03:00", "...": "..." }
}
```

- O valor cobrado é sempre o `valor_total` da reserva.
- `reserva` é a mesma `ReservaPublica` de 6.12, que ganhou o campo **`confirmada_em`** (nulo até o pagamento ser aprovado).

**Pagamento recusado (CT13):** a resposta é **`402 PAGAMENTO_RECUSADO`**. A reserva **não** é confirmada e continua `aguardando_pagamento`, ocupando o horário. O cliente pode tentar de novo, com o mesmo método ou outro, até `expira_em`:

```json
402 { "detail": "O pagamento não foi aprovado e a reserva não foi confirmada. Tente novamente ou use outro método antes do fim do prazo.",
      "code": "PAGAMENTO_RECUSADO", "motivo": "Pagamento recusado pela operadora (simulação).", "expira_em": "2026-11-27T12:49:55-03:00" }
```

**Prazo vencido (CT03):** se `expira_em` já passou, a reserva vira `expirada` (na hora, se a rotina automática ainda não tiver passado por ela), o horário volta para a disponibilidade e a resposta é `409 RESERVA_EXPIRADA`. Nada é cobrado. O cliente precisa fazer uma nova reserva.

Erros:

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 402 | `PAGAMENTO_RECUSADO` | Pagamento não aprovado (CT13); traz `motivo` e `expira_em` | Mostrar `detail` e oferecer nova tentativa |
| 403 | `CLIENTE_INATIVO` | O cliente da reserva foi desativado pelo administrador (verificado antes de tudo; a reserva já foi cancelada na desativação, ver 6.19) | Mostrar `detail` |
| 404 | `RESERVA_NAO_ENCONTRADA` | Código inexistente | Pedir para conferir o código |
| 409 | `RESERVA_EXPIRADA` | Prazo para pagar terminou (CT03) | Voltar à disponibilidade para reservar de novo |
| 409 | `RESERVA_JA_CONFIRMADA` | A reserva já está paga | Mostrar a reserva confirmada |
| 409 | `RESERVA_CANCELADA` | A reserva foi cancelada | Mostrar `detail` |
| 409 | `RESERVA_CONCLUIDA` | A reserva já foi concluída | Mostrar `detail` |
| 422 | `VALIDACAO` | `metodo` ausente ou inválido, ou campo desconhecido (ex.: número de cartão) | Erro no campo |

> **E-mail ao cliente (tarefa 69).** Com o pagamento aprovado (`201`), o cliente recebe a confirmação por e-mail: código, dados da reserva, a regra de cancelamento (até 24 horas antes do início, com a data e a hora limite e o percentual devolvido) e o link da tela de cancelamento. Pagamento recusado não envia e-mail.

### 6.14 `POST /reservas/{codigo}/cancelamento` ✅ — Cancelar a reserva (cliente, sem login)

Público. O cliente cancela **só com o `codigo`** da reserva (HU02), sem login e sem e-mail. O corpo JSON é **opcional** (pode ir vazio, `{}` ou ausente):

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `motivo` | texto | não | Até 300 caracteres; vai no aviso ao dono |

Regras:

- **Reserva confirmada (paga):** só pode ser cancelada com **pelo menos 24 horas** de antecedência do início do horário (CT05; `CANCELAMENTO_ANTECEDENCIA_HORAS`). O estorno é de **100%** do valor pago (`ESTORNO_PERCENTUAL_DENTRO_PRAZO`). Com menos de 24 horas, a resposta é `422 PRAZO_CANCELAMENTO_EXCEDIDO` e nada muda (CT06).
- **Reserva aguardando pagamento:** pode ser cancelada a qualquer momento, sem estorno (nada foi pago).
- O horário volta para a disponibilidade e o **dono da quadra recebe um aviso por e-mail** (CT14).
- **Estorno (tarefa 54):** cada pagamento aprovado da reserva gera um item em `estornos`, enviado na hora ao provedor de pagamento (simulado). `valor_estorno` é a soma desses itens. Status de cada estorno:
  - `processado`: o valor foi devolvido; o pagamento passa a `estornado` (ou `estornado_parcialmente`, se o percentual for menor que 100%);
  - `pendente`: o provedor não respondeu; o backend tenta de novo sozinho, a cada minuto;
  - `recusado`: o provedor recusou a devolução; o pagamento continua `pago` e o caso precisa ser resolvido fora do sistema.
- O cancelamento vale em qualquer desses casos: a reserva fica `cancelada` e o horário, livre.

```json
201 { "cancelamento": { "motivo": "Vou viajar", "dentro_regra_24h": true, "percentual_estorno": 100.0,
                        "valor_estorno": 80.0, "cancelado_em": "2026-11-29T11:41:23.704545-03:00",
                        "estornos": [ { "valor": 80.0, "status": "processado", "codigo_transacao": "SIM-CD5F34A5A8824B8D980D",
                                        "solicitado_em": "2026-11-29T11:41:23-03:00", "processado_em": "2026-11-29T11:41:23-03:00" } ] },
      "reserva": { "codigo": "MZ-7K4P2QXA", "status": "cancelada", "...": "demais campos como em 6.12" } }
```

Erros:

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 404 | `RESERVA_NAO_ENCONTRADA` | Código inexistente | Pedir para conferir o código |
| 409 | `RESERVA_CANCELADA` | A reserva já foi cancelada | Mostrar `detail` |
| 409 | `RESERVA_EXPIRADA` | Reserva não paga cujo prazo terminou (CT03) | Mostrar `detail` |
| 409 | `RESERVA_CONCLUIDA` | A reserva já foi concluída | Mostrar `detail` |
| 422 | `PRAZO_CANCELAMENTO_EXCEDIDO` | Reserva confirmada a menos de 24 horas do início (CT06); traz `antecedencia_minima_horas` | Mostrar `detail` e esconder o botão de cancelar |
| 422 | `VALIDACAO` | `motivo` acima de 300 caracteres ou campo desconhecido (inclusive `email`, que não é mais aceito) | Erro no campo |

#### 6.14.1 Link de cancelamento enviado por e-mail (tarefa 69)

Os e-mails ao cliente (6.12 e 6.13) trazem um link para a tela de cancelamento do front-end, no formato:

```
{FRONTEND_URL}{FRONTEND_ROTA_CANCELAMENTO}?codigo=MZ-7K4P2QXA
padrão: http://localhost:8080/#/cancelar-reserva?codigo=MZ-7K4P2QXA
```

- **O front-end precisa ter a rota `/cancelar-reserva`.** O padrão usa `#` porque o Flutter web usa rotas com hash por padrão; se o app passar a usar `usePathUrlStrategy()`, configure `FRONTEND_ROTA_CANCELAMENTO=/cancelar-reserva` no backend. Em produção, `FRONTEND_URL` é o endereço público do front.
- A tela lê o parâmetro `codigo` da URL e já o deixa preenchido (editável), pede o motivo opcional e uma confirmação ("Cancelar mesmo?"), e chama `POST /reservas/{codigo}/cancelamento` (fluxo 7.12). Vale mostrar antes os dados da reserva com `GET /reservas/{codigo}` (6.16).
- Aberta sem `codigo`, a tela pede o código.

### 6.15 `PATCH /quadras/{quadra_id}` ✅ — Editar a quadra (dono da quadra)

Requer token do **dono da quadra**: outro dono e o administrador recebem `403 ACESSO_NEGADO`. Envie **só os campos que mudam**, com as mesmas regras do cadastro (6.5): `nome`, `descricao`, `tipo_piso`, `coberta`, `limite_jogadores`, `preco_hora`, `endereco`, `numero`, `bairro`, `cidade`, `estado`, `cep` e, além deles, `ativa`.

- `numero: null` (ou `""`) apaga o número; nos demais campos, `null` é rejeitado (`422`).
- `ativa: false` desativa a quadra: ela some da busca e do detalhe público e não aceita novas reservas; o dono continua vendo a quadra (6.9 e 6.10). `ativa: true` a reativa.
- Reservas já feitas não mudam: o valor pago e a quantidade de jogadores ficam como estavam. O novo `preco_hora` vale para os horários sem preço próprio, e o novo `limite_jogadores`, para as próximas reservas.
- Fotos e horários têm rotas próprias (6.6, 6.7 e 6.11).

```json
PATCH /quadras/7  { "preco_hora": 95.5, "limite_jogadores": 2 }
200 { "id": 7, "nome": "Quadra Central", "preco_hora": 95.5, "limite_jogadores": 2, "ativa": true, "...": "demais campos como em 6.9" }
```

Erros:

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 401 | `NAO_AUTENTICADO` | Sem token | Ir para o login |
| 403 | `ACESSO_NEGADO` | Não é o dono da quadra | Mostrar `detail` |
| 404 | `QUADRA_NAO_ENCONTRADA` | Quadra inexistente | — |
| 422 | `VALIDACAO` | Campo inválido, `null` onde não é permitido, campo desconhecido ou corpo vazio | Erro em cada campo |

### 6.16 `GET /reservas/{codigo}` ✅ — Consultar a reserva pelo código (cliente, sem login)

Público: não exige login nem e-mail. O cliente consulta pelo `codigo` recebido por e-mail (tarefa 69), sem diferenciar maiúsculas. Atende às tarefas 18 (consulta pelo cliente) e 49 (consulta pelo código).

Resposta `200`: os campos de `ReservaPublica` (6.12) e mais:

| Campo | Tipo | Descrição |
|---|---|---|
| `pagamentos` | lista de `PagamentoPublico` (6.13) | Tentativas de pagamento, da mais antiga para a mais nova (inclui as recusadas) |
| `cancelamento` | `CancelamentoPublico` (6.14) ou `null` | Preenchido se a reserva foi cancelada pelo cliente ou expirou (neste caso, `motivo` explica a expiração e não há estorno) |
| `cancelamento_permitido` | boolean | Se o botão "Cancelar reserva" deve aparecer: `true` para reserva aguardando pagamento dentro do prazo ou confirmada com pelo menos 24 horas de antecedência. É a mesma regra de `POST /reservas/{codigo}/cancelamento` |
| `cancelamento_ate` | data e hora (`-03:00`) ou `null` | Só em reserva confirmada: até quando ela pode ser cancelada com estorno (início do horário menos 24 horas) |
| `avaliacao` | `AvaliacaoPublica` (6.20) ou `null` | A avaliação que o cliente fez desta reserva |
| `avaliacao_permitida` | boolean | Se o botão "Avaliar quadra" deve aparecer: reserva `concluida`, ainda sem avaliação, de cliente ativo. É a mesma regra de `POST /reservas/{codigo}/avaliacao` |

```json
{
  "codigo": "MZ-7K4P2QXA", "status": "confirmada", "quantidade_jogadores": 2, "valor_total": 80.0,
  "observacoes": null, "expira_em": "2026-12-01T13:49:55-03:00", "confirmada_em": "2026-12-01T13:02:10-03:00",
  "criado_em": "2026-12-01T12:49:55-03:00",
  "quadra": { "id": 1, "nome": "Quadra Central", "...": "..." },
  "horario": { "id": 42, "data": "2026-12-05", "hora_inicio": "10:00", "hora_fim": "11:00" },
  "cliente": { "nome": "Ana Cliente", "email": "ana@muzzi.local", "telefone": null },
  "pagamentos": [ { "codigo_transacao": "SIM-5F1A...", "metodo": "pix", "valor": 80.0, "status": "pago",
                    "pago_em": "2026-12-01T13:02:10-03:00", "criado_em": "2026-12-01T13:02:10-03:00" } ],
  "cancelamento": null,
  "cancelamento_permitido": true,
  "cancelamento_ate": "2026-12-04T10:00:00-03:00",
  "avaliacao": null,
  "avaliacao_permitida": false
}
```

- Se o prazo de pagamento já venceu e a rotina de expiração ainda não passou, a consulta já expira a reserva: ela aparece `expirada` e o horário é liberado.
- Da mesma forma, uma reserva confirmada cujo horário já terminou aparece `concluida` (tarefa 24), `avaliacao_permitida` passa a `true` e o cliente recebe o pedido de avaliação por e-mail (6.20), se a rotina periódica ainda não o enviou.
- Erro: `404 RESERVA_NAO_ENCONTRADA` (código inexistente).

### 6.17 Reservas das quadras do dono ✅ — `GET /quadras/minhas/reservas`

Exigem login de **dono de quadra** (administrador recebe `403`). Atendem à tarefa 18 (RF04, HU04): o dono vê os dados dos clientes que reservaram, com a data e o horário.

Traz as reservas de **todas** as quadras do dono; para ver as de uma quadra, use o filtro `nome`.

Parâmetros de consulta (todos opcionais):

| Parâmetro | Tipo | Descrição |
|---|---|---|
| `nome` | texto (até 120) | Parte do nome da quadra. Casa por palavras: todas precisam aparecer, sem diferenciar maiúsculas (no MySQL, também sem acentos). Ex.: `?nome=central` |
| `status` | enum `status_reserva`, repetível | Ex.: `?status=confirmada&status=aguardando_pagamento`. Sem ele, todos os status |
| `data_inicio` | data `AAAA-MM-DD` | Horários a partir desta data. Para ver só as próximas reservas, envie a data de hoje |
| `data_fim` | data `AAAA-MM-DD` | Horários até esta data (inclusive) |
| `pagina`, `por_pagina` | inteiros | Paginação, como em `GET /quadras` (padrão 1 e 20; máximo 100) |

Resposta `200`: página (`itens`, `total`, `pagina`, `por_pagina`, `total_paginas`) de `ReservaPublica` (6.12), com `cliente` (nome, e-mail e telefone), `quadra` e `horario`, ordenada pela data e hora do horário.

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 401 | `NAO_AUTENTICADO` | Sem token | Ir para o login |
| 403 | `ACESSO_NEGADO` | Não é dono de quadra (inclusive o administrador) | Mostrar `detail` |
| 422 | `PERIODO_INVALIDO` | `data_fim` antes de `data_inicio` | Ajustar o filtro |
| 422 | `VALIDACAO` | `status` ou data em formato inválido, ou `nome` acima de 120 caracteres | Ajustar o filtro |

### 6.18 `GET /usuarios` ✅ — Listar e pesquisar usuários (administrador)

**Tarefa 19 · RF05 · HU05 · CT15, CT16.** Exige login de **administrador**; dono de quadra recebe `403 ACESSO_NEGADO`. Lista **todos** os usuários da plataforma: administradores, donos de quadra e clientes (que reservaram sem login), ativos e inativos. Ordenada por nome.

Parâmetros de consulta (todos opcionais):

| Parâmetro | Tipo | Descrição |
|---|---|---|
| `nome` | texto (até 150) | Parte do nome. Casa por palavras: todas precisam aparecer, sem diferenciar maiúsculas (no MySQL, também sem acentos). Ex.: `?nome=maria` |
| `email` | texto (até 150) | Parte do e-mail, sem diferenciar maiúsculas. Ex.: `?email=@gmail.com` |
| `papel` | enum `papel_usuario` | `administrador`, `dono_quadra` ou `cliente` |
| `status` | booleano | `true`: só ativos; `false`: só inativos. Sem ele, todos |
| `pagina`, `por_pagina` | inteiros | Paginação, como em `GET /quadras` (padrão 1 e 20; máximo 100) |

`nome` e `email` enviados juntos precisam casar os dois. Para uma caixa de busca única, o front pode enviar o texto em `email` quando ele tiver `@` e em `nome` nos demais casos.

Resposta `200`: página (`itens`, `total`, `pagina`, `por_pagina`, `total_paginas`) de usuários, no formato de `GET /auth/me` (6.3) mais `data_desativacao` (quando a conta foi desativada; `null` se ativa). Nunca traz a senha.

```json
200 { "itens": [ { "id": 7, "nome": "Ana Cliente", "email": "ana@exemplo.com", "telefone": "(31) 98888-7777",
                   "papel": "cliente", "status": true, "criado_em": "2026-11-29T10:12:03-03:00",
                   "data_desativacao": null } ],
      "total": 1, "pagina": 1, "por_pagina": 20, "total_paginas": 1 }
```

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 401 | `NAO_AUTENTICADO` | Sem token | Ir para o login |
| 403 | `ACESSO_NEGADO` | Não é administrador | Mostrar `detail` |
| 422 | `VALIDACAO` | `papel` ou `status` inválido, paginação fora dos limites ou texto acima de 150 caracteres | Ajustar o filtro |

### 6.19 `PATCH /usuarios/{usuario_id}/status` ✅ — Desativar ou reativar um usuário (administrador)

**Tarefas 21 e 55 · RF05 · HU05 · CT17, CT18.** Exige login de **administrador**. Vale para qualquer conta: administrador, dono de quadra ou cliente. Corpo JSON:

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `status` | booleano | sim | `false` desativa a conta; `true` a reativa |

Efeitos da **desativação** (CT17), que valem na hora:

- o login responde `403 USUARIO_INATIVO`, e qualquer requisição com um token ou cookie já emitido também. O front deve tratar esse código como logout;
- as quadras de um dono desativado somem da busca e do detalhe público e não aceitam reservas;
- um cliente desativado não faz nem paga reservas (`403 CLIENTE_INATIVO`).

Reservas canceladas na desativação, na mesma operação:

| Conta desativada | Reservas canceladas | Estorno |
|---|---|---|
| Cliente | As **aguardando pagamento** dele. O horário volta a ficar disponível, e pagar depois dá `403 CLIENTE_INATIVO` | Nenhum (nada foi pago). As reservas já pagas continuam valendo e ainda podem ser canceladas pelo código (6.14) |
| Dono de quadra | Todas as reservas **aguardando pagamento** e **confirmadas** das quadras dele cujo horário ainda não começou. Os horários voltam a ficar disponíveis | **100%** do valor pago, sem a regra das 24 horas, pelo mesmo fluxo de estorno do cancelamento (6.14) |

- O motivo fica em `cancelamento.motivo`, e quem cancelou (o administrador) em `cancelado_por_id`. A consulta da reserva (6.16) mostra esse motivo e os estornos ao cliente. Os textos são:
  - cliente: *"Reserva cancelada pela administração: a conta do cliente foi desativada antes do pagamento."*;
  - dono: *"Reserva cancelada pela administração: a conta do proprietário da quadra foi desativada. Todo valor pago é devolvido ao cliente."*
- Cada cliente afetado recebe um **e-mail** com o motivo, os dados da reserva e o valor devolvido (ou "nada foi cobrado").
- Reservas cujo horário já começou, ou já canceladas, expiradas e concluídas, não mudam. Uma reserva pendente com o prazo de pagamento vencido vira `expirada`, como na rotina de expiração.
- Se o provedor de pagamento falhar, o cancelamento vale do mesmo jeito e o estorno fica `pendente` até a rotina periódica reenviá-lo.

A **reativação** (CT18) devolve o acesso: o login volta a funcionar e as quadras do dono reaparecem. As reservas canceladas na desativação **continuam canceladas**. Pedir o status que a conta já tem não muda nada (`200`, sem alterar a `data_desativacao` e sem cancelar nada).

Resposta `200`: o usuário atualizado, no formato da listagem (6.18), mais `reservas_canceladas`, o número de reservas canceladas pela operação (sempre `0` na reativação).

```json
200 { "id": 4, "nome": "Maria Souza", "email": "maria@email.com", "telefone": "(31) 99999-9999",
      "papel": "dono_quadra", "status": false, "criado_em": "2026-11-24T09:00:00-03:00",
      "data_desativacao": "2026-12-01T12:24:09.805065-03:00", "reservas_canceladas": 3 }
```

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 401 | `NAO_AUTENTICADO` | Sem token | Ir para o login |
| 403 | `ACESSO_NEGADO` | Não é administrador | Mostrar `detail` |
| 404 | `USUARIO_NAO_ENCONTRADO` | Usuário inexistente | Recarregar a lista |
| 422 | `DESATIVAR_PROPRIA_CONTA` | O administrador tentou desativar a própria conta | Esconder a ação na própria linha |
| 422 | `VALIDACAO` | `status` ausente ou não booleano, ou campo desconhecido | — |

**Controle de acesso (tarefa 55):** todas as rotas de `/usuarios` exigem administrador; a exigência fica no próprio roteador da API, e uma rota nova nesse caminho já nasce restrita.

### 6.20 `POST /reservas/{codigo}/avaliacao` ✅ — Avaliar a quadra (cliente, sem login)

**Tarefa 24 · RF06 · HU06 · CT19, CT20, CT21.** Público: o cliente avalia pelo `codigo` da reserva, como no cancelamento (o código é aleatório e só chega a ele por e-mail). Corpo JSON:

| Campo | Tipo | Obrigatório | Observação |
|---|---|---|---|
| `nota` | inteiro | sim | Estrelas, de **1 a 5**. Só número inteiro (`4.5`, `"4"` e `true` dão `422`) |
| `comentario` | texto | não | Até **300 caracteres** (CT21); espaços nas pontas são removidos, e comentário em branco vira `null` |

**Quando a reserva pode ser avaliada:** só quando está **concluída**, ou seja, paga e com o horário já encerrado. A reserva confirmada vira `concluida` no fim do horário: a rotina periódica da API faz isso (a mesma da expiração, a cada `EXPIRACAO_INTERVALO_SEGUNDOS`), e a consulta (6.16) e a própria avaliação também concluem na hora a reserva que a rotina ainda não alcançou. Cada reserva pode ser avaliada **uma vez**, e a avaliação não pode ser editada.

A avaliação fica vinculada à reserva, à quadra e ao cliente, aparece em `GET /quadras/{quadra_id}/avaliacoes` (6.21) e já entra na nota média (CT19).

**Pedido de avaliação por e-mail:** quando a reserva é concluída, o cliente recebe um e-mail no mesmo padrão dos de criação e de pagamento (6.12 e 6.13), com os dados da reserva, a situação "concluída" e o link da tela de avaliação (6.20.1). O e-mail sai uma vez, de quem concluir a reserva primeiro: a rotina periódica ou a consulta (6.16). Não é enviado a cliente desativado, nem quando a própria avaliação conclui a reserva (o cliente já está avaliando).

Resposta `201`: a avaliação publicada (`AvaliacaoPublica`) e a quadra com a nota média já atualizada.

```json
201 {
  "avaliacao": { "id": 7, "nota": 4, "comentario": "Piso bom, rede nova.", "autor": "Ana C.",
                 "data_reserva": "2026-11-30", "criado_em": "2026-12-01T15:10:42-03:00" },
  "quadra": { "id": 1, "nome": "Quadra Central", "nota_media": 4.3, "total_avaliacoes": 4,
              "distribuicao": { "1": 0, "2": 0, "3": 0, "4": 3, "5": 1 } }
}
```

`AvaliacaoPublica`:

| Campo | Tipo | Descrição |
|---|---|---|
| `id` | inteiro | |
| `nota` | inteiro | 1 a 5 |
| `comentario` | texto ou `null` | |
| `autor` | texto | Primeiro nome e inicial do último sobrenome (ex.: `"Ana C."`). O nome completo e o e-mail do cliente não são publicados |
| `data_reserva` | data `AAAA-MM-DD` | Dia em que o cliente usou a quadra |
| `criado_em` | data e hora (`-03:00`) | Quando a avaliação foi enviada |

| HTTP | `code` | Quando | Na tela |
|---|---|---|---|
| 404 | `RESERVA_NAO_ENCONTRADA` | Código inexistente | Pedir para conferir o código |
| 403 | `CLIENTE_INATIVO` | O cliente foi desativado pelo administrador | Mostrar `detail` |
| 422 | `AVALIACAO_NAO_PERMITIDA` | A reserva não está concluída: aguardando pagamento, confirmada com o horário ainda por vir ou em andamento, cancelada ou expirada (CT20). Traz `status_reserva` | Mostrar `detail` (*"Só quem utilizou a quadra pode avaliar..."*) |
| 409 | `AVALIACAO_JA_REALIZADA` | A reserva já foi avaliada | Mostrar a avaliação existente |
| 422 | `VALIDACAO` | `nota` ausente, fora de 1 a 5 ou não inteira; `comentario` acima de 300 caracteres; campo desconhecido | Erro no campo |

#### 6.20.1 Link de avaliação enviado por e-mail (tarefa 24)

O pedido de avaliação traz um link para a tela de avaliação do front-end, no formato:

```
{FRONTEND_URL}{FRONTEND_ROTA_AVALIACAO}?codigo=MZ-7K4P2QXA
padrão: http://localhost:8080/#/avaliar-reserva?codigo=MZ-7K4P2QXA
```

- **O front-end precisa ter a rota `/avaliar-reserva`.** Como no link de cancelamento (6.14.1), o padrão usa `#`; com `usePathUrlStrategy()`, configure `FRONTEND_ROTA_AVALIACAO=/avaliar-reserva` no backend.
- A tela lê o parâmetro `codigo` da URL, busca a reserva com `GET /reservas/{codigo}` (6.16) e, com `avaliacao_permitida = true`, mostra o formulário de estrelas e comentário, que chama `POST /reservas/{codigo}/avaliacao` (fluxo 7.17). Se a reserva já tiver `avaliacao`, mostra a avaliação feita.
- Aberta sem `codigo`, a tela pede o código.

### 6.21 `GET /quadras/{quadra_id}/avaliacoes` ✅ — Avaliações e nota média da quadra (público)

**Tarefa 25 · CT19.** Público, para a página da quadra. Parâmetros opcionais `pagina` e `por_pagina`, como em `GET /quadras` (padrão 1 e 20; máximo 100).

A nota média é **calculada a cada consulta** a partir das avaliações gravadas, então já inclui uma avaliação assim que ela é enviada. A quadra segue a visibilidade do detalhe (6.9): inativa, ou de dono desativado, só aparece para o próprio dono e o administrador (com o token); para os demais, `404`.

Resposta `200`:

| Campo | Tipo | Descrição |
|---|---|---|
| `quadra_id` | inteiro | |
| `nota_media` | número ou `null` | Média de todas as avaliações, com uma casa decimal (4,25 vira `4.3`); `null` se a quadra ainda não tem avaliações |
| `total_avaliacoes` | inteiro | |
| `distribuicao` | objeto | Quantas avaliações de cada nota, com todas as chaves de `"1"` a `"5"` (para as barras de estrelas) |
| `avaliacoes` | página de `AvaliacaoPublica` (6.20) | `itens`, `total`, `pagina`, `por_pagina`, `total_paginas`; das mais recentes para as mais antigas |

O resumo (`nota_media`, `total_avaliacoes`, `distribuicao`) considera **todas** as avaliações, não só as da página.

```json
200 {
  "quadra_id": 1, "nota_media": 4.3, "total_avaliacoes": 4,
  "distribuicao": { "1": 0, "2": 0, "3": 0, "4": 3, "5": 1 },
  "avaliacoes": { "itens": [ { "id": 7, "nota": 4, "comentario": "Piso bom, rede nova.", "autor": "Ana C.",
                               "data_reserva": "2026-11-30", "criado_em": "2026-12-01T15:10:42-03:00" } ],
                  "total": 4, "pagina": 1, "por_pagina": 20, "total_paginas": 1 }
}
```

Erros: `404 QUADRA_NAO_ENCONTRADA`, `401 NAO_AUTENTICADO` (token enviado e inválido, como em 6.9) e `422 VALIDACAO` (`quadra_id` não numérico, `pagina` ou `por_pagina` fora dos limites).

## 7. Fluxos das telas

### 7.1 Cadastro de quadra (tarefas 32 e 51 do front-end)

```
[Formulário preenchido] → POST /quadras
    ├─ 422 VALIDACAO → mostrar erros[] nos campos; parar
    └─ 201 → guardar id
         └─ havia fotos selecionadas? → POST /quadras/{id}/fotos
               ├─ 201 → sucesso; se rejeitadas[] não estiver vazio, avisar quais fotos foram recusadas e por quê
               └─ 422 FOTOS_REJEITADAS → a quadra foi criada sem fotos; mostrar motivos e permitir novo envio
```

Validações recomendadas também na interface, para feedback imediato e espelhando o backend:
- contador e limite de **500** caracteres na descrição (`maxLength: 500`) — CT10;
- seletor de arquivos restrito a `jpg/jpeg/png/webp`, com aviso para arquivos acima de 5 MB;
- máscara de CEP (`00000-000`) e lista de UFs.

### 7.2 Mapeamento de campos — formulário de cadastro de quadra

| Campo na tela (sugestão) | Widget sugerido | Campo da API |
|---|---|---|
| Nome da quadra | `TextFormField` (máx. 150) | `nome` |
| Descrição | `TextFormField` multilinha, `maxLength: 500` | `descricao` |
| Tipo de piso | `DropdownButtonFormField<TipoPiso>` | `tipo_piso` (`TipoPiso.api`) |
| Quadra coberta | `Switch` / `Checkbox` | `coberta` |
| Capacidade máxima de jogadores | `TextFormField` numérico | `limite_jogadores` |
| Valor do aluguel (R$/hora) | `TextFormField` monetário | `preco_hora` |
| Endereço (rua) | `TextFormField` | `endereco` |
| Número | `TextFormField` (opcional) | `numero` |
| Bairro | `TextFormField` | `bairro` |
| Cidade | `TextFormField` | `cidade` |
| Estado | `DropdownButtonFormField` com as UFs | `estado` |
| CEP | `TextFormField` com máscara | `cep` |
| Fotos | seletor múltiplo de imagens | enviadas depois, em `POST /quadras/{id}/fotos` (campo `fotos`) |

### 7.3 Cadastro de dono de quadra (tela `/cadastro-login`)

```
[Login] → "Cadastre-se aqui" → [/cadastro-login preenchido] → POST /auth/registro
    ├─ 422 VALIDACAO → mostrar erros[] nos campos; parar
    ├─ 409 EMAIL_JA_CADASTRADO → erro no e-mail + link "Já tem conta? Entrar"
    └─ 201 → POST /auth/login com o mesmo e-mail e senha → guardar o X-CSRF-Token → área do dono
            (ou: mensagem de sucesso e voltar para /login)
```

Validações recomendadas também na interface: e-mail com `TextInputType.emailAddress`, senha com pelo menos 8 caracteres, confirmação de senha igual à senha e máscara de telefone opcional.

### 7.4 Mapeamento de campos — formulário de cadastro de dono

| Campo na tela (sugestão) | Widget sugerido | Campo da API |
|---|---|---|
| Nome completo | `TextFormField` (máx. 150) | `nome` |
| E-mail | `TextFormField`, `keyboardType: emailAddress` | `email` |
| Telefone (opcional) | `TextFormField` com máscara `(00) 00000-0000` | `telefone` |
| Senha | `TextFormField`, `obscureText`, mín. 8 | `senha` |
| Confirmar senha | `TextFormField`, `obscureText` | *(só na tela, não é enviado)* |

### 7.5 Busca e detalhes de quadras (página inicial → `/quadras`, tarefas 45 e 56)

```
[Barra de busca: cidade + superfície] → "BUSCAR QUADRAS"
    → GET /quadras?cidade=<texto>&tipo_piso=<valor ou omitir>
        ├─ 422 VALIDACAO → valor de filtro inválido (ver P01)
        └─ 200 → navegar para /quadras com a página de resultados
              ├─ itens vazio → "Nenhuma quadra encontrada."
              ├─ pagina < total_paginas → botão "carregar mais" (pagina + 1)
              └─ tocar num card → GET /quadras/{id} → tela de detalhes (fotos, descrição, endereço, preço)
```

Hoje a barra de busca filtra uma lista fixa no próprio Flutter, normalizando acentos com `normalizarCidade`. Com a API, **envie o texto digitado como está**: a busca por palavras, sem diferenciar maiúsculas nem acentos, já é feita no backend. "Qualquer tipo" no seletor de superfície = **não enviar** `tipo_piso`.

### 7.6 Mapeamento de campos — card de resultado e detalhes

| Elemento na tela (sugestão) | Campo da API |
|---|---|
| Imagem do card | `foto_principal` (lista) ou `fotos[]` (detalhe); `null` → imagem padrão |
| Nome | `nome` |
| Superfície | `tipo_piso` → rótulo da seção 5 |
| Coberta / descoberta | `coberta` |
| Preço (R$/hora) | `preco_hora` (número) |
| Capacidade | `limite_jogadores` |
| Localização no card | `bairro`, `cidade` - `estado` |
| Endereço completo (detalhe) | `endereco`, `numero`, `bairro`, `cidade`, `estado`, `cep` |
| Descrição (detalhe) | `descricao` |

### 7.7 Gerenciamento de horários (área do dono)

```
[Minhas quadras] → escolher quadra → GET /quadras/{id}/horarios?data_inicio=..&data_fim=..
    → grade (dias × horas) colorida por status

[Gerar horários: período, dias da semana, abertura, fechamento, preço opcional]
    → POST /quadras/{id}/horarios
        ├─ 422 → erros nos campos / PERIODO_SEM_DATAS
        └─ 201 → "N horários criados"; se ignorados[] não estiver vazio: "M ignorados" (listar motivos)
              → recarregar a grade

[Tocar num horário]
    ├─ disponivel → ações: Bloquear (PATCH status=bloqueado), Alterar preço (PATCH preco), Remover (DELETE)
    ├─ bloqueado  → ações: Desbloquear (PATCH status=disponivel), Remover (DELETE)
    └─ reservado ou passado → sem ações (o backend responde 409)
         DELETE com 409 HORARIO_COM_HISTORICO → oferecer "Bloquear" no lugar
```

### 7.8 Mapeamento de campos — formulário de geração de horários

| Campo na tela (sugestão) | Widget sugerido | Campo da API |
|---|---|---|
| Período | `showDateRangePicker` (início ≥ hoje, até 92 dias) | `data_inicio`, `data_fim` (`AAAA-MM-DD`) |
| Dias da semana | `FilterChip` de Seg a Dom | `dias_semana` (`DateTime.monday` = 1 … `DateTime.sunday` = 7) |
| Abre às | `showTimePicker` | `hora_abertura` (`HH:MM`) |
| Fecha às | `showTimePicker` | `hora_fechamento` (`HH:MM`) |
| Preço por hora (opcional) | `TextFormField` monetário; vazio = preço da quadra | `preco` |

### 7.9 Disponibilidade para o cliente (detalhes da quadra → reserva)

```
[Detalhes da quadra] → GET /quadras/{id}/horarios?data_inicio=..&data_fim=..   (sem login)
    → agrupar por data (ex.: abas ou calendário dos próximos 7 dias)
    → cada horário: "HH:MM–HH:MM · R$ preco_efetivo"
    ├─ lista vazia → "Sem horários disponíveis neste período"
    └─ tocar num horário → [formulário da reserva] → POST /reservas (sem login)
           ├─ 422 VALIDACAO → erros nos campos
           ├─ 422 LIMITE_JOGADORES_EXCEDIDO → erro em "jogadores" com limite_jogadores
           ├─ 422 LIMITE_RESERVAS_DIA / 403 CLIENTE_INATIVO → mostrar detail
           ├─ 409 HORARIO_INDISPONIVEL / HORARIO_PASSADO / 404 → avisar, recarregar a lista
           └─ 201 → [Reserva criada]: codigo em destaque, resumo e contagem até expira_em
                  → [Pagamento]
```

### 7.11 Pagamento da reserva

```
[Reserva criada] → escolher método (Pix, crédito, débito) → POST /reservas/{codigo}/pagamento
    ├─ 201 → [Reserva confirmada]: código, quadra, data e hora, valor pago
    ├─ 402 PAGAMENTO_RECUSADO → "Pagamento não aprovado" + tentar de novo (até expira_em)
    ├─ 409 RESERVA_EXPIRADA → "O prazo terminou" → voltar à disponibilidade
    └─ 409 RESERVA_JA_CONFIRMADA → mostrar a reserva confirmada
```

Enquanto o pagamento for simulado, a tela pode ter uma opção de demonstração, como um interruptor "Simular recusa", que envia `resultado_simulado: "recusado"`.

### 7.12 Cancelamento da reserva

```
[Link do e-mail: /#/cancelar-reserva?codigo=...] ─┐
[Reserva] → "Cancelar reserva" ───────────────────┴→ código (preenchido) (+ motivo opcional) → confirmar
    → POST /reservas/{codigo}/cancelamento
    ├─ 201 → [Reserva cancelada]: valor_estorno e status de cada estorno
    │        ("R$ 80,00 devolvidos", "devolução em processamento" ou "nada foi cobrado")
    ├─ 422 PRAZO_CANCELAMENTO_EXCEDIDO → "Só é possível cancelar até 24 horas antes"
    ├─ 404 RESERVA_NAO_ENCONTRADA → "Confira o código"
    └─ 409 RESERVA_CANCELADA / RESERVA_EXPIRADA / RESERVA_CONCLUIDA → mostrar `detail`
```

Para uma reserva confirmada, a tela pode esconder ou desabilitar o botão quando faltarem menos de 24 horas para o início (data e hora locais do horário); a API faz a mesma verificação.

### 7.13 Edição de quadra (área do dono)

```
[Minhas quadras] → abrir quadra → "Editar" → formulário preenchido com GET /quadras/{id}
    → PATCH /quadras/{id} só com os campos alterados
    ├─ 200 → atualizar a tela com a quadra devolvida
    ├─ 422 VALIDACAO → erro em cada campo (mesmos campos de 7.2)
    └─ 403 ACESSO_NEGADO → mostrar `detail`
```

O formulário é o mesmo do cadastro (7.2), mais um interruptor **"Quadra ativa"** (`ativa`). Ao desativar, vale confirmar: a quadra deixa de aparecer para os clientes.

### 7.14 Consulta da reserva pelo cliente (tarefas 29 e 59 do front-end)

```
[Link ou tela "Minha reserva"] → código → GET /reservas/{codigo}
    ├─ 200 → [Reserva]: status, quadra, data e hora, valor, pagamentos
    │        ├─ cancelamento_permitido = true → botão "Cancelar reserva" (fluxo 7.12)
    │        │     confirmada: "Cancele até {cancelamento_ate} para receber {percentual}% de volta"
    │        ├─ aguardando_pagamento → botão "Pagar" (fluxo 7.11) até expira_em
    │        ├─ avaliacao_permitida = true → botão "Avaliar quadra" (fluxo 7.17)
    │        ├─ avaliacao preenchida → mostrar as estrelas e o comentário enviados
    │        └─ cancelada/expirada → mostrar cancelamento.valor_estorno e o status dos estornos
    └─ 404 RESERVA_NAO_ENCONTRADA → "Confira o código"
```

### 7.15 Reservas do dono (tarefas 34 e 61 do front-end)

```
[Área do dono] → "Reservas" → GET /quadras/minhas/reservas?data_inicio={hoje}
    → lista: data, horário, quadra, cliente (nome, e-mail, telefone), jogadores, status
    → busca pelo nome da quadra → GET /quadras/minhas/reservas?nome={texto}
    → filtros de status e período; paginação por `pagina`
```

### 7.16 Gerenciamento de usuários (área do administrador)

```
[Área do administrador] → "Usuários" → GET /usuarios
    → tabela: nome, e-mail, papel, status (ativo/inativo)
    → busca por nome e/ou e-mail → GET /usuarios?nome={texto}&email={texto}
    → filtros de papel e status; paginação por `pagina`
    → "Desativar" / "Reativar" na linha → confirmar → PATCH /usuarios/{id}/status {"status": false|true}
        ├─ 200 → atualizar a linha com o usuário devolvido
        └─ 422 DESATIVAR_PROPRIA_CONTA → mostrar `detail`
    └─ 403 ACESSO_NEGADO → a conta logada não é de administrador
```

Na linha do próprio administrador (o `id` de `GET /auth/me`), esconda ou desabilite o botão "Desativar". Na confirmação, vale avisar o efeito: para um dono, as quadras somem para os clientes e as reservas futuras são canceladas com estorno integral; para um cliente, as reservas ainda não pagas são canceladas. Depois, mostre `reservas_canceladas` ("3 reservas canceladas").

### 7.17 Avaliação da quadra (tarefas 38, 39 e 40 do front-end)

```
[Minha reserva (7.14)] ou [link do e-mail → /avaliar-reserva?codigo=... (6.20.1)]
    → avaliacao_permitida = true → botão "Avaliar quadra"
    → [Formulário]: 1 a 5 estrelas + comentário (contador "n/300", maxLength: 300)
    → POST /reservas/{codigo}/avaliacao {"nota": 4, "comentario": "..."}
        ├─ 201 → "Obrigado pela avaliação!"; mostrar a nota e quadra.nota_media
        ├─ 422 AVALIACAO_NAO_PERMITIDA → mostrar `detail` (só quem usou a quadra avalia, CT20)
        ├─ 409 AVALIACAO_JA_REALIZADA → recarregar a reserva e mostrar a avaliação feita
        └─ 422 VALIDACAO → erro no campo (nota ou comentário)

[Detalhes da quadra (7.5)] → GET /quadras/{id}/avaliacoes
    → topo: nota_media (★ 4,3) e total_avaliacoes; barras com distribuicao
    → lista: autor, estrelas, comentário, data_reserva; "carregar mais" por `pagina`
    → nota_media = null → "Ainda sem avaliações"
```

Com `avaliacao_permitida = false` e a reserva ainda `confirmada`, a tela pode explicar que a avaliação fica disponível depois do horário (tarefa 39). O formulário não precisa aceitar meia estrela: a nota é inteira.

### 7.10 Mapeamento de campos — formulário da reserva

| Campo na tela (sugestão) | Widget sugerido | Campo da API |
|---|---|---|
| Horário escolhido (só leitura) | resumo "dd/mm · HH:MM–HH:MM · R$" | `quadra_id`, `horario_id` |
| Quantidade de jogadores | `DropdownButtonFormField` de 1 até `limite_jogadores` da quadra | `quantidade_jogadores` |
| Nome | `TextFormField` | `nome` |
| E-mail | `TextFormField` com `TextInputType.emailAddress` | `email` |
| Telefone (opcional) | `TextFormField` com máscara | `telefone` |
| Observações (opcional) | `TextFormField` multilinha, `maxLength: 300` | `observacoes` |

## 8. Endpoints planejados

Ainda **não disponíveis**. Os caminhos são indicativos e podem mudar; este documento será atualizado quando cada um for implementado.

| Tarefa (EAP) | Funcionalidade | Endpoint previsto |
|---|---|---|
| — | Nenhum: todos os endpoints do backend previstos na EAP estão implementados | — |

## Histórico de alterações

| Versão | Data | Alteração |
|---|---|---|
| 0.21.0 | 01/12/2026 | Avaliações (tarefas 24 e 25): `POST /reservas/{codigo}/avaliacao` (6.20), sem login, com `nota` inteira de 1 a 5 e `comentario` opcional de até 300 caracteres, só para reserva concluída e uma vez por reserva; `GET /quadras/{quadra_id}/avaliacoes` (6.21), público, com `nota_media`, `total_avaliacoes`, `distribuicao` e as avaliações paginadas. A reserva confirmada passa a `concluida` quando o horário termina (rotina periódica, consulta e avaliação). `GET /reservas/{codigo}` (6.16) ganha `avaliacao` e `avaliacao_permitida`. Na conclusão, o cliente recebe um e-mail pedindo a avaliação, com o link da tela de avaliação (6.20.1); nova configuração `FRONTEND_ROTA_AVALIACAO`, e o front precisa da rota `/avaliar-reserva`. Novos códigos `AVALIACAO_NAO_PERMITIDA` e `AVALIACAO_JA_REALIZADA`; `CLIENTE_INATIVO` também na avaliação. Fluxo 7.17. Tarefas 24 e 25 retiradas dos planejados. |
| 0.20.0 | 01/12/2026 | Desativação e reativação de usuários (tarefas 21 e 55): `PATCH /usuarios/{usuario_id}/status` (6.19), só para o administrador, que não pode desativar a própria conta. A desativação cancela as reservas não pagas do cliente e as reservas futuras das quadras do dono (com estorno de 100%), com o motivo em `cancelamento.motivo`, avisa os clientes por e-mail e responde `reservas_canceladas`. O pagamento de reserva de cliente desativado dá `403 CLIENTE_INATIVO` (6.13). `GET /usuarios` passa a trazer `data_desativacao`. Novos códigos `USUARIO_NAO_ENCONTRADO` e `DESATIVAR_PROPRIA_CONTA`. Fluxo 7.16 com as ações. Tarefas 21 e 55 retiradas dos planejados. |
| 0.19.0 | 01/12/2026 | Listagem e pesquisa de usuários (tarefa 19): `GET /usuarios` (6.18), só para o administrador, com pesquisa por `nome` e `email`, filtros de `papel` e `status` e paginação. Fluxo 7.16. Tarefa 19 retirada dos planejados. |
| 0.18.0 | 01/12/2026 | **Mudanças incompatíveis:** o cancelamento (6.14) não pede mais o e-mail: basta o código, e o corpo (só `motivo`) é opcional; enviar `email` agora dá `422 VALIDACAO`. A tela de cancelamento (6.14.1, 7.12) não pede mais o e-mail. Removida a rota `GET /quadras/{quadra_id}/reservas`; em `GET /quadras/minhas/reservas` (6.17), novo filtro `nome`, pelo nome da quadra. |
| 0.17.0 | 30/11/2026 | Consulta das reservas (tarefas 18 e 49): `GET /reservas/{codigo}` (6.16), pública, com pagamentos, cancelamento, `cancelamento_permitido` e `cancelamento_ate`; `GET /quadras/minhas/reservas` e `GET /quadras/{quadra_id}/reservas` (6.17), do dono, com filtros de status e período e paginação. `PERIODO_INVALIDO` também na listagem de reservas. Fluxos 7.14 e 7.15. Removidas dos planejados. |
| 0.16.0 | 30/11/2026 | Datas e horas dos registros (`criado_em`, `expira_em`, `confirmada_em`, `pago_em`, `cancelado_em`, `solicitado_em`, `processado_em`, `atualizado_em`) passam a sair no horário de Brasília com deslocamento (`-03:00`) em vez de UTC com `Z`. É o mesmo instante; o banco continua em UTC. Convenções (seção 2) e exemplos atualizados. |
| 0.15.0 | 29/11/2026 | E-mails ao cliente (tarefa 69, adicionada ao cronograma): na criação da reserva (6.12) e no pagamento aprovado (6.13), com o código da reserva, os dados, o prazo ou a regra de cancelamento e o link da tela de cancelamento (6.14.1). Novas configurações `FRONTEND_URL` e `FRONTEND_ROTA_CANCELAMENTO`; o front precisa da rota `/cancelar-reserva`, que lê `codigo` da URL e pede o e-mail. Fluxo 7.12. Nenhum campo da API mudou. |
| 0.14.0 | 29/11/2026 | Estorno no cancelamento (tarefa 54): `CancelamentoPublico` ganha `estornos` (`valor`, `status`, `codigo_transacao`, `solicitado_em`, `processado_em`), e o pagamento passa a `estornado` ou `estornado_parcialmente`. Estornos pendentes por falha do provedor são reenviados pela rotina periódica. Rótulos de `status_estorno`. Removida dos planejados. |
| 0.13.0 | 29/11/2026 | Edição da quadra pelo dono (tarefa 68, adicionada ao cronograma): `PATCH /quadras/{quadra_id}` (6.15), parcial, com as regras do cadastro e o campo `ativa` para desativar e reativar a quadra. Fluxo 7.13. |
| 0.12.0 | 29/11/2026 | Cancelamento da reserva pelo cliente (tarefa 16): `POST /reservas/{codigo}/cancelamento` (6.14), com confirmação do e-mail. Confirmada, só com 24 horas de antecedência (CT05/CT06) e estorno de 100%; aguardando pagamento, a qualquer momento e sem estorno. Libera o horário e avisa o dono por e-mail (CT14). Novo código `PRAZO_CANCELAMENTO_EXCEDIDO`. Fluxo 7.12. |
| 0.11.0 | 28/11/2026 | Expiração automática das reservas não pagas (tarefa 53, CT03): uma rotina do backend, a cada `EXPIRACAO_INTERVALO_SEGUNDOS` (padrão 60), marca como `expirada` as reservas `aguardando_pagamento` com `expira_em` vencido e devolve o horário à disponibilidade. Sem endpoint novo nem mudança de campos. Removida dos planejados. |
| 0.10.0 | 28/11/2026 | Pagamento simulado da reserva (tarefa 15): `POST /reservas/{codigo}/pagamento` (6.13). Aprovado, confirma a reserva (CT01); recusado, responde `402 PAGAMENTO_RECUSADO` e mantém a reserva aguardando (CT13); prazo vencido, expira a reserva e libera o horário (CT03). `ReservaPublica` ganha `confirmada_em`. Novos códigos `PAGAMENTO_RECUSADO`, `RESERVA_NAO_ENCONTRADA`, `RESERVA_EXPIRADA`, `RESERVA_JA_CONFIRMADA`, `RESERVA_CANCELADA` e `RESERVA_CONCLUIDA`. Rótulos de `status_pagamento` e `metodo_pagamento`. Fluxo 7.11. |
| 0.9.0 | 27/11/2026 | Criação da reserva pelo cliente sem login (tarefa 14): `POST /reservas` (6.12), que valida o limite de jogadores (CT04), o conflito de horário (CT02) e o limite de 2 reservas ativas por data. Novos códigos `LIMITE_JOGADORES_EXCEDIDO`, `LIMITE_RESERVAS_DIA`, `CLIENTE_INATIVO` e `RESERVA_CONFLITO`. Rótulos de `status_reserva`. Fluxo e mapeamento do formulário da reserva (7.9 e 7.10). **Nome mais rígido**, na reserva e no cadastro de dono: só letras, espaço, apóstrofo, hífen e ponto, com pelo menos 2 letras (antes só recusava nome vazio). |
| 0.8.0 | 27/11/2026 | Disponibilidade pública (tarefa 52): `GET /quadras/{id}/horarios` passa a aceitar o cliente sem login e mostra só horários disponíveis que ainda não começaram; o dono e o administrador continuam vendo todos (6.11.2). Validação de conflitos para a reserva, com o novo código `409 HORARIO_INDISPONIVEL` (CT02). Fluxo da disponibilidade para o cliente (7.9). |
| 0.7.0 | 27/11/2026 | Sessão por cookie HttpOnly `muzzi_session` com proteção CSRF (front web), convivendo com o `Authorization: Bearer` (Swagger, testes). O login continua `200` com `access_token` e passa a gravar o cookie e devolver `X-CSRF-Token`. Novas rotas `GET /auth/csrf` e `POST /auth/logout` (6.3.1 e 6.3.2). Novos códigos `403 CSRF_INVALIDO` e `403 ORIGEM_NAO_PERMITIDA`. Front pelo compose da raiz em `localhost:8080`, com `/api/` e `/uploads/` repassados pelo nginx. |
| 0.6.0 | 27/11/2026 | Gerenciamento de horários (tarefa 20): `POST`, `GET`, `PATCH` e `DELETE` em `/quadras/{id}/horarios` (seção 6.11), com geração em lote, horários ignorados com motivo e preservação dos reservados (CT12); no `PATCH`, `status` é o enum `StatusHorarioAlteravel`. Convenção de data e hora dos horários (local, `HH:MM`). Novos códigos de erro `HORARIO_*`, `PERIODO_SEM_DATAS` e `PERIODO_INVALIDO`. Fluxo e mapeamento da tela de horários (7.7 e 7.8). |
| 0.5.0 | 27/11/2026 | **Mudança incompatível:** a URL base passa de `/api/v1` para `/api`, sem versão no caminho (ex.: `POST /api/auth/login`). |
| 0.4.1 | 26/11/2026 | Correção: requisição sem token agora responde `401` no formato padrão, com `code = NAO_AUTENTICADO` (antes vinha `{"detail": "Not authenticated"}`, sem `code`). Erros do próprio framework (endereço inexistente, método não permitido) também saem com `code`. Novo código `405 METODO_NAO_PERMITIDO`. |
| 0.4.0 | 25/11/2026 | Consulta de quadras (tarefa 13): `GET /quadras` (busca pública por cidade, tipo de piso e coberta, paginada), `GET /quadras/{id}` (detalhe público; inativa só para o dono e o administrador) e `GET /quadras/minhas` (quadras do dono). Convenção de listagens paginadas. Fluxo e mapeamento da busca (7.5 e 7.6). |
| 0.3.0 | 24/11/2026 | Cadastro público de dono de quadra (`POST /auth/registro`, pendência P03), com o erro `409 EMAIL_JA_CADASTRADO`. Seções 6.4 a 6.6 renumeradas para 6.5 a 6.7. Fluxo e mapeamento da tela `/cadastro-login` (7.3 e 7.4). |
| 0.2.0 | 23/11/2026 | Cadastro de quadras (`POST /quadras`) e envio/remoção de fotos (tarefa 12). Padronização dos erros de validação (`code = VALIDACAO` com `erros[]` em português). Datas passam a sair em UTC com `Z`; valores monetários como número. |
| 0.1.0 | 22/11/2026 | Primeira versão: `GET /health`, `POST /auth/login`, `GET /auth/me`, formato de erro `{detail, code}`. |
