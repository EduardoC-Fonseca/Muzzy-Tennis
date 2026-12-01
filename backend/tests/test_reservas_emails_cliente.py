"""Tarefa 69 — e-mails ao cliente com o código da reserva e o link de cancelamento."""

from datetime import time, timedelta

import pytest
from sqlalchemy import select

from app.core.config import settings
from app.core.tempo import hoje_local, utc_para_local
from app.models import HorarioQuadra, Reserva, StatusHorario
from app.services import notificacao

DAQUI_3_DIAS = hoje_local() + timedelta(days=3)
EMAIL = "ana@muzzi.test"


@pytest.fixture
def quadra(criar_usuario, nova_quadra):
    dono = criar_usuario(email="dono@muzzi.test")
    return nova_quadra(dono, preco_hora=80, numero="120")


@pytest.fixture
def emails(monkeypatch):
    enviados: list[notificacao.MensagemEmail] = []
    monkeypatch.setattr(notificacao, "enviar_email", enviados.append)
    return enviados


@pytest.fixture
def reservar(client, db, quadra):
    def _reservar(**extra):
        h = HorarioQuadra(
            quadra_id=quadra.id,
            data=DAQUI_3_DIAS,
            hora_inicio=time(10),
            hora_fim=time(11),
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
                "email": EMAIL,
                **extra,
            },
        )
        assert resp.status_code == 201, resp.text
        return resp.json()["codigo"]

    return _reservar


def _pagar(client, codigo, **extra):
    return client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "pix", **extra})


def _link(codigo):
    return f"http://localhost:8080/#/cancelar-reserva?codigo={codigo}"


# --- Reserva criada --------------------------------------------------------------------------


def test_cliente_recebe_o_codigo_ao_reservar(client, db, reservar, emails):
    codigo = reservar(observacoes="Levar bolinhas")
    [mensagem] = emails
    data = f"{DAQUI_3_DIAS:%d/%m/%Y}"

    assert mensagem.para == EMAIL
    assert (
        mensagem.assunto == f"Reserva {codigo} recebida: Quadra Central, {data}, das 10:00 às 11:00"
    )
    corpo = mensagem.corpo
    assert "Olá, Ana Cliente." in corpo
    assert f"Código da reserva: {codigo}" in corpo
    assert "Quadra: Quadra Central" in corpo
    assert "Endereço: Rua das Flores, 120, Centro, João Monlevade/MG" in corpo
    assert f"Data e horário: {data}, das 10:00 às 11:00" in corpo
    assert "Jogadores: 2" in corpo
    assert "Valor: R$ 80,00" in corpo
    assert "Observações: Levar bolinhas" in corpo
    assert "Situação: aguardando pagamento" in corpo
    assert (
        "Para cancelar, acesse o link abaixo e informe o e-mail usado na reserva e o código "
        f"{codigo}:\n{_link(codigo)}" in corpo
    )


def test_prazo_de_pagamento_no_horario_local(client, db, reservar, emails):
    codigo = reservar()
    reserva = db.scalar(select(Reserva).where(Reserva.codigo == codigo))
    prazo = utc_para_local(reserva.expira_em)
    assert f"Pague até {prazo:%d/%m/%Y} às {prazo:%H:%M}." in emails[0].corpo


def test_sem_numero_e_sem_observacoes(client, db, reservar, quadra, emails):
    quadra.numero = None
    db.commit()
    reservar()
    corpo = emails[0].corpo
    assert "Endereço: Rua das Flores, Centro, João Monlevade/MG" in corpo
    assert "Observações" not in corpo


def test_reserva_recusada_nao_envia_email(client, reservar, emails):
    resp = client.post(
        "/api/reservas",
        json={
            "quadra_id": 999,
            "horario_id": 999,
            "quantidade_jogadores": 2,
            "nome": "Ana Cliente",
            "email": EMAIL,
        },
    )
    assert resp.status_code == 404
    assert emails == []


# --- Pagamento confirmado --------------------------------------------------------------------


def test_cliente_recebe_a_confirmacao_do_pagamento(client, reservar, emails):
    codigo = reservar()
    assert _pagar(client, codigo).status_code == 201
    assert len(emails) == 2
    mensagem = emails[1]
    data = f"{DAQUI_3_DIAS:%d/%m/%Y}"
    limite = DAQUI_3_DIAS - timedelta(days=1)

    assert mensagem.para == EMAIL
    assert mensagem.assunto == (
        f"Reserva {codigo} confirmada: Quadra Central, {data}, das 10:00 às 11:00"
    )
    corpo = mensagem.corpo
    assert "Pagamento confirmado: a sua reserva está garantida." in corpo
    assert f"Código da reserva: {codigo}" in corpo
    assert "Situação: confirmada" in corpo
    assert "Você pode cancelar até 24 horas antes do início do horário" in corpo
    assert f"(até {limite:%d/%m/%Y} às 10:00), com devolução de 100% do valor pago." in corpo
    assert _link(codigo) in corpo


def test_regra_de_cancelamento_vem_da_configuracao(client, reservar, emails, monkeypatch):
    monkeypatch.setattr(settings, "cancelamento_antecedencia_horas", 48)
    monkeypatch.setattr(settings, "estorno_percentual_dentro_prazo", 0)
    _pagar(client, reservar())
    corpo = emails[1].corpo
    limite = DAQUI_3_DIAS - timedelta(days=2)
    assert "Você pode cancelar até 48 horas antes do início do horário" in corpo
    assert f"(até {limite:%d/%m/%Y} às 10:00), sem devolução." in corpo


def test_pagamento_recusado_nao_envia_confirmacao(client, reservar, emails):
    codigo = reservar()
    assert _pagar(client, codigo, resultado_simulado="recusado").status_code == 402
    assert len(emails) == 1  # só o da reserva criada


def test_pagar_de_novo_nao_envia_outra_confirmacao(client, reservar, emails):
    codigo = reservar()
    _pagar(client, codigo)
    assert _pagar(client, codigo).status_code == 409
    assert len(emails) == 2


# --- Link de cancelamento --------------------------------------------------------------------


def test_link_usa_o_endereco_configurado(monkeypatch):
    monkeypatch.setattr(settings, "frontend_url", "https://muzzi.example/")
    monkeypatch.setattr(settings, "frontend_rota_cancelamento", "/cancelar")
    assert (
        notificacao.link_de_cancelamento("MZ-ABC12345")
        == "https://muzzi.example/cancelar?codigo=MZ-ABC12345"
    )


def test_link_leva_ao_cancelamento_com_o_email(client, reservar, emails):
    """O link traz o código; com o e-mail da reserva, o cancelamento funciona."""
    codigo = reservar()
    link = notificacao.link_de_cancelamento(codigo)
    codigo_do_link = link.split("codigo=")[1]
    resp = client.post(f"/api/reservas/{codigo_do_link}/cancelamento", json={"email": EMAIL})
    assert resp.status_code == 201
    assert EMAIL not in link


def test_falha_no_envio_nao_desfaz_a_reserva(client, db, reservar, monkeypatch, caplog):
    def smtp_fora_do_ar(*_args, **_kwargs):
        raise ConnectionRefusedError("SMTP fora do ar")

    monkeypatch.setattr(notificacao.smtplib, "SMTP", smtp_fora_do_ar)
    monkeypatch.setattr(settings, "smtp_host", "smtp.invalido.test")
    codigo = reservar()
    assert db.scalar(select(Reserva).where(Reserva.codigo == codigo)) is not None
    assert f"Falha ao enviar e-mail para {EMAIL}" in caplog.text
