"""Tarefas 24 e 25 — avaliação da quadra pelo cliente (HU06, CT19, CT20, CT21), conclusão da
reserva ao fim do horário e consulta das avaliações com a nota média."""

from datetime import datetime, time, timedelta

import pytest
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core import agendador
from app.core.config import settings
from app.core.tempo import hoje_local
from app.db.base import utcnow
from app.models import (
    Avaliacao,
    HorarioQuadra,
    PapelUsuario,
    Reserva,
    StatusHorario,
    StatusReserva,
)
from app.schemas.avaliacao import nome_do_autor
from app.services import notificacao, reserva_service

DAQUI_3_DIAS = hoje_local() + timedelta(days=3)
ONTEM = hoje_local() - timedelta(days=1)


@pytest.fixture
def dono(criar_usuario):
    return criar_usuario(email="dono@muzzi.test", nome="Dono Quadra")


@pytest.fixture
def quadra(dono, nova_quadra):
    return nova_quadra(dono, preco_hora=80)


@pytest.fixture
def reservar(client, db):
    """Reserva um horário daqui a 3 dias; ``pagar`` confirma e ``usada`` leva o horário para
    ontem, como se o cliente já tivesse jogado."""

    def _reservar(
        quadra,
        *,
        email="ana@muzzi.test",
        nome="Ana Cliente",
        inicio=10,
        pagar=True,
        usada=True,
    ):
        h = HorarioQuadra(
            quadra_id=quadra.id,
            data=DAQUI_3_DIAS,
            hora_inicio=time(inicio),
            hora_fim=time(inicio + 1),
            status=StatusHorario.DISPONIVEL,
        )
        db.add(h)
        db.commit()
        resp = client.post(
            "/api/reservas",
            json={
                "quadra_id": quadra.id,
                "horario_id": h.id,
                "quantidade_jogadores": 2,
                "nome": nome,
                "email": email,
            },
        )
        assert resp.status_code == 201, resp.text
        codigo = resp.json()["codigo"]
        if pagar:
            pago = client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "pix"})
            assert pago.status_code == 201, pago.text
        if usada:
            h.data = ONTEM
            db.commit()
        return db.scalar(select(Reserva).where(Reserva.codigo == codigo))

    return _reservar


def _avaliar(client, codigo, nota=5, comentario="Ótima quadra!", **extra):
    corpo = {"nota": nota, "comentario": comentario, **extra}
    return client.post(f"/api/reservas/{codigo}/avaliacao", json=corpo)


def _total_avaliacoes(db):
    return db.scalar(select(func.count()).select_from(Avaliacao))


# --- Criação da avaliação (tarefa 24, CT19) --------------------------------------------------


def test_avalia_a_reserva_concluida(client, db, quadra, reservar):
    reserva = reservar(quadra, nome="Ana Maria Cliente")
    resp = _avaliar(client, reserva.codigo, nota=4, comentario="  Piso bom, rede nova.  ")
    assert resp.status_code == 201, resp.text
    corpo = resp.json()

    avaliacao = corpo["avaliacao"]
    assert set(avaliacao) == {"id", "nota", "comentario", "autor", "data_reserva", "criado_em"}
    assert (avaliacao["nota"], avaliacao["comentario"]) == (4, "Piso bom, rede nova.")
    assert avaliacao["autor"] == "Ana C."
    assert avaliacao["data_reserva"] == ONTEM.isoformat()
    assert avaliacao["criado_em"].endswith("-03:00")
    assert corpo["quadra"] == {
        "id": quadra.id,
        "nome": quadra.nome,
        "nota_media": 4.0,
        "total_avaliacoes": 1,
        "distribuicao": {"1": 0, "2": 0, "3": 0, "4": 1, "5": 0},
    }

    registro = db.scalar(select(Avaliacao))
    assert (registro.reserva_id, registro.quadra_id, registro.cliente_id) == (
        reserva.id,
        quadra.id,
        reserva.cliente_id,
    )
    db.refresh(reserva)
    assert reserva.status == StatusReserva.CONCLUIDA
    assert reserva.concluida_em is not None


def test_codigo_sem_diferenciar_maiusculas(client, quadra, reservar):
    reserva = reservar(quadra)
    assert _avaliar(client, f" {reserva.codigo.lower()} ").status_code == 201


@pytest.mark.parametrize("comentario", [None, "", "   "])
def test_comentario_e_opcional(client, quadra, reservar, comentario):
    resp = _avaliar(client, reservar(quadra).codigo, comentario=comentario)
    assert resp.status_code == 201, resp.text
    assert resp.json()["avaliacao"]["comentario"] is None


def test_sem_o_campo_comentario(client, quadra, reservar):
    resp = client.post(f"/api/reservas/{reservar(quadra).codigo}/avaliacao", json={"nota": 3})
    assert resp.status_code == 201
    assert resp.json()["avaliacao"]["comentario"] is None


def test_comentario_com_300_caracteres(client, quadra, reservar):
    resp = _avaliar(client, reservar(quadra).codigo, comentario="a" * 300)
    assert resp.status_code == 201
    assert len(resp.json()["avaliacao"]["comentario"]) == 300


def test_comentario_acima_de_300_caracteres_da_422(client, db, quadra, reservar):
    """CT21: o limite é de 300 caracteres (espaços nas pontas não contam)."""
    resp = _avaliar(client, reservar(quadra).codigo, comentario="a" * 301)
    assert resp.status_code == 422
    assert resp.json()["code"] == "VALIDACAO"
    assert "comentario" in {e["campo"] for e in resp.json()["erros"]}
    assert _total_avaliacoes(db) == 0


@pytest.mark.parametrize("nota", [0, 6, -1, 4.5, "4", True, None])
def test_nota_precisa_ser_inteiro_de_1_a_5(client, db, quadra, reservar, nota):
    resp = _avaliar(client, reservar(quadra).codigo, nota=nota)
    assert resp.status_code == 422
    assert "nota" in {e["campo"] for e in resp.json()["erros"]}
    assert _total_avaliacoes(db) == 0


def test_nota_obrigatoria_e_campos_extras(client, quadra, reservar):
    codigo = reservar(quadra).codigo
    resp = client.post(f"/api/reservas/{codigo}/avaliacao", json={"comentario": "x"})
    assert "nota" in {e["campo"] for e in resp.json()["erros"]}
    resp = _avaliar(client, codigo, quadra_id=1)
    assert resp.status_code == 422
    assert "quadra_id" in {e["campo"] for e in resp.json()["erros"]}


@pytest.mark.parametrize("nota", [1, 2, 3, 4, 5])
def test_todas_as_notas_validas(client, quadra, reservar, nota):
    resp = _avaliar(client, reservar(quadra).codigo, nota=nota)
    assert resp.status_code == 201
    assert resp.json()["avaliacao"]["nota"] == nota


# --- Só quem usou a quadra avalia (CT20) -----------------------------------------------------


def _nao_permitida(resp, status_reserva):
    assert resp.status_code == 422, resp.text
    corpo = resp.json()
    assert corpo["code"] == "AVALIACAO_NAO_PERMITIDA"
    assert corpo["detail"].startswith("Só quem utilizou a quadra pode avaliar")
    assert corpo["status_reserva"] == status_reserva


def test_reserva_nao_paga_nao_pode_ser_avaliada(client, db, quadra, reservar):
    reserva = reservar(quadra, pagar=False, usada=False)
    _nao_permitida(_avaliar(client, reserva.codigo), "aguardando_pagamento")
    assert _total_avaliacoes(db) == 0


def test_reserva_paga_antes_do_horario_nao_pode_ser_avaliada(client, db, quadra, reservar):
    reserva = reservar(quadra, usada=False)
    _nao_permitida(_avaliar(client, reserva.codigo), "confirmada")
    db.refresh(reserva)
    assert reserva.status == StatusReserva.CONFIRMADA


def test_durante_o_horario_ainda_nao_pode_avaliar(client, db, quadra, reservar, monkeypatch):
    reserva = reservar(quadra, inicio=10, usada=False)
    reserva.horario.data = hoje_local()
    db.commit()
    hoje = hoje_local()

    monkeypatch.setattr(
        reserva_service, "agora_local", lambda: datetime.combine(hoje, time(10, 59))
    )
    _nao_permitida(_avaliar(client, reserva.codigo), "confirmada")

    # No minuto em que o horário termina, a reserva é concluída e pode ser avaliada.
    monkeypatch.setattr(reserva_service, "agora_local", lambda: datetime.combine(hoje, time(11)))
    assert _avaliar(client, reserva.codigo).status_code == 201


def test_reserva_cancelada_nao_pode_ser_avaliada(client, db, quadra, reservar):
    reserva = reservar(quadra, usada=False)
    assert client.post(f"/api/reservas/{reserva.codigo}/cancelamento").status_code == 201
    _nao_permitida(_avaliar(client, reserva.codigo), "cancelada")


def test_reserva_expirada_nao_pode_ser_avaliada(client, db, quadra, reservar):
    reserva = reservar(quadra, pagar=False, usada=False)
    reserva.expira_em = utcnow() - timedelta(minutes=1)
    db.commit()
    _nao_permitida(_avaliar(client, reserva.codigo), "expirada")


def test_cada_reserva_e_avaliada_uma_vez(client, db, quadra, reservar):
    codigo = reservar(quadra).codigo
    assert _avaliar(client, codigo, nota=5).status_code == 201
    resp = _avaliar(client, codigo, nota=1)
    assert resp.status_code == 409
    assert resp.json()["code"] == "AVALIACAO_JA_REALIZADA"
    assert db.scalar(select(Avaliacao.nota)) == 5


def test_reserva_inexistente_da_404(client):
    resp = _avaliar(client, "MZ-NAOEXISTE")
    assert resp.status_code == 404
    assert resp.json()["code"] == "RESERVA_NAO_ENCONTRADA"


def test_cliente_desativado_nao_avalia(client, db, quadra, reservar):
    reserva = reservar(quadra)
    reserva.cliente.status = False
    db.commit()
    resp = _avaliar(client, reserva.codigo)
    assert resp.status_code == 403
    assert resp.json()["code"] == "CLIENTE_INATIVO"
    assert _total_avaliacoes(db) == 0


# --- Conclusão da reserva ao fim do horário --------------------------------------------------


def test_rotina_conclui_as_reservas_encerradas(db, quadra, reservar):
    encerrada = reservar(quadra, email="a@muzzi.test", inicio=8)
    futura = reservar(quadra, email="b@muzzi.test", inicio=9, usada=False)
    pendente = reservar(quadra, email="c@muzzi.test", inicio=10, pagar=False, usada=False)

    assert reserva_service.concluir_reservas_encerradas(db) == [encerrada]
    for reserva in (encerrada, futura, pendente):
        db.refresh(reserva)
    assert encerrada.status == StatusReserva.CONCLUIDA
    assert encerrada.concluida_em is not None
    assert futura.status == StatusReserva.CONFIRMADA
    assert pendente.status == StatusReserva.AGUARDANDO_PAGAMENTO

    assert reserva_service.concluir_reservas_encerradas(db) == []  # nada mais a concluir


def test_rotina_nao_conclui_o_horario_de_hoje_em_andamento(db, quadra, reservar, monkeypatch):
    reserva = reservar(quadra, inicio=10, usada=False)
    reserva.horario.data = hoje_local()
    db.commit()
    hoje = hoje_local()
    monkeypatch.setattr(
        reserva_service, "agora_local", lambda: datetime.combine(hoje, time(10, 30))
    )
    assert reserva_service.concluir_reservas_encerradas(db) == []
    monkeypatch.setattr(reserva_service, "agora_local", lambda: datetime.combine(hoje, time(11)))
    assert reserva_service.concluir_reservas_encerradas(db) == [reserva]


def test_rotina_periodica_conclui(db, quadra, reservar, monkeypatch):
    reserva = reservar(quadra)
    monkeypatch.setattr(
        agendador,
        "SessionLocal",
        lambda: Session(bind=db.connection(), join_transaction_mode="create_savepoint"),
    )
    agendador.executar_expiracao()
    db.refresh(reserva)
    assert reserva.status == StatusReserva.CONCLUIDA


def test_consulta_mostra_a_reserva_concluida_e_a_avaliacao(client, quadra, reservar):
    codigo = reservar(quadra).codigo
    corpo = client.get(f"/api/reservas/{codigo}").json()
    assert corpo["status"] == "concluida"
    assert (corpo["avaliacao"], corpo["avaliacao_permitida"]) == (None, True)
    assert corpo["cancelamento_permitido"] is False

    _avaliar(client, codigo, nota=5, comentario="Excelente")
    corpo = client.get(f"/api/reservas/{codigo}").json()
    assert corpo["avaliacao_permitida"] is False
    assert (corpo["avaliacao"]["nota"], corpo["avaliacao"]["comentario"]) == (5, "Excelente")


def test_consulta_de_reserva_futura_nao_permite_avaliar(client, quadra, reservar):
    corpo = client.get(f"/api/reservas/{reservar(quadra, usada=False).codigo}").json()
    assert corpo["status"] == "confirmada"
    assert (corpo["avaliacao"], corpo["avaliacao_permitida"]) == (None, False)


def test_reserva_concluida_nao_e_cancelada_nem_paga(client, quadra, reservar):
    codigo = reservar(quadra).codigo
    client.get(f"/api/reservas/{codigo}")  # conclui
    resp = client.post(f"/api/reservas/{codigo}/cancelamento")
    assert (resp.status_code, resp.json()["code"]) == (409, "RESERVA_CONCLUIDA")
    resp = client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "pix"})
    assert (resp.status_code, resp.json()["code"]) == (409, "RESERVA_CONCLUIDA")


# --- Consulta das avaliações e nota média (tarefa 25) ----------------------------------------


def _listar(client, quadra_id, headers=None, **params):
    return client.get(f"/api/quadras/{quadra_id}/avaliacoes", params=params, headers=headers)


def _avaliar_varias(client, quadra, reservar, notas):
    for i, nota in enumerate(notas):
        reserva = reservar(quadra, email=f"cliente{i}@muzzi.test", inicio=8 + i)
        assert (
            _avaliar(client, reserva.codigo, nota=nota, comentario=f"nota {nota}").status_code
            == 201
        )


def test_quadra_sem_avaliacoes(client, quadra):
    resp = _listar(client, quadra.id)
    assert resp.status_code == 200
    corpo = resp.json()
    assert corpo["quadra_id"] == quadra.id
    assert (corpo["nota_media"], corpo["total_avaliacoes"]) == (None, 0)
    assert corpo["distribuicao"] == {"1": 0, "2": 0, "3": 0, "4": 0, "5": 0}
    assert corpo["avaliacoes"] == {
        "itens": [],
        "total": 0,
        "pagina": 1,
        "por_pagina": 20,
        "total_paginas": 0,
    }


def test_media_distribuicao_e_ordem(client, quadra, reservar):
    _avaliar_varias(client, quadra, reservar, [5, 4, 4, 4])
    corpo = _listar(client, quadra.id).json()
    assert corpo["nota_media"] == 4.3  # 4,25 arredondado para cima
    assert corpo["total_avaliacoes"] == 4
    assert corpo["distribuicao"] == {"1": 0, "2": 0, "3": 0, "4": 3, "5": 1}
    itens = corpo["avaliacoes"]["itens"]
    # Das mais recentes para as mais antigas.
    assert [i["comentario"] for i in itens] == ["nota 4", "nota 4", "nota 4", "nota 5"]
    assert itens[0]["id"] > itens[-1]["id"]


def test_media_e_atualizada_a_cada_avaliacao(client, quadra, reservar):
    primeira = reservar(quadra, email="a@muzzi.test", inicio=8)
    segunda = reservar(quadra, email="b@muzzi.test", inicio=9)
    assert _avaliar(client, primeira.codigo, nota=5).json()["quadra"]["nota_media"] == 5.0
    assert _avaliar(client, segunda.codigo, nota=2).json()["quadra"]["nota_media"] == 3.5
    assert _listar(client, quadra.id).json()["nota_media"] == 3.5


def test_nao_expoe_dados_do_cliente(client, quadra, reservar):
    _avaliar(client, reservar(quadra, nome="Ana Maria Cliente").codigo)
    [item] = _listar(client, quadra.id).json()["avaliacoes"]["itens"]
    assert item["autor"] == "Ana C."
    assert "ana@muzzi.test" not in str(item)
    assert "Cliente" not in str(item)


def test_paginacao(client, quadra, reservar):
    _avaliar_varias(client, quadra, reservar, [1, 2, 3, 4, 5])
    corpo = _listar(client, quadra.id, pagina=2, por_pagina=2).json()
    assert [i["nota"] for i in corpo["avaliacoes"]["itens"]] == [3, 2]
    assert (corpo["avaliacoes"]["total"], corpo["avaliacoes"]["total_paginas"]) == (5, 3)
    assert corpo["nota_media"] == 3.0  # o resumo considera todas, não só a página


def test_so_as_avaliacoes_da_quadra(client, dono, quadra, nova_quadra, reservar):
    outra = nova_quadra(dono, nome="Quadra Norte")
    _avaliar(client, reservar(quadra, email="a@muzzi.test").codigo, nota=5)
    _avaliar(client, reservar(outra, email="b@muzzi.test").codigo, nota=1)
    assert _listar(client, quadra.id).json()["nota_media"] == 5.0
    assert _listar(client, outra.id).json()["nota_media"] == 1.0


def test_quadra_inativa_so_para_o_dono_e_o_administrador(client, db, quadra, reservar, login):
    _avaliar(client, reservar(quadra).codigo)
    quadra.ativa = False
    db.commit()

    resp = _listar(client, quadra.id)
    assert (resp.status_code, resp.json()["code"]) == (404, "QUADRA_NAO_ENCONTRADA")
    _, headers_admin = login(email="admin@muzzi.test", papel=PapelUsuario.ADMINISTRADOR)
    assert _listar(client, quadra.id, headers=headers_admin).json()["total_avaliacoes"] == 1


def test_quadra_inexistente_da_404(client):
    resp = _listar(client, 999999)
    assert (resp.status_code, resp.json()["code"]) == (404, "QUADRA_NAO_ENCONTRADA")


@pytest.mark.parametrize("params", [{"pagina": 0}, {"por_pagina": 101}])
def test_parametros_invalidos(client, quadra, params):
    resp = _listar(client, quadra.id, **params)
    assert (resp.status_code, resp.json()["code"]) == (422, "VALIDACAO")


@pytest.mark.parametrize(
    ("nome", "autor"),
    [
        ("Ana Cliente", "Ana C."),
        ("Ana Maria da silva", "Ana S."),
        ("Ana", "Ana"),
        ("  Bruno   Lima ", "Bruno L."),
    ],
)
def test_nome_do_autor(nome, autor):
    assert nome_do_autor(nome) == autor


# --- E-mail pedindo a avaliação (tarefa 24) --------------------------------------------------


@pytest.fixture
def emails(monkeypatch):
    enviados: list[notificacao.MensagemEmail] = []
    monkeypatch.setattr(notificacao, "enviar_email", enviados.append)
    return enviados


@pytest.fixture
def rotina(db, monkeypatch):
    """Executa a rotina periódica na sessão do teste."""
    monkeypatch.setattr(
        agendador,
        "SessionLocal",
        lambda: Session(bind=db.connection(), join_transaction_mode="create_savepoint"),
    )
    return agendador.executar_expiracao


def _pedidos(emails):
    return [m for m in emails if "concluída: avalie" in m.assunto]


def test_rotina_envia_o_pedido_de_avaliacao(quadra, reservar, emails, rotina):
    reserva = reservar(quadra, nome="Ana Cliente")
    emails.clear()  # os e-mails da criação e do pagamento
    rotina()

    [mensagem] = emails
    assert mensagem.para == "ana@muzzi.test"
    assert mensagem.assunto == f"Reserva {reserva.codigo} concluída: avalie a Quadra Central"
    corpo = mensagem.corpo
    assert corpo.startswith("Olá, Ana Cliente.")
    assert f"Código da reserva: {reserva.codigo}" in corpo
    assert "Quadra: Quadra Central" in corpo
    assert f"Data e horário: {ONTEM:%d/%m/%Y}, das 10:00 às 11:00" in corpo
    assert "Situação: concluída" in corpo
    assert notificacao.link_de_avaliacao(reserva.codigo) in corpo
    assert "de 1 a 5 estrelas" in corpo and "até 300 caracteres" in corpo
    assert corpo.rstrip().endswith("Muzzi Tennis")

    rotina()  # a reserva já está concluída: o pedido não se repete
    assert len(emails) == 1


def test_consulta_que_conclui_envia_o_pedido(client, quadra, reservar, emails, rotina):
    codigo = reservar(quadra).codigo
    emails.clear()
    client.get(f"/api/reservas/{codigo}")
    assert len(_pedidos(emails)) == 1

    client.get(f"/api/reservas/{codigo}")  # já concluída: não envia de novo
    rotina()
    assert len(_pedidos(emails)) == 1


def test_sem_pedido_para_reserva_nao_concluida(client, quadra, reservar, emails, rotina):
    futura = reservar(quadra, email="a@muzzi.test", inicio=8, usada=False)
    pendente = reservar(quadra, email="b@muzzi.test", inicio=9, pagar=False)
    emails.clear()
    rotina()
    client.get(f"/api/reservas/{futura.codigo}")
    client.get(f"/api/reservas/{pendente.codigo}")
    assert _pedidos(emails) == []


def test_sem_pedido_para_cliente_desativado(db, quadra, reservar, emails, rotina):
    reserva = reservar(quadra)
    reserva.cliente.status = False
    db.commit()
    emails.clear()
    rotina()
    db.refresh(reserva)
    assert reserva.status == StatusReserva.CONCLUIDA
    assert emails == []


def test_avaliar_antes_da_rotina_nao_gera_pedido(client, quadra, reservar, emails, rotina):
    """Quem avalia direto pelo link já concluiu a reserva na avaliação: nada a pedir depois."""
    codigo = reservar(quadra).codigo
    emails.clear()
    assert _avaliar(client, codigo).status_code == 201
    rotina()
    assert emails == []


def test_link_de_avaliacao_usa_o_endereco_configurado(monkeypatch):
    monkeypatch.setattr(settings, "frontend_url", "https://muzzi.example/")
    monkeypatch.setattr(settings, "frontend_rota_avaliacao", "/avaliar")
    assert (
        notificacao.link_de_avaliacao("MZ-ABC12345")
        == "https://muzzi.example/avaliar?codigo=MZ-ABC12345"
    )


def test_link_de_avaliacao_leva_a_avaliacao(client, quadra, reservar, emails, rotina):
    reserva = reservar(quadra)
    rotina()
    [pedido] = _pedidos(emails)
    link = next(linha for linha in pedido.corpo.splitlines() if "codigo=" in linha)
    assert "ana@muzzi.test" not in link
    resp = _avaliar(client, link.split("codigo=")[1])
    assert resp.status_code == 201
    assert resp.json()["avaliacao"]["nota"] == 5
    assert reserva.codigo in link
