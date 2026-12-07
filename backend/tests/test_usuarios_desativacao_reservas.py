"""Tarefa 21 — efeitos da desativação de uma conta sobre as reservas.

- Cliente desativado: as reservas não pagas são canceladas (o horário é liberado) e o
  pagamento passa a responder ``403 CLIENTE_INATIVO``.
- Dono desativado: as reservas futuras das quadras dele (aguardando pagamento ou confirmadas)
  são canceladas, com estorno integral do valor pago e o motivo no cancelamento.
"""

from datetime import time, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import select

from app.core.tempo import agora_local, hoje_local
from app.db.base import utcnow
from app.models import (
    HorarioQuadra,
    PapelUsuario,
    Reserva,
    StatusEstorno,
    StatusHorario,
    StatusPagamento,
    StatusReserva,
)
from app.services import estorno_service, notificacao, provedor_pagamento, reserva_service

DAQUI_3_DIAS = hoje_local() + timedelta(days=3)


@pytest.fixture
def admin(login):
    return login(email="admin@muzzi.test", papel=PapelUsuario.ADMINISTRADOR)


@pytest.fixture
def dono(criar_usuario):
    return criar_usuario(email="dono@muzzi.test", nome="Dono Quadra")


@pytest.fixture
def quadra(dono, nova_quadra):
    return nova_quadra(dono, preco_hora=80)


@pytest.fixture
def emails(monkeypatch):
    enviados: list[notificacao.MensagemEmail] = []
    monkeypatch.setattr(notificacao, "enviar_email", enviados.append)
    return enviados


@pytest.fixture
def reservar(client, db):
    def _reservar(quadra, *, email="ana@muzzi.test", data=DAQUI_3_DIAS, inicio=10, pagar=False):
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
        codigo = resp.json()["codigo"]
        if pagar:
            pago = client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "pix"})
            assert pago.status_code == 201, pago.text
        return db.scalar(select(Reserva).where(Reserva.codigo == codigo))

    return _reservar


def _desativar(client, headers, usuario_id, status=False):
    resp = client.patch(
        f"/api/usuarios/{usuario_id}/status", json={"status": status}, headers=headers
    )
    assert resp.status_code == 200, resp.text
    return resp.json()


def _recarregar(db, reserva):
    db.refresh(reserva)
    db.refresh(reserva.horario)
    if reserva.cancelamento:
        db.refresh(reserva.cancelamento)
    for pagamento in reserva.pagamentos:
        db.refresh(pagamento)
    return reserva


# --- Cliente desativado ----------------------------------------------------------------------


def test_reserva_nao_paga_do_cliente_e_cancelada_e_libera_o_horario(
    client, db, admin, quadra, reservar, emails
):
    admin_usuario, headers = admin
    pendente = reservar(quadra)
    paga = reservar(quadra, inicio=12, pagar=True)

    corpo = _desativar(client, headers, pendente.cliente_id)
    assert corpo["reservas_canceladas"] == 1

    pendente = _recarregar(db, pendente)
    assert pendente.status == StatusReserva.CANCELADA
    assert pendente.horario.status == StatusHorario.DISPONIVEL
    cancelamento = pendente.cancelamento
    assert cancelamento.motivo == reserva_service.MOTIVO_CLIENTE_DESATIVADO
    assert cancelamento.cancelado_por_id == admin_usuario.id
    assert cancelamento.percentual_estorno == 0
    # A reserva já paga continua valendo.
    assert _recarregar(db, paga).status == StatusReserva.CONFIRMADA


def test_cliente_desativado_nao_paga_a_reserva(client, db, admin, quadra, reservar, emails):
    _, headers = admin
    reserva = reservar(quadra)
    _desativar(client, headers, reserva.cliente_id)

    resp = client.post(f"/api/reservas/{reserva.codigo}/pagamento", json={"metodo": "pix"})
    assert resp.status_code == 403
    assert resp.json()["code"] == "CLIENTE_INATIVO"
    assert all(p.status != StatusPagamento.PAGO for p in _recarregar(db, reserva).pagamentos)


def test_reativado_continua_sem_poder_pagar_a_reserva_cancelada(
    client, admin, quadra, reservar, emails
):
    _, headers = admin
    reserva = reservar(quadra)
    _desativar(client, headers, reserva.cliente_id)
    assert _desativar(client, headers, reserva.cliente_id, True)["reservas_canceladas"] == 0

    resp = client.post(f"/api/reservas/{reserva.codigo}/pagamento", json={"metodo": "pix"})
    assert resp.status_code == 409
    assert resp.json()["code"] == "RESERVA_CANCELADA"


def test_horario_liberado_pode_ser_reservado_por_outro(client, admin, quadra, reservar, emails):
    _, headers = admin
    reserva = reservar(quadra)
    _desativar(client, headers, reserva.cliente_id)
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


def test_cliente_recebe_o_aviso_sem_cobranca(client, admin, quadra, reservar, emails):
    _, headers = admin
    reserva = reservar(quadra)
    emails.clear()
    _desativar(client, headers, reserva.cliente_id)

    [mensagem] = emails
    assert mensagem.para == "ana@muzzi.test"
    assert mensagem.assunto.startswith(f"Reserva {reserva.codigo} cancelada: Quadra Central")
    assert f"Motivo: {reserva_service.MOTIVO_CLIENTE_DESATIVADO}" in mensagem.corpo
    assert "Nada foi cobrado por esta reserva." in mensagem.corpo


def test_reserva_com_prazo_vencido_expira_em_vez_de_cancelar(
    client, db, admin, quadra, reservar, emails
):
    _, headers = admin
    reserva = reservar(quadra)
    reserva.expira_em = utcnow() - timedelta(minutes=1)
    db.commit()
    emails.clear()

    assert _desativar(client, headers, reserva.cliente_id)["reservas_canceladas"] == 0
    assert _recarregar(db, reserva).status == StatusReserva.EXPIRADA
    assert emails == []


# --- Dono desativado -------------------------------------------------------------------------


def test_reservas_futuras_das_quadras_sao_canceladas_com_estorno_integral(
    client, db, admin, dono, quadra, reservar, emails
):
    admin_usuario, headers = admin
    pendente = reservar(quadra, email="a@muzzi.test")
    paga = reservar(quadra, email="b@muzzi.test", inicio=12, pagar=True)

    corpo = _desativar(client, headers, dono.id)
    assert corpo["reservas_canceladas"] == 2

    pendente, paga = _recarregar(db, pendente), _recarregar(db, paga)
    for reserva in (pendente, paga):
        assert reserva.status == StatusReserva.CANCELADA
        assert reserva.horario.status == StatusHorario.DISPONIVEL
        assert reserva.cancelamento.motivo == reserva_service.MOTIVO_DONO_DESATIVADO
        assert reserva.cancelamento.cancelado_por_id == admin_usuario.id
    assert pendente.cancelamento.percentual_estorno == 0
    assert pendente.cancelamento.estornos == []

    assert paga.cancelamento.percentual_estorno == 100
    [estorno] = paga.cancelamento.estornos
    assert (estorno.valor, estorno.status) == (Decimal("80.00"), StatusEstorno.PROCESSADO)
    assert paga.pagamentos[0].status == StatusPagamento.ESTORNADO


def test_estorno_integral_mesmo_a_menos_de_24_horas(
    client, db, admin, dono, quadra, reservar, emails
):
    _, headers = admin
    em_breve = agora_local() + timedelta(hours=3)
    if em_breve.date() != hoje_local() or em_breve.hour > 22:
        pytest.skip("o horário de daqui a 3 horas cai no dia seguinte")
    reserva = reservar(quadra, data=hoje_local(), inicio=em_breve.hour, pagar=True)

    _desativar(client, headers, dono.id)
    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.CANCELADA
    assert reserva.cancelamento.dentro_regra_24h is False
    assert reserva.cancelamento.percentual_estorno == 100
    assert reserva.cancelamento.estornos[0].valor == Decimal("80.00")


def test_reservas_passadas_e_de_outros_donos_nao_mudam(
    client, db, admin, dono, quadra, criar_usuario, nova_quadra, reservar, emails
):
    _, headers = admin
    passada = reservar(quadra, pagar=True)
    passada.horario.data = hoje_local() - timedelta(days=1)  # o horário já aconteceu
    db.commit()
    outro = criar_usuario(email="outro@muzzi.test")
    de_outro = reservar(nova_quadra(outro, nome="Quadra Alheia"), email="c@muzzi.test")

    assert _desativar(client, headers, dono.id)["reservas_canceladas"] == 0
    assert _recarregar(db, passada).status == StatusReserva.CONFIRMADA
    assert _recarregar(db, de_outro).status == StatusReserva.AGUARDANDO_PAGAMENTO


def test_reservas_ja_canceladas_ou_expiradas_nao_mudam(
    client, db, admin, dono, quadra, reservar, emails
):
    _, headers = admin
    cancelada = reservar(quadra, pagar=True)
    assert client.post(f"/api/reservas/{cancelada.codigo}/cancelamento").status_code == 201
    expirada = reservar(quadra, inicio=12, email="b@muzzi.test")
    expirada.expira_em = utcnow() - timedelta(minutes=1)
    db.commit()

    assert _desativar(client, headers, dono.id)["reservas_canceladas"] == 0
    cancelada = _recarregar(db, cancelada)
    assert cancelada.cancelamento.motivo is None  # o cancelamento do cliente continua
    assert _recarregar(db, expirada).status == StatusReserva.EXPIRADA


def test_cada_cliente_recebe_o_aviso_com_o_valor_devolvido(
    client, admin, dono, quadra, reservar, emails
):
    _, headers = admin
    pendente = reservar(quadra, email="a@muzzi.test")
    paga = reservar(quadra, email="b@muzzi.test", inicio=12, pagar=True)
    emails.clear()

    _desativar(client, headers, dono.id)
    por_email = {m.para: m for m in emails}
    assert set(por_email) == {"a@muzzi.test", "b@muzzi.test"}
    assert por_email["a@muzzi.test"].assunto.startswith(f"Reserva {pendente.codigo} cancelada")
    corpo = por_email["b@muzzi.test"].corpo
    assert f"Motivo: {reserva_service.MOTIVO_DONO_DESATIVADO}" in corpo
    assert "Valor devolvido: R$ 80,00." in corpo
    assert paga.codigo in corpo


def test_consulta_mostra_o_motivo_e_o_estorno(client, admin, dono, quadra, reservar, emails):
    _, headers = admin
    reserva = reservar(quadra, pagar=True)
    _desativar(client, headers, dono.id)
    corpo = client.get(f"/api/reservas/{reserva.codigo}").json()
    assert corpo["status"] == "cancelada"
    assert corpo["cancelamento"]["motivo"] == reserva_service.MOTIVO_DONO_DESATIVADO
    assert corpo["cancelamento"]["valor_estorno"] == 80.0
    assert corpo["cancelamento_permitido"] is False


def test_falha_no_provedor_mantem_o_cancelamento_e_o_estorno_fica_pendente(
    client, db, admin, dono, quadra, reservar, emails, monkeypatch
):
    _, headers = admin
    reserva = reservar(quadra, pagar=True)

    class _ForaDoAr(provedor_pagamento.ProvedorSimulado):
        def estornar(self, **_):
            raise ConnectionError("provedor fora do ar")

    monkeypatch.setattr(estorno_service, "obter_provedor", lambda: _ForaDoAr())
    assert _desativar(client, headers, dono.id)["reservas_canceladas"] == 1
    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.CANCELADA
    assert reserva.cancelamento.estornos[0].status == StatusEstorno.PENDENTE


def test_reativar_o_dono_nao_restaura_as_reservas(
    client, db, admin, dono, quadra, reservar, emails
):
    _, headers = admin
    reserva = reservar(quadra, pagar=True)
    _desativar(client, headers, dono.id)
    assert _desativar(client, headers, dono.id, True)["reservas_canceladas"] == 0
    assert _recarregar(db, reserva).status == StatusReserva.CANCELADA
    # Desativar de novo não cancela nada a mais.
    _desativar(client, headers, dono.id)
    assert _desativar(client, headers, dono.id)["reservas_canceladas"] == 0
