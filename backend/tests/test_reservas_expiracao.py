"""Tarefa 53 — expiração automática das reservas sem pagamento e liberação do horário (CT03)."""

import asyncio
from datetime import time, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core import agendador
from app.core.config import settings
from app.core.tempo import hoje_local
from app.db.base import utcnow
from app.models import Cancelamento, HorarioQuadra, Reserva, StatusHorario, StatusReserva
from app.scripts import expirar_reservas as script
from app.services.reserva_service import MOTIVO_EXPIRACAO, expirar_reservas_vencidas

DAQUI_3_DIAS = hoje_local() + timedelta(days=3)


@pytest.fixture
def quadra(criar_usuario, nova_quadra):
    return nova_quadra(criar_usuario(email="dono@muzzi.test"), preco_hora=80)


@pytest.fixture
def reservar(client, db, quadra):
    """Cria um horário e uma reserva pela API; devolve a ``Reserva`` do banco."""

    def _reservar(inicio=10, email="ana@muzzi.test", data=DAQUI_3_DIAS):
        h = HorarioQuadra(
            quadra_id=quadra.id,
            data=data,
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
                "nome": "Ana Cliente",
                "email": email,
            },
        )
        assert resp.status_code == 201, resp.text
        return db.scalar(select(Reserva).where(Reserva.codigo == resp.json()["codigo"]))

    return _reservar


def _vencer(db, *reservas):
    for reserva in reservas:
        reserva.expira_em = utcnow() - timedelta(seconds=1)
    db.commit()


def _recarregar(db, reserva) -> Reserva:
    db.refresh(reserva)
    db.refresh(reserva.horario)
    return reserva


# --- A rotina ------------------------------------------------------------------------------


def test_expira_reserva_vencida_e_libera_o_horario(db, reservar):
    reserva = reservar()
    _vencer(db, reserva)

    assert expirar_reservas_vencidas(db) == 1

    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.EXPIRADA
    assert reserva.horario.status == StatusHorario.DISPONIVEL
    assert reserva.pagamentos == []


def test_registra_cancelamento_automatico_do_sistema(db, reservar):
    """Decisão D2: o cancelamento feito pelo sistema tem ``cancelado_por_id`` nulo."""
    reserva = reservar()
    _vencer(db, reserva)
    expirar_reservas_vencidas(db)

    cancelamento = _recarregar(db, reserva).cancelamento
    assert cancelamento is not None
    assert cancelamento.cancelado_por_id is None
    assert cancelamento.motivo == MOTIVO_EXPIRACAO
    assert cancelamento.percentual_estorno == Decimal(0)
    assert cancelamento.dentro_regra_24h is True  # o horário é daqui a 3 dias
    assert cancelamento.estornos == []


def test_dentro_regra_24h_falso_quando_o_horario_e_proximo(db, reservar):
    reserva = reservar()
    reserva.horario.data = hoje_local()  # menos de 24 horas até o horário
    _vencer(db, reserva)
    expirar_reservas_vencidas(db)
    assert _recarregar(db, reserva).cancelamento.dentro_regra_24h is False


def test_nao_expira_reserva_dentro_do_prazo(db, reservar):
    reserva = reservar()
    assert expirar_reservas_vencidas(db) == 0
    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.AGUARDANDO_PAGAMENTO
    assert reserva.horario.status == StatusHorario.RESERVADO
    assert reserva.cancelamento is None


@pytest.mark.parametrize(
    "status", [StatusReserva.CONFIRMADA, StatusReserva.CANCELADA, StatusReserva.CONCLUIDA]
)
def test_so_expira_reserva_aguardando_pagamento(db, reservar, status):
    reserva = reservar()
    reserva.status = status
    _vencer(db, reserva)
    assert expirar_reservas_vencidas(db) == 0
    reserva = _recarregar(db, reserva)
    assert reserva.status == status
    assert reserva.horario.status == StatusHorario.RESERVADO


def test_horario_bloqueado_pelo_dono_continua_bloqueado(db, reservar):
    reserva = reservar()
    reserva.horario.status = StatusHorario.BLOQUEADO
    _vencer(db, reserva)
    expirar_reservas_vencidas(db)
    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.EXPIRADA
    assert reserva.horario.status == StatusHorario.BLOQUEADO


def test_expira_varias_e_respeita_o_limite_por_execucao(db, reservar):
    reservas = [reservar(inicio=8 + i, email=f"cliente{i}@muzzi.test") for i in range(3)]
    _vencer(db, *reservas)

    assert expirar_reservas_vencidas(db, limite=2) == 2
    assert expirar_reservas_vencidas(db, limite=2) == 1
    assert expirar_reservas_vencidas(db, limite=2) == 0
    assert {_recarregar(db, r).status for r in reservas} == {StatusReserva.EXPIRADA}


def test_rodar_de_novo_nao_duplica_o_cancelamento(db, reservar):
    reserva = reservar()
    _vencer(db, reserva)
    expirar_reservas_vencidas(db)
    expirar_reservas_vencidas(db)
    total = db.scalars(select(Cancelamento).where(Cancelamento.reserva_id == reserva.id)).all()
    assert len(total) == 1


# --- Efeitos para o cliente ----------------------------------------------------------------


def test_horario_liberado_volta_a_disponibilidade_e_pode_ser_reservado(
    client, db, reservar, quadra
):
    reserva = reservar()
    _vencer(db, reserva)
    assert client.get(f"/api/quadras/{quadra.id}/horarios").json() == []

    expirar_reservas_vencidas(db)

    disponiveis = client.get(f"/api/quadras/{quadra.id}/horarios").json()
    assert [h["id"] for h in disponiveis] == [reserva.horario_id]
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


def test_reserva_expirada_nao_conta_no_limite_diario(db, reservar):
    primeira = reservar(inicio=8)
    segunda = reservar(inicio=9)
    _vencer(db, primeira, segunda)
    expirar_reservas_vencidas(db)
    reservar(inicio=10)  # o mesmo cliente pode reservar de novo no mesmo dia


def test_pagar_reserva_expirada_pela_rotina_da_409(client, db, reservar):
    reserva = reservar()
    _vencer(db, reserva)
    expirar_reservas_vencidas(db)
    resp = client.post(f"/api/reservas/{reserva.codigo}/pagamento", json={"metodo": "pix"})
    assert resp.status_code == 409
    assert resp.json()["code"] == "RESERVA_EXPIRADA"


def test_pagamento_apos_o_prazo_tambem_registra_o_cancelamento(client, db, reservar):
    """A expiração feita no pagamento (tarefa 15) usa a mesma função da rotina."""
    reserva = reservar()
    _vencer(db, reserva)
    client.post(f"/api/reservas/{reserva.codigo}/pagamento", json={"metodo": "pix"})
    cancelamento = _recarregar(db, reserva).cancelamento
    assert cancelamento is not None
    assert cancelamento.cancelado_por_id is None


# --- Execução periódica e script -----------------------------------------------------------


@pytest.fixture
def sessao_do_teste(db, monkeypatch):
    """Faz a rotina abrir a própria sessão na mesma conexão (e transação) do teste."""
    monkeypatch.setattr(
        agendador,
        "SessionLocal",
        lambda: Session(bind=db.connection(), join_transaction_mode="create_savepoint"),
    )


def test_executar_expiracao_usa_sessao_propria(db, reservar, sessao_do_teste):
    reserva = reservar()
    _vencer(db, reserva)
    assert agendador.executar_expiracao() == 1
    assert _recarregar(db, reserva).status == StatusReserva.EXPIRADA


def test_script_expira_e_informa_o_total(db, reservar, sessao_do_teste, capsys):
    _vencer(db, reservar())
    script.main()
    assert capsys.readouterr().out.strip() == "Reservas expiradas: 1"


def test_rotina_periodica_executa_e_sobrevive_a_erros(monkeypatch):
    chamadas = []

    def falsa():
        chamadas.append(1)
        if len(chamadas) == 1:
            raise RuntimeError("banco fora do ar")
        return 0

    monkeypatch.setattr(agendador, "executar_expiracao", falsa)
    monkeypatch.setattr(settings, "expiracao_intervalo_segundos", 1)
    monkeypatch.setattr(agendador.asyncio, "sleep", _sleep_curto)

    async def rodar():
        async with agendador.rotinas_periodicas():
            while len(chamadas) < 3:
                await _sleep_original(0.01)

    asyncio.run(asyncio.wait_for(rodar(), timeout=5))
    assert len(chamadas) >= 3  # a falha da primeira execução não parou a rotina


def test_intervalo_zero_desliga_a_rotina(monkeypatch):
    chamadas = []
    monkeypatch.setattr(agendador, "executar_expiracao", lambda: chamadas.append(1))
    monkeypatch.setattr(settings, "expiracao_intervalo_segundos", 0)

    async def rodar():
        async with agendador.rotinas_periodicas():
            await asyncio.sleep(0.05)

    asyncio.run(rodar())
    assert chamadas == []


_sleep_original = asyncio.sleep


async def _sleep_curto(_segundos):
    await _sleep_original(0.001)
