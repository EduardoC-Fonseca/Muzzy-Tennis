"""Tarefa 54 — estorno do valor pago conforme as regras de cancelamento (HU02, CT05)."""

import re
from datetime import time, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core import agendador
from app.core.config import settings
from app.core.tempo import hoje_local
from app.models import (
    Estorno,
    HorarioQuadra,
    Reserva,
    StatusEstorno,
    StatusHorario,
    StatusPagamento,
)
from app.services import estorno_service, notificacao, provedor_pagamento
from app.services.provedor_pagamento import ResultadoPagamento

DAQUI_3_DIAS = hoje_local() + timedelta(days=3)
EMAIL = "ana@muzzi.test"


@pytest.fixture
def quadra(criar_usuario, nova_quadra):
    return nova_quadra(criar_usuario(email="dono@muzzi.test"), preco_hora=80)


@pytest.fixture(autouse=True)
def emails(monkeypatch):
    """Só os e-mails ao dono (os do cliente são da tarefa 69)."""
    enviados = []
    monkeypatch.setattr(
        notificacao,
        "enviar_email",
        lambda m: enviados.append(m) if m.para == "dono@muzzi.test" else None,
    )
    return enviados


@pytest.fixture
def reservar(client, db, quadra):
    def _reservar(inicio=10, pagar=True, preco=None):
        h = HorarioQuadra(
            quadra_id=quadra.id,
            data=DAQUI_3_DIAS,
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
                "email": EMAIL,
            },
        )
        assert resp.status_code == 201, resp.text
        codigo = resp.json()["codigo"]
        if pagar:
            pago = client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "pix"})
            assert pago.status_code == 201, pago.text
        return db.scalar(select(Reserva).where(Reserva.codigo == codigo))

    return _reservar


def _cancelar(client, codigo):
    resp = client.post(f"/api/reservas/{codigo}/cancelamento", json={"email": EMAIL})
    assert resp.status_code == 201, resp.text
    return resp.json()


def _pagamento(db, reserva):
    db.refresh(reserva)
    [pagamento] = [p for p in reserva.pagamentos if p.status != StatusPagamento.FALHOU]
    db.refresh(pagamento)
    return pagamento


class _ProvedorFalso(provedor_pagamento.ProvedorSimulado):
    def __init__(self, *, aprovar=True, erro=False):
        self.aprovar, self.erro = aprovar, erro
        self.estornos: list[tuple[str, Decimal]] = []

    def estornar(self, *, transacao_original, valor):
        self.estornos.append((transacao_original, valor))
        if self.erro:
            raise ConnectionError("provedor fora do ar")
        if not self.aprovar:
            return ResultadoPagamento(False, "SIM-RECUSADO", "Conta encerrada")
        return ResultadoPagamento(True, "SIM-ESTORNO")


@pytest.fixture
def provedor(monkeypatch):
    """Substitui o provedor só no estorno (o pagamento continua com o simulado)."""

    def _usar(**kwargs):
        falso = _ProvedorFalso(**kwargs)
        monkeypatch.setattr(estorno_service, "obter_provedor", lambda: falso)
        return falso

    return _usar


# --- Estorno aprovado (CT05) -----------------------------------------------------------------


def test_cancelamento_no_prazo_estorna_o_valor_pago(client, db, reservar):
    reserva = reservar()
    corpo = _cancelar(client, reserva.codigo)["cancelamento"]

    assert corpo["valor_estorno"] == 80.0
    [estorno] = corpo["estornos"]
    assert estorno["valor"] == 80.0
    assert estorno["status"] == "processado"
    assert re.fullmatch(r"SIM-[0-9A-F]{20}", estorno["codigo_transacao"])
    assert estorno["solicitado_em"].endswith("-03:00")
    assert estorno["processado_em"].endswith("-03:00")

    pagamento = _pagamento(db, reserva)
    assert pagamento.status == StatusPagamento.ESTORNADO
    [registro] = pagamento.estornos
    assert registro.cancelamento_id == reserva.cancelamento.id
    assert registro.valor == Decimal("80.00")


def test_estorno_usa_a_transacao_do_pagamento(client, db, reservar, provedor):
    falso = provedor()
    reserva = reservar(preco=Decimal("95.50"))
    transacao = _pagamento(db, reserva).codigo_transacao
    _cancelar(client, reserva.codigo)
    assert falso.estornos == [(transacao, Decimal("95.50"))]


def test_estorno_parcial_conforme_o_percentual(client, db, reservar, monkeypatch):
    monkeypatch.setattr(settings, "estorno_percentual_dentro_prazo", 50)
    reserva = reservar()
    corpo = _cancelar(client, reserva.codigo)["cancelamento"]
    assert corpo["valor_estorno"] == 40.0
    assert [e["valor"] for e in corpo["estornos"]] == [40.0]
    assert _pagamento(db, reserva).status == StatusPagamento.ESTORNADO_PARCIALMENTE


def test_percentual_zero_nao_gera_estorno(client, db, reservar, monkeypatch, provedor):
    falso = provedor()
    monkeypatch.setattr(settings, "estorno_percentual_dentro_prazo", 0)
    reserva = reservar()
    corpo = _cancelar(client, reserva.codigo)["cancelamento"]
    assert corpo["estornos"] == []
    assert corpo["valor_estorno"] == 0.0
    assert falso.estornos == []
    assert _pagamento(db, reserva).status == StatusPagamento.PAGO


def test_reserva_nao_paga_nao_gera_estorno(client, db, reservar, provedor):
    falso = provedor()
    reserva = reservar(pagar=False)
    client.post(
        f"/api/reservas/{reserva.codigo}/pagamento",
        json={"metodo": "pix", "resultado_simulado": "recusado"},
    )
    corpo = _cancelar(client, reserva.codigo)["cancelamento"]
    assert corpo["estornos"] == []
    assert falso.estornos == []
    assert db.scalar(select(Estorno)) is None


def test_fora_do_prazo_nao_estorna(client, db, reservar, provedor):
    falso = provedor()
    reserva = reservar()
    reserva.horario.data = hoje_local()
    db.commit()
    resp = client.post(f"/api/reservas/{reserva.codigo}/cancelamento", json={"email": EMAIL})
    assert resp.status_code == 422
    assert falso.estornos == []
    assert db.scalar(select(Estorno)) is None
    assert _pagamento(db, reserva).status == StatusPagamento.PAGO


def test_aviso_ao_dono_informa_o_valor_devolvido(client, reservar, emails):
    _cancelar(client, reservar().codigo)
    [mensagem] = emails
    assert "Valor devolvido ao cliente: R$ 80,00" in mensagem.corpo


def test_aviso_sem_pagamento_nao_fala_em_devolucao(client, reservar, emails):
    _cancelar(client, reservar(pagar=False).codigo)
    [mensagem] = emails
    assert "devolvido" not in mensagem.corpo


# --- Estorno recusado ou com falha -----------------------------------------------------------


def test_estorno_recusado_pelo_provedor(client, db, reservar, provedor):
    provedor(aprovar=False)
    reserva = reservar()
    corpo = _cancelar(client, reserva.codigo)
    assert corpo["reserva"]["status"] == "cancelada"  # o cancelamento vale do mesmo jeito
    [estorno] = corpo["cancelamento"]["estornos"]
    assert estorno["status"] == "recusado"
    assert estorno["processado_em"] is None
    assert _pagamento(db, reserva).status == StatusPagamento.PAGO


def test_falha_no_provedor_deixa_o_estorno_pendente(client, db, reservar, provedor):
    provedor(erro=True)
    reserva = reservar()
    corpo = _cancelar(client, reserva.codigo)
    assert corpo["reserva"]["status"] == "cancelada"
    [estorno] = corpo["cancelamento"]["estornos"]
    assert estorno["status"] == "pendente"
    assert estorno["codigo_transacao"] is None
    assert _pagamento(db, reserva).status == StatusPagamento.PAGO


def test_estorno_pendente_e_reprocessado(client, db, reservar, provedor):
    provedor(erro=True)
    reserva = reservar()
    _cancelar(client, reserva.codigo)

    falso = provedor()  # o provedor voltou
    assert estorno_service.processar_estornos_pendentes(db) == 1
    assert len(falso.estornos) == 1

    estorno = db.scalar(select(Estorno))
    db.refresh(estorno)
    assert estorno.status == StatusEstorno.PROCESSADO
    assert estorno.codigo_transacao == "SIM-ESTORNO"
    assert _pagamento(db, reserva).status == StatusPagamento.ESTORNADO

    # Nada mais pendente: não envia de novo.
    assert estorno_service.processar_estornos_pendentes(db) == 0
    assert len(falso.estornos) == 1


def test_estorno_processado_nao_e_enviado_de_novo(client, db, reservar, provedor):
    falso = provedor()
    _cancelar(client, reservar().codigo)
    estorno = db.scalar(select(Estorno))
    assert estorno_service.processar_estorno(db, estorno.id) is False
    assert len(falso.estornos) == 1


def test_recusado_nao_e_reprocessado(client, db, reservar, provedor):
    falso = provedor(aprovar=False)
    _cancelar(client, reservar().codigo)
    assert estorno_service.processar_estornos_pendentes(db) == 0
    assert len(falso.estornos) == 1


def test_rotina_periodica_reprocessa_estornos(client, db, reservar, provedor, monkeypatch):
    provedor(erro=True)
    _cancelar(client, reservar().codigo)
    monkeypatch.setattr(
        agendador,
        "SessionLocal",
        lambda: Session(bind=db.connection(), join_transaction_mode="create_savepoint"),
    )
    provedor()
    agendador.executar_expiracao()
    estorno = db.scalar(select(Estorno))
    db.refresh(estorno)
    assert estorno.status == StatusEstorno.PROCESSADO


# --- Provedor simulado -----------------------------------------------------------------------


def test_provedor_simulado_aprova_o_estorno():
    resultado = provedor_pagamento.ProvedorSimulado().estornar(
        transacao_original="SIM-X", valor=Decimal("10")
    )
    assert resultado.aprovado
    assert re.fullmatch(r"SIM-[0-9A-F]{20}", resultado.codigo_transacao)
