"""Tarefa 15 — pagamento (simulado) da reserva e atualização do status (CT01, CT03, CT13)."""

import re
from datetime import time, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import select

from app.core.tempo import hoje_local
from app.db.base import utcnow
from app.models import (
    HorarioQuadra,
    Pagamento,
    Reserva,
    StatusHorario,
    StatusPagamento,
    StatusReserva,
)
from app.services import provedor_pagamento

AMANHA = hoje_local() + timedelta(days=1)


@pytest.fixture
def quadra(criar_usuario, nova_quadra):
    return nova_quadra(criar_usuario(email="dono@muzzi.test"), preco_hora=80)


@pytest.fixture
def reservar(client, db, quadra):
    """Cria um horário e uma reserva pela API; devolve o código."""

    def _reservar(inicio=10, email="ana@muzzi.test", preco=None):
        h = HorarioQuadra(
            quadra_id=quadra.id,
            data=AMANHA,
            hora_inicio=time(inicio),
            hora_fim=time(inicio + 1),
            status=StatusHorario.DISPONIVEL,
            preco=preco,
        )
        db.add(h)
        db.commit()
        resp = client.post(
            "/api/reservas",
            json={
                "quadra_id": quadra.id,
                "horario_id": h.id,
                "quantidade_jogadores": 2,
                "nome": "Ana Cliente",
                "email": email,
            },
        )
        assert resp.status_code == 201, resp.text
        return resp.json()["codigo"]

    return _reservar


def _pagar(client, codigo, **campos):
    corpo = {"metodo": "pix"}
    corpo.update(campos)
    return client.post(f"/api/reservas/{codigo}/pagamento", json=corpo)


def _reserva(db, codigo) -> Reserva:
    reserva = db.scalar(select(Reserva).where(Reserva.codigo == codigo))
    db.refresh(reserva)
    return reserva


# --- CT01: pagamento aprovado confirma a reserva ---------------------------------------------


def test_pagamento_aprovado_confirma_a_reserva(client, db, reservar):
    codigo = reservar()
    resp = _pagar(client, codigo, metodo="cartao_credito")
    assert resp.status_code == 201, resp.text
    corpo = resp.json()

    pagamento = corpo["pagamento"]
    assert pagamento["status"] == "pago"
    assert pagamento["metodo"] == "cartao_credito"
    assert pagamento["valor"] == 80.0
    assert re.fullmatch(r"SIM-[0-9A-F]{20}", pagamento["codigo_transacao"])
    assert pagamento["pago_em"].endswith("-03:00")

    assert corpo["reserva"]["codigo"] == codigo
    assert corpo["reserva"]["status"] == "confirmada"
    assert corpo["reserva"]["confirmada_em"].endswith("-03:00")

    reserva = _reserva(db, codigo)
    assert reserva.status == StatusReserva.CONFIRMADA
    assert reserva.horario.status == StatusHorario.RESERVADO  # continua ocupado


def test_valor_pago_e_o_valor_da_reserva(client, reservar):
    codigo = reservar(preco=Decimal("95.50"))
    assert _pagar(client, codigo).json()["pagamento"]["valor"] == 95.5


@pytest.mark.parametrize("metodo", ["pix", "cartao_credito", "cartao_debito"])
def test_aceita_todos_os_metodos(client, reservar, metodo):
    assert _pagar(client, reservar(), metodo=metodo).status_code == 201


def test_codigo_aceita_minusculas_e_espacos(client, reservar):
    codigo = reservar()
    resp = client.post(f"/api/reservas/ {codigo.lower()} /pagamento", json={"metodo": "pix"})
    assert resp.status_code == 201


def test_reserva_confirmada_nao_e_paga_de_novo(client, db, reservar):
    codigo = reservar()
    _pagar(client, codigo)
    resp = _pagar(client, codigo)
    assert resp.status_code == 409
    assert resp.json()["code"] == "RESERVA_JA_CONFIRMADA"
    assert len(_reserva(db, codigo).pagamentos) == 1


# --- CT13: pagamento recusado ----------------------------------------------------------------


def test_pagamento_recusado_nao_confirma(client, db, reservar):
    codigo = reservar()
    resp = _pagar(client, codigo, resultado_simulado="recusado")
    assert resp.status_code == 402
    corpo = resp.json()
    assert corpo["code"] == "PAGAMENTO_RECUSADO"
    assert "não foi aprovado" in corpo["detail"]
    assert corpo["motivo"]
    assert corpo["expira_em"].endswith("-03:00")

    reserva = _reserva(db, codigo)
    assert reserva.status == StatusReserva.AGUARDANDO_PAGAMENTO
    assert reserva.confirmada_em is None
    assert reserva.horario.status == StatusHorario.RESERVADO  # segue ocupado até o prazo
    [pagamento] = reserva.pagamentos
    assert pagamento.status == StatusPagamento.FALHOU
    assert pagamento.pago_em is None
    assert pagamento.codigo_transacao


def test_pode_tentar_de_novo_depois_da_recusa(client, db, reservar):
    codigo = reservar()
    assert _pagar(client, codigo, resultado_simulado="recusado").status_code == 402
    resp = _pagar(client, codigo, metodo="cartao_debito")
    assert resp.status_code == 201
    status = sorted(p.status for p in _reserva(db, codigo).pagamentos)
    assert status == sorted([StatusPagamento.FALHOU, StatusPagamento.PAGO])


# --- CT03: prazo vencido ---------------------------------------------------------------------


def test_prazo_vencido_expira_a_reserva_e_libera_o_horario(client, db, reservar, quadra):
    codigo = reservar()
    reserva = _reserva(db, codigo)
    reserva.expira_em = utcnow() - timedelta(seconds=1)
    db.commit()

    resp = _pagar(client, codigo)
    assert resp.status_code == 409
    assert resp.json()["code"] == "RESERVA_EXPIRADA"

    reserva = _reserva(db, codigo)
    assert reserva.status == StatusReserva.EXPIRADA
    assert reserva.horario.status == StatusHorario.DISPONIVEL
    assert reserva.pagamentos == []  # nada foi cobrado
    disponiveis = client.get(f"/api/quadras/{quadra.id}/horarios").json()
    assert [h["id"] for h in disponiveis] == [reserva.horario_id]


def test_horario_liberado_pode_ser_reservado_por_outro(client, db, reservar, quadra):
    codigo = reservar()
    reserva = _reserva(db, codigo)
    reserva.expira_em = utcnow() - timedelta(seconds=1)
    db.commit()
    _pagar(client, codigo)

    resp = client.post(
        "/api/reservas",
        json={
            "quadra_id": quadra.id,
            "horario_id": reserva.horario_id,
            "quantidade_jogadores": 2,
            "nome": "Bruno Cliente",
            "email": "bruno@muzzi.test",
        },
    )
    assert resp.status_code == 201


@pytest.mark.parametrize(
    ("status", "code"),
    [
        (StatusReserva.EXPIRADA, "RESERVA_EXPIRADA"),
        (StatusReserva.CANCELADA, "RESERVA_CANCELADA"),
        (StatusReserva.CONCLUIDA, "RESERVA_CONCLUIDA"),
    ],
)
def test_reserva_que_nao_aguarda_pagamento_da_409(client, db, reservar, status, code):
    codigo = reservar()
    reserva = _reserva(db, codigo)
    reserva.status = status
    db.commit()
    resp = _pagar(client, codigo)
    assert resp.status_code == 409
    assert resp.json()["code"] == code


# --- Erros de entrada ------------------------------------------------------------------------


def test_codigo_inexistente_da_404(client):
    resp = _pagar(client, "MZ-NAOEXIST")
    assert resp.status_code == 404
    assert resp.json()["code"] == "RESERVA_NAO_ENCONTRADA"


@pytest.mark.parametrize(
    ("corpo", "campo"),
    [
        ({}, "metodo"),
        ({"metodo": "boleto"}, "metodo"),
        ({"metodo": "pix", "resultado_simulado": "talvez"}, "resultado_simulado"),
        ({"metodo": "pix", "numero_cartao": "4111111111111111"}, "numero_cartao"),
    ],
)
def test_validacoes_do_corpo(client, reservar, corpo, campo):
    resp = client.post(f"/api/reservas/{reservar()}/pagamento", json=corpo)
    assert resp.status_code == 422
    assert campo in {e["campo"] for e in resp.json()["erros"]}


def test_pagamento_nao_exige_login(client, reservar):
    """Rota pública: o cliente não tem conta; o código da reserva identifica o pagamento."""
    assert _pagar(client, reservar()).status_code == 201


def test_provedor_padrao_e_o_simulado():
    assert isinstance(provedor_pagamento.obter_provedor(), provedor_pagamento.ProvedorSimulado)


def test_nao_grava_pagamento_quando_a_reserva_nao_aguarda(client, db, reservar):
    codigo = reservar()
    _reserva(db, codigo).status = StatusReserva.CANCELADA
    db.commit()
    _pagar(client, codigo)
    assert db.scalar(select(Pagamento)) is None
