# Muzzi Tennis — Backend

API REST do Muzzi Tennis. **FastAPI** + **SQLAlchemy 2** + **Alembic** + **MySQL 8**.

Artefatos de referência (fonte da verdade para regras de negócio):

- [Documento de Visão](../docs/gerenciamento/documento_visao.md) — requisitos, histórias (HU) e cenários de teste (CT)
- [Modelo de Dados](../docs/db/modelo_dados.md) — tabelas, enums e **decisões de implementação (D1–D6)**
- [Cronograma / EAP](../docs/gerenciamento/cronograma.md) — tarefas do backend e status
- [Riscos](../docs/gerenciamento/documento_riscos.md)
- [Pendências](../docs/pendencias.md) — decisões em aberto que bloqueiam tarefas
- [Contrato de integração com o front-end](../docs/integracao_frontend.md) — **atualize junto com qualquer mudança de endpoint, campo, validação, erro ou enum**

## Como rodar (desenvolvimento)

Pré-requisitos: Docker e, para a opção B, Python 3.12+. O **banco sempre roda no Docker**; a API pode rodar no Docker (A) ou no venv (B).

| | A — API no Docker | B — API no venv |
|---|---|---|
| Indicado para | Testar como na entrega, sem instalar Python | Desenvolver: recarrega a cada alteração (`--reload`) e permite depurar |
| Alterou o código? | Precisa de `--build` de novo | Recarrega sozinho |

As duas usam a porta **8000**: rode **uma de cada vez**.

**Tudo de uma vez (front + API + banco):** na raiz do repositório, `docker compose up -d --build`. O front fica em <http://localhost:8080> e a API em <http://localhost:8000>. Esse compose lê o `backend/.env` (faça o passo 1 antes). Ele usa o mesmo banco (volume `muzzi-tennis_mysql_data`) e as mesmas portas deste: suba um ou outro.

### 1. Banco de dados (comum às duas)

```bash
cd backend
cp .env.example .env            # só na primeira vez
docker compose up -d db         # MySQL 8.4 em localhost:3306
```

### 2A. API no Docker

```bash
docker compose --profile api up -d --build    # aplica as migrações e sobe em :8000
docker compose --profile api logs -f api      # acompanhar os logs (Ctrl+C sai)
docker compose --profile api stop api         # parar a API (o banco continua)
```

Para rodar os scripts dentro do container, prefixe com `docker compose exec api`, como no passo 3.

### 2B. API no venv

```bash
python3 -m venv .venv && source .venv/bin/activate     # só na primeira vez
pip install -e ".[dev]"                                 # só na primeira vez / ao mudar dependências
alembic upgrade head                                    # aplica as migrações
uvicorn app.main:app --reload                           # sobe em :8000
```

### 3. Usuários para teste

Clientes não fazem login. **Donos de quadra** podem se cadastrar pela API (`POST /api/auth/registro`, passo 2 do roteiro do Swagger) ou pelo script. **Administradores** só são criados pelo script. A senha é pedida no terminal. Se o e-mail já existir, o script atualiza o usuário: troca a senha, aplica o papel informado e reativa a conta. Isso serve para redefinir a senha de um usuário de teste.

```bash
# venv:
python -m app.scripts.criar_usuario --papel dono_quadra --nome "Dono Teste" --email dono@muzzi.local
python -m app.scripts.criar_usuario --papel administrador --nome "Admin" --email admin@muzzi.local
# Docker: o mesmo comando com o prefixo
docker compose exec api python -m app.scripts.criar_usuario --papel dono_quadra --nome "Dono Teste" --email dono@muzzi.local
```

## Teste manual pelo Swagger

Abra <http://localhost:8000/docs>. O contrato de cada endpoint está em [`docs/integracao_frontend.md`](../docs/integracao_frontend.md).

1. **Saúde:** `GET /api/health` → *Try it out* → *Execute*. Esperado: `{"status": "ok", "banco": "ok"}`.
2. **Cadastro de dono:** `POST /api/auth/registro` com `{"nome": "Maria Souza", "email": "maria@muzzi.local", "telefone": "(31) 99999-9999", "senha": "senha-segura-123"}`. Esperado: `201` com `papel = dono_quadra`. Repetir o mesmo e-mail dá `409 EMAIL_JA_CADASTRADO`; uma senha curta dá `422`.
3. **Login:** clique em **Authorize** (cadeado, no topo), preencha `username` com o e-mail do dono e `password` com a senha e confirme. Daqui em diante o Swagger envia o token sozinho. O login também grava o cookie de sessão do front no navegador: para ficar **sem login** (passos 8 e 10), chame antes `POST /api/auth/logout` e só depois clique em Authorize → *Logout*.
4. **Conferir o usuário:** `GET /api/auth/me` deve devolver o papel `dono_quadra`.
5. **Cadastrar quadra (CT07):** `POST /api/quadras` com o corpo abaixo. Esperado: `201`, com `estado` em maiúsculas e o `cep` formatado.
   ```json
   {
     "nome": "Quadra Central", "descricao": "Quadra coberta com iluminação.",
     "tipo_piso": "saibro", "coberta": true, "limite_jogadores": 4, "preco_hora": 80,
     "endereco": "Rua das Flores", "numero": "100", "bairro": "Centro",
     "cidade": "João Monlevade", "estado": "mg", "cep": "35930000"
   }
   ```
6. **Validações (CT08, CT10):** reenvie com `{}`, com uma `descricao` de 501 caracteres, `"tipo_piso": "carpete"` ou `"cep": "123"`. Esperado: `422`, `code = VALIDACAO` e a lista `erros` indicando cada campo.
7. **Fotos (CT09):** `POST /api/quadras/{quadra_id}/fotos` com o `id` da quadra. Em `fotos`, clique em **Escolher arquivo**. Para mandar mais de um arquivo, use *Add string item*: cada clique cria um novo seletor. Misture uma imagem (JPEG/PNG/WebP) com um PDF ou TXT. Esperado: `201`, a imagem em `fotos` e o outro arquivo em `rejeitadas`, com o motivo. Abra `http://localhost:8000` + a `url` devolvida para ver a imagem. Só arquivos inválidos dão `422 FOTOS_REJEITADAS`.
8. **Permissões:** faça login como administrador (Authorize → *Logout* → login de novo) e tente `POST /quadras`: `403`. Sem login: `401`.
9. **Remover foto:** `DELETE /api/quadras/{quadra_id}/fotos/{foto_id}` → `204`. Se era a principal, a próxima foto vira a principal (confira no banco).
10. **Consultar quadras (tarefa 13):** sem login (Authorize → *Logout*), `GET /api/quadras` com `cidade = joao monlevade` (sem acento) e `tipo_piso = saibro`: a quadra cadastrada aparece. `GET /api/quadras/{quadra_id}` traz o detalhe com as fotos. Logado como dono, `GET /api/quadras/minhas` lista as quadras dele, inclusive as inativas.
11. **Horários (tarefa 20):** logado como dono, `POST /api/quadras/{quadra_id}/horarios` com `{"data_inicio": "<data futura AAAA-MM-DD>", "data_fim": "<mesma data + 6 dias>", "dias_semana": [1, 3, 5], "hora_abertura": "08:00", "hora_fechamento": "12:00"}`. Esperado: `201`, com os horários em `criados`. Repita o mesmo pedido: nada é duplicado e tudo volta em `ignorados`. Depois:
    - `GET .../horarios` com o mesmo período lista os horários;
    - `PATCH .../horarios/{horario_id}` com `{"status": "bloqueado"}` bloqueia um horário;
    - `DELETE .../horarios/{horario_id}` remove um horário livre.
12. **Disponibilidade (tarefa 52):** bloqueie um dos horários (passo 11) e saia do login (`POST /api/auth/logout`, depois Authorize → *Logout*). `GET /api/quadras/{quadra_id}/horarios` mostra só os horários disponíveis, sem o bloqueado. Com `status = bloqueado`: `403`. Logado como dono, a mesma rota mostra todos os status.
13. **Reserva (tarefa 14):** sem login, `POST /api/reservas` com `{"quadra_id": <id>, "horario_id": <id de um horário disponível>, "quantidade_jogadores": 2, "nome": "Ana Cliente", "email": "ana@muzzi.local"}`. Esperado: `201`, com o `codigo` (ex.: `MZ-7K4P2QXA`), `status = aguardando_pagamento` e `expira_em` uma hora depois. O horário some da disponibilidade (passo 12). Repetir o mesmo horário dá `409 HORARIO_INDISPONIVEL`; mais jogadores que o limite da quadra dá `422 LIMITE_JOGADORES_EXCEDIDO`; uma terceira reserva do mesmo e-mail na mesma data dá `422 LIMITE_RESERVAS_DIA`.
14. **Pagamento (tarefa 15):** `POST /api/reservas/{codigo}/pagamento` com `{"metodo": "pix", "resultado_simulado": "recusado"}`. Esperado: `402 PAGAMENTO_RECUSADO`, com a reserva ainda aguardando pagamento. Repita com `{"metodo": "pix"}`: `201`, com o pagamento `pago` e a reserva `confirmada`. Um terceiro envio dá `409 RESERVA_JA_CONFIRMADA`.
15. **Expiração (tarefa 53):** crie outra reserva (passo 13) e não pague. Para não esperar uma hora, suba a API com `RESERVA_PRAZO_PAGAMENTO_MINUTOS=1`, ou vença a reserva no banco: `UPDATE reservas SET expira_em = UTC_TIMESTAMP() WHERE codigo = '<codigo>';`. Em até um minuto (`EXPIRACAO_INTERVALO_SEGUNDOS`), a reserva vira `expirada`, ganha um registro em `cancelamentos` com `cancelado_por_id` nulo e o horário volta para `GET /api/quadras/{quadra_id}/horarios`. Pagar essa reserva dá `409 RESERVA_EXPIRADA`. Para rodar a rotina na hora: `python -m app.scripts.expirar_reservas`.
16. **Cancelamento (tarefa 16):** com uma reserva paga (passo 14), `POST /api/reservas/{codigo}/cancelamento` com `{"motivo": "Vou viajar"}` (o corpo é opcional: só o código basta). Esperado: `201`, reserva `cancelada`, `valor_estorno` igual ao valor pago, um item em `estornos` com status `processado` (tarefa 54; o pagamento passa a `estornado`) e o horário de volta à disponibilidade. Sem `SMTP_HOST`, o aviso ao dono aparece no log da API (`docker compose logs api`). Um código inexistente dá `404`; cancelar de novo dá `409 RESERVA_CANCELADA`. Para ver o CT06, mude no banco a data do horário de uma reserva paga para hoje: o cancelamento dá `422 PRAZO_CANCELAMENTO_EXCEDIDO`.
17. **Editar quadra (tarefa 68):** logado como dono, `PATCH /api/quadras/{quadra_id}` com `{"preco_hora": 95.5, "limite_jogadores": 2}`. Esperado: `200`, só esses campos mudam. Com `{"ativa": false}`, a quadra some de `GET /api/quadras` e, sem login, o detalhe dá `404`; `{"ativa": true}` a devolve. Logado com outro dono: `403 ACESSO_NEGADO`.
18. **E-mails ao cliente (tarefa 69):** crie e pague uma reserva (passos 13 e 14) e veja `docker compose logs api`. Sem `SMTP_HOST`, aparecem dois e-mails para o cliente: "Reserva … recebida", com o código, o prazo para pagar e o link `http://localhost:8080/#/cancelar-reserva?codigo=…`, e "Reserva … confirmada", com a regra de cancelamento. O endereço do link vem de `FRONTEND_URL` e `FRONTEND_ROTA_CANCELAMENTO`.
19. **Consulta das reservas (tarefas 18 e 49):** sem login, `GET /api/reservas/{codigo}` com o código de uma reserva paga (passo 14): `200`, com `pagamentos`, `cancelamento_permitido = true` e `cancelamento_ate` 24 horas antes do horário. Um código inexistente dá `404`. Logado como dono, `GET /api/quadras/minhas/reservas` lista as reservas de todas as quadras dele, com os dados do cliente; `?nome=central&status=confirmada` filtra pelo nome da quadra e pelo status. O administrador recebe `403 ACESSO_NEGADO`.
20. **Usuários (tarefa 19):** logado como **administrador** (crie um pelo script da seção 3), `GET /api/usuarios` lista todos os usuários, com nome, e-mail, papel e status, inclusive os clientes que reservaram. `?nome=ana`, `?email=@muzzi.local`, `?papel=cliente` e `?status=false` filtram a lista. Logado como dono, a resposta é `403 ACESSO_NEGADO`.
21. **Desativação e reativação (tarefas 21 e 55):** logado como administrador, `PATCH /api/usuarios/{id}/status` com `{"status": false}` no id do dono (veja em `GET /api/usuarios`). Esperado: `200`, `status = false` e `data_desativacao` preenchida. Com o token do dono, `GET /api/auth/me` passa a dar `403 USUARIO_INATIVO`, o login também, e as quadras dele somem de `GET /api/quadras`. `{"status": true}` devolve o acesso. Desativar a própria conta dá `422 DESATIVAR_PROPRIA_CONTA`; logado como dono, a rota dá `403 ACESSO_NEGADO`. **Reservas:** antes de desativar o dono, crie uma reserva paga numa quadra dele (passos 13 e 14). Depois da desativação, `reservas_canceladas` vem `1` e `GET /api/reservas/{codigo}` mostra `cancelada`, o motivo em `cancelamento.motivo` e o estorno `processado` de 100%. Desativar um cliente cancela as reservas não pagas dele, e pagar uma delas dá `403 CLIENTE_INATIVO`.
22. **Avaliações (tarefas 24 e 25):** com uma reserva paga (passo 14), sem login, `POST /api/reservas/{codigo}/avaliacao` com `{"nota": 5, "comentario": "Ótima quadra!"}` dá `422 AVALIACAO_NAO_PERMITIDA`, porque o horário ainda não passou (CT20). Leve o horário para o passado no banco: `UPDATE horarios_quadra h JOIN reservas r ON r.horario_id = h.id SET h.data = CURDATE() - INTERVAL 1 DAY WHERE r.codigo = '<codigo>';`. Agora `GET /api/reservas/{codigo}` mostra `status = concluida` e `avaliacao_permitida = true`; sem `SMTP_HOST`, o e-mail "Reserva … concluída: avalie a …", com o link `http://localhost:8080/#/avaliar-reserva?codigo=…`, aparece em `docker compose logs api` (ou a rotina periódica o envia em até um minuto). A avaliação dá `201`, com a `nota_media` da quadra na resposta (CT19). Avaliar de novo dá `409 AVALIACAO_JA_REALIZADA`; `"nota": 6` ou um comentário de 301 caracteres dão `422 VALIDACAO` (CT21). `GET /api/quadras/{quadra_id}/avaliacoes` traz a média, o total, a distribuição das notas e as avaliações, com o autor como "Ana C.".

## Acessar o banco (DBeaver ou outro cliente)

Com o container `db` rodando, crie uma conexão **MySQL** no DBeaver:

| Campo | Valor |
|---|---|
| Host / Porta | `localhost` / `3306` |
| Database | `muzzi_tennis` (o banco dos testes automatizados é `muzzi_tennis_test`) |
| Usuário / Senha | `muzzi` / `muzzi` (ou `root` / `root`, valores do `.env`) |
| Driver properties | `allowPublicKeyRetrieval = true` e `useSSL = false` |

As *driver properties* evitam o erro **"Public Key Retrieval is not allowed"**, comum ao conectar no MySQL 8 sem SSL. Ficam na aba *Driver properties* da conexão.

Pelo terminal, sem cliente gráfico: `docker compose exec db mysql -umuzzi -pmuzzi muzzi_tennis`.

### Recomeçar do zero

```bash
docker compose --profile api down -v    # remove containers E o volume do banco (apaga todos os dados)
rm -rf uploads/                         # fotos enviadas
```
Depois, repita os passos 1 a 3.

## Estrutura

```
app/
  main.py            # cria a aplicação: CORS, handlers de erro, rotas, /uploads
  core/              # config (.env), segurança (JWT, Argon2), erros de domínio
  db/                # Base declarativa, mixins de timestamp, sessão
  models/            # um arquivo por tabela do modelo de dados + enums
  schemas/           # Pydantic: contratos de entrada/saída da API
  services/          # regras de negócio (não conhecem HTTP)
  api/
    deps.py          # sessão do banco, usuário atual, exigir_papel(...)
    router.py        # agrega as rotas sob /api
    routes/          # um módulo por recurso
  scripts/           # utilitários de linha de comando
alembic/versions/    # migrações
tests/
```

Fluxo de uma requisição: **rota** (valida com schema) → **service** (regras, lança `AppError`) → **models/sessão**. As rotas não contêm regra de negócio; os serviços não importam nada do FastAPI.

## Convenções

- **Erros de validação** de entrada saem como `422` com `code = VALIDACAO` e `erros[{campo, mensagem}]` em português (`app/core/exceptions.py`).
- **Erros:** os serviços lançam subclasses de `AppError` (`NaoEncontradoError`, `ConflitoError`, `RegraNegocioError`, `AcessoNegadoError`...). A API responde `{"detail": "...", "code": "CODIGO"}`; o front-end deve se basear em `code` (risco R4).
- **Autorização:** `UsuarioAtual`, `AdminAtual`, `DonoQuadraAtual` ou `Depends(exigir_papel(...))` em `app/api/deps.py`. Usuário inativo perde acesso na hora, mesmo com token válido (CT17).
- **Datas:** tudo em **UTC** no banco (`app.db.base.utcnow`); nas respostas use `DataHora` (sai no horário de Brasília, `FUSO_HORARIO`, com o deslocamento, ex.: `-03:00`) e, para dinheiro, `Dinheiro` (sai como número) — `app/schemas/common.py`.
- **Clientes não fazem login:** são gravados em `usuarios` sem senha a partir dos dados da reserva (decisão D1).
- **Horários de quadra:** `data` e `hora_*` são **locais** (`FUSO_HORARIO`, padrão `America/Sao_Paulo`), sem fuso. Para comparar com "agora", use `app.core.tempo.agora_local()`, nunca `utcnow()`. Já os registros (`criado_em`, `expira_em`) ficam em UTC.
- **Busca por texto:** usa `ILIKE` com curingas escapados. Ignorar acentos depende da collation `utf8mb4_0900_ai_ci` do MySQL: no SQLite dos testes, só maiúsculas são ignoradas (os testes de acento rodam só no MySQL).
- **Erros de banco no MySQL:** violação de `CHECK` chega como `OperationalError` (código 3819), não `IntegrityError`; violação de `UNIQUE`/FK chega como `IntegrityError`.

## Migrações

```bash
alembic revision --autogenerate -m "descricao da mudanca"   # revise o arquivo gerado!
alembic upgrade head
alembic downgrade -1
alembic check            # falha se os models divergirem do banco
```

No MySQL, o `downgrade` autogerado tenta remover índices de FK antes da tabela, o que falha. Remova esses `drop_index` quando a tabela inteira for removida (veja a migração inicial).

## Testes e qualidade

```bash
pytest                   # SQLite em memória
TEST_DATABASE_URL="mysql+pymysql://muzzi:muzzi@localhost:3306/muzzi_tennis_test?charset=utf8mb4" pytest
ruff check . && ruff format .
```

Rode contra o MySQL antes de entregar: o SQLite não reproduz ENUMs, travas nem todos os códigos de erro. O banco `muzzi_tennis_test` precisa existir (`CREATE DATABASE muzzi_tennis_test; GRANT ALL ON muzzi_tennis_test.* TO 'muzzi'@'%';`).
