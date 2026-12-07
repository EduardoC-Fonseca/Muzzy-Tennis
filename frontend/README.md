# Muzzi Tennis — Front-end (Flutter Web)

## Como rodar

```powershell
cd frontend
flutter pub get
flutter run -d chrome --web-port 8080
```

O app chama a API por caminhos relativos (`/api/...`). No `docker-compose.yml` da raiz, o nginx do front repassa `/api/` para o backend, então a integração completa se testa com `docker compose up -d --build` (na raiz) em <http://localhost:8080>. No `flutter run`, as telas abrem, mas as chamadas à API não chegam ao backend.

### Sem o backend: dados de exemplo

Para ver as telas de quadras (listagem, detalhes, horários e avaliações) sem o Docker:

```powershell
flutter run -d chrome --web-port 8080 --dart-define=DADOS_EXEMPLO=true
```

Os dados ficam em `lib/services/dados_exemplo_quadras.dart` e seguem o formato do contrato da API ([`docs/integracao_frontend.md`](../docs/integracao_frontend.md)). Sem a opção, o app usa sempre a API.

## Telas de quadras

| Rota | Tela | Tarefas |
|---|---|---|
| `/quadras` | Listagem com filtros de cidade, piso e cobertura e paginação | 45, 56 |
| `/quadra?id=` | Detalhes, horários livres por semana e avaliações | 45, 56, 40 |

## Easter egg: Muzzi Open

Clique **5 vezes seguidas no logo** da barra de navegação (em até 3 segundos), ou abra `/#/muzzi-open`. Escolha um dos seis personagens da equipe e jogue uma partida de tênis contra o computador:

- mova-se com **← →** (ou **A** e **D**) ou com os botões na tela; a raquetada sai sozinha quando a bola chega perto;
- pontuação de tênis (15, 30, 40, iguais e vantagem), melhor de 3 games;
- cada personagem tem velocidade e força próprias (`lib/models/personagem_muzzi.dart`).

Os personagens ficam em `lib/assets/personagem_*.svg`.

## Avaliação da quadra

Rota `/#/avaliar-reserva?codigo=MZ-...`, a mesma do link que o backend envia por e-mail quando a reserva é concluída (contrato 6.20.1). Também abre pelo botão **Avaliar quadra** na consulta de reserva da página inicial. O cliente escolhe de 1 a 5 estrelas e pode deixar um comentário de até 300 caracteres. A avaliação só é liberada para reserva concluída e não pode ser editada.

Com `--dart-define=DADOS_EXEMPLO=true`, dá para testar com estes códigos:

| Código | Situação |
|---|---|
| `MZ-AVALIAR1` | Concluída, ainda sem avaliação: mostra o formulário |
| `MZ-AVALIADO` | Já avaliada: mostra a avaliação feita |
| `MZ-FUTURA01` | Confirmada, com horário ainda por vir: avaliação bloqueada |

Depois de avaliar a `MZ-AVALIAR1`, a nova avaliação aparece na página da **Arena Monlevade Tênis**.

As fotos das quadras de exemplo são do [Pexels](https://www.pexels.com/license/) (uso livre) e carregam direto do site deles.

## Reserva e pagamento

Na página da quadra, escolha um horário livre e clique em **Reservar**. A tela `/reservar` tem três etapas:

1. **Seus dados:** jogadores (até o limite da quadra), nome, e-mail, telefone e observações opcionais. A reserva é criada com `POST /reservas` e segura o horário por 60 minutos.
2. **Pagamento:** mostra o código da reserva e a contagem regressiva do prazo. O pagamento é simulado (Pix, crédito ou débito), e a opção **Simular pagamento recusado** demonstra o CT13.
3. **Confirmada:** código, valor pago e até quando dá para cancelar com reembolso.

Com `DADOS_EXEMPLO=true`, a reserva e o pagamento funcionam sem o backend: o horário reservado some da página da quadra, e o código criado pode ser consultado na página inicial enquanto o app estiver aberto.

## Cadastro de quadra (área do dono)

Rota `/cadastro-quadras`, aberta pelo botão **Anunciar quadra** da barra ou por **Nova quadra** em "Minhas quadras". Só dono de quadra logado acessa. O formulário segue as regras do `POST /quadras` (contrato 6.5):

- erro em cada campo inválido, inclusive os devolvidos pela API (CT08);
- descrição com contador, que para de aceitar texto em 500 caracteres (CT10);
- CEP com máscara, UF em lista e preço com vírgula ou ponto (até 2 casas);
- fotos escolhidas no próprio formulário (JPEG, PNG ou WebP, até 5 MB, no máximo 10), com o motivo de cada foto recusada (CT09). A quadra é criada primeiro, e as fotos vão em seguida.

Com `DADOS_EXEMPLO=true`, a tela abre sem login e a quadra cadastrada aparece na busca enquanto o app estiver aberto.

## Horários e reservas do dono

**Horários** (`/horarios-quadra?id=`, botão **Horários** em cada quadra de "Minhas quadras"): a semana dia a dia, com cada horário marcado como livre, reservado ou bloqueado.

- **Gerar horários:** período de até 92 dias, dias da semana, abertura, fechamento e preço opcional (`POST /quadras/{id}/horarios`). Os horários que já existiam, se sobrepunham ou já passaram são listados no resultado.
- **Em cada horário livre ou bloqueado:** bloquear ou desbloquear, alterar o preço (vazio volta ao preço da quadra) e remover. Horários reservados e passados ficam travados (CT12). Se a remoção for recusada porque o horário já teve reservas, a tela oferece bloquear.

**Reservas** (`/reservas-do-dono`, item **Reservas** da barra): as reservas de todas as quadras do dono, com o nome, o e-mail e o telefone do cliente (CT11). Tem busca pelo nome da quadra, filtro de situação, período (próximas, já passaram ou todas) e paginação. Clicar numa reserva abre os detalhes.

Com `DADOS_EXEMPLO=true`, as duas telas abrem sem login (ex.: `/#/horarios-quadra?id=1` e `/#/reservas-do-dono`). As quadras de exemplo começam com 3 semanas de horários, e as reservas feitas no formulário aparecem na lista do dono.
