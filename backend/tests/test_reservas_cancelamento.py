"""Tarefa 16 — cancelamento pelo cliente e regra das 24 horas (HU02, CT05, CT06, CT14)."""

from datetime import datetime, time, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import select

from app.core.config import settings
from app.core.tempo import hoje_local
from app.db.base import utcnow
from app.models import Cancelamento, HorarioQuadra, Reserva, StatusHorario, StatusReserva
from app.services import notificacao, reserva_service

DAQUI_3_DIAS = hoje_local() + timedelta(days=3)
EMAIL = "ana@muzzi.test"


@pytest.fixture
def quadra(criar_usuario, nova_quadra):
    dono = criar_usuario(email="dono@muzzi.test", nome="Carlos Dono")
    return nova_quadra(dono, preco_hora=80)


@pytest.fixture
def emails(monkeypatch):
    """Captura os e-mails ao dono em vez de enviá-los (os do cliente, da tarefa 69, são
    testados em ``test_reservas_emails_cliente.py``)."""
    enviados: list[notificacao.MensagemEmail] = []

    def _capturar(mensagem):
        if mensagem.para == "dono@muzzi.test":
            enviados.append(mensagem)

    monkeypatch.setattr(notificacao, "enviar_email", _capturar)
    return enviados


@pytest.fixture
def reservar(client, db, quadra):
    """Cria um horário e uma reserva pela API (paga, por padrão); devolve a ``Reserva``."""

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
                "telefone": "31999990000",
            },
        )
        assert resp.status_code == 201, resp.text
        codigo = resp.json()["codigo"]
        if pagar:
            pago = client.post(f"/api/reservas/{codigo}/pagamento", json={"metodo": "pix"})
            assert pago.status_code == 201, pago.text
        return db.scalar(select(Reserva).where(Reserva.codigo == codigo))

    return _reservar


def _cancelar(client, codigo, email=EMAIL, **campos):
    return client.post(f"/api/reservas/{codigo}/cancelamento", json={"email": email, **campos})


def _recarregar(db, reserva) -> Reserva:
    db.refresh(reserva)
    db.refresh(reserva.horario)
    return reserva


def _mover_para_hoje(db, reserva):
    """Deixa a reserva a menos de 24 horas do início."""
    reserva.horario.data = hoje_local()
    db.commit()


# --- CT05: confirmada, com pelo menos 24 horas -----------------------------------------------


def test_cancela_reserva_confirmada_com_antecedencia(client, db, reservar, emails):
    reserva = reservar()
    resp = _cancelar(client, reserva.codigo, motivo="Vou viajar")
    assert resp.status_code == 201, resp.text
    corpo = resp.json()

    assert corpo["reserva"]["status"] == "cancelada"
    assert corpo["cancelamento"] == {
        "motivo": "Vou viajar",
        "dentro_regra_24h": True,
        "percentual_estorno": 100.0,
        "valor_estorno": 80.0,
        "cancelado_em": corpo["cancelamento"]["cancelado_em"],
        "estornos": corpo["cancelamento"]["estornos"],
    }
    assert corpo["cancelamento"]["cancelado_em"].endswith("-03:00")

    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.CANCELADA
    assert reserva.horario.status == StatusHorario.DISPONIVEL
    assert reserva.cancelamento.cancelado_por_id == reserva.cliente_id  # D2: foi o cliente
    assert reserva.cancelamento.percentual_estorno == Decimal(100)


def test_valor_do_estorno_acompanha_o_valor_pago(client, reservar, emails):
    reserva = reservar(preco=Decimal("95.50"))
    assert _cancelar(client, reserva.codigo).json()["cancelamento"]["valor_estorno"] == 95.5


def test_percentual_vem_da_configuracao(client, reservar, emails, monkeypatch):
    monkeypatch.setattr(settings, "estorno_percentual_dentro_prazo", 50)
    corpo = _cancelar(client, reservar().codigo).json()["cancelamento"]
    assert corpo["percentual_estorno"] == 50.0
    assert corpo["valor_estorno"] == 40.0


def test_horario_cancelado_volta_a_disponibilidade_e_pode_ser_reservado(
    client, reservar, quadra, emails
):
    reserva = reservar()
    _cancelar(client, reserva.codigo)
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


def test_reserva_cancelada_nao_conta_no_limite_diario(client, reservar, emails):
    _cancelar(client, reservar(inicio=8).codigo)
    _cancelar(client, reservar(inicio=9).codigo)
    reservar(inicio=10)  # o mesmo cliente pode reservar de novo no mesmo dia


def test_horario_bloqueado_pelo_dono_continua_bloqueado(client, db, reservar, emails):
    reserva = reservar()
    reserva.horario.status = StatusHorario.BLOQUEADO
    db.commit()
    _cancelar(client, reserva.codigo)
    assert _recarregar(db, reserva).horario.status == StatusHorario.BLOQUEADO


# --- CT06: confirmada, com menos de 24 horas -------------------------------------------------


def test_nao_cancela_confirmada_com_menos_de_24_horas(client, db, reservar, emails):
    reserva = reservar()
    _mover_para_hoje(db, reserva)

    resp = _cancelar(client, reserva.codigo)
    assert resp.status_code == 422
    corpo = resp.json()
    assert corpo["code"] == "PRAZO_CANCELAMENTO_EXCEDIDO"
    assert "24 horas" in corpo["detail"]
    assert corpo["antecedencia_minima_horas"] == 24

    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.CONFIRMADA
    assert reserva.horario.status == StatusHorario.RESERVADO
    assert reserva.cancelamento is None
    assert emails == []


@pytest.mark.parametrize(
    ("antes_do_inicio", "permitido"),
    [
        (timedelta(hours=24), True),  # exatamente 24 horas: ainda pode
        (timedelta(hours=23, minutes=59), False),
    ],
)
def test_limite_exato_das_24_horas(
    client, reservar, emails, monkeypatch, antes_do_inicio, permitido
):
    reserva = reservar(inicio=10)
    inicio = datetime.combine(DAQUI_3_DIAS, time(10))
    monkeypatch.setattr(reserva_service, "agora_local", lambda: inicio - antes_do_inicio)
    resp = _cancelar(client, reserva.codigo)
    assert resp.status_code == (201 if permitido else 422)


def test_antecedencia_vem_da_configuracao(client, db, reservar, emails, monkeypatch):
    monkeypatch.setattr(settings, "cancelamento_antecedencia_horas", 24 * 4)
    resp = _cancelar(client, reservar().codigo)  # horário daqui a 3 dias
    assert resp.status_code == 422
    assert resp.json()["antecedencia_minima_horas"] == 96


# --- Reserva aguardando pagamento ------------------------------------------------------------


def test_cancela_reserva_aguardando_pagamento_sem_estorno(client, db, reservar, emails):
    reserva = reservar(pagar=False)
    corpo = _cancelar(client, reserva.codigo).json()
    assert corpo["reserva"]["status"] == "cancelada"
    assert corpo["cancelamento"]["percentual_estorno"] == 0.0
    assert corpo["cancelamento"]["valor_estorno"] == 0.0
    assert _recarregar(db, reserva).horario.status == StatusHorario.DISPONIVEL


def test_aguardando_pagamento_pode_cancelar_com_menos_de_24_horas(client, db, reservar, emails):
    reserva = reservar(pagar=False)
    _mover_para_hoje(db, reserva)
    resp = _cancelar(client, reserva.codigo)
    assert resp.status_code == 201
    assert resp.json()["cancelamento"]["dentro_regra_24h"] is False


def test_recusa_anterior_nao_gera_estorno(client, reservar, emails):
    reserva = reservar(pagar=False)
    client.post(
        f"/api/reservas/{reserva.codigo}/pagamento",
        json={"metodo": "pix", "resultado_simulado": "recusado"},
    )
    assert _cancelar(client, reserva.codigo).json()["cancelamento"]["valor_estorno"] == 0.0


def test_prazo_de_pagamento_vencido_da_409_expirada(client, db, reservar, emails):
    reserva = reservar(pagar=False)
    reserva.expira_em = utcnow() - timedelta(seconds=1)
    db.commit()
    resp = _cancelar(client, reserva.codigo)
    assert resp.status_code == 409
    assert resp.json()["code"] == "RESERVA_EXPIRADA"
    reserva = _recarregar(db, reserva)
    assert reserva.status == StatusReserva.EXPIRADA
    assert reserva.cancelamento.cancelado_por_id is None  # foi o sistema
    assert emails == []


# --- Situações que não permitem cancelar -----------------------------------------------------


def test_nao_cancela_duas_vezes(client, db, reservar, emails):
    reserva = reservar()
    _cancelar(client, reserva.codigo)
    resp = _cancelar(client, reserva.codigo)
    assert resp.status_code == 409
    assert resp.json()["code"] == "RESERVA_CANCELADA"
    total = db.scalars(select(Cancelamento).where(Cancelamento.reserva_id == reserva.id)).all()
    assert len(total) == 1
    assert len(emails) == 1


@pytest.mark.parametrize(
    ("status", "code"),
    [(StatusReserva.EXPIRADA, "RESERVA_EXPIRADA"), (StatusReserva.CONCLUIDA, "RESERVA_CONCLUIDA")],
)
def test_status_que_nao_permitem_cancelar(client, db, reservar, emails, status, code):
    reserva = reservar()
    reserva.status = status
    db.commit()
    resp = _cancelar(client, reserva.codigo)
    assert resp.status_code == 409
    assert resp.json()["code"] == code


def test_email_diferente_da_404_sem_revelar_a_reserva(client, db, reservar, emails):
    reserva = reservar()
    resp = _cancelar(client, reserva.codigo, email="outra@muzzi.test")
    assert resp.status_code == 404
    assert resp.json()["code"] == "RESERVA_NAO_ENCONTRADA"
    assert _recarregar(db, reserva).status == StatusReserva.CONFIRMADA


def test_email_e_codigo_sem_diferenciar_maiusculas(client, reservar, emails):
    reserva = reservar()
    resp = _cancelar(client, reserva.codigo.lower(), email="  ANA@Muzzi.test ")
    assert resp.status_code == 201


def test_codigo_inexistente_da_404(client, emails):
    resp = _cancelar(client, "MZ-NAOEXIST")
    assert resp.status_code == 404
    assert resp.json()["code"] == "RESERVA_NAO_ENCONTRADA"


@pytest.mark.parametrize(
    ("corpo", "campo"),
    [
        ({}, "email"),
        ({"email": "invalido"}, "email"),
        ({"email": EMAIL, "motivo": "x" * 301}, "motivo"),
        ({"email": EMAIL, "quem": "dono"}, "quem"),
    ],
)
def test_validacoes_do_corpo(client, reservar, emails, corpo, campo):
    resp = client.post(f"/api/reservas/{reservar().codigo}/cancelamento", json=corpo)
    assert resp.status_code == 422
    assert campo in {e["campo"] for e in resp.json()["erros"]}


def test_motivo_em_branco_vira_nulo(client, reservar, emails):
    corpo = _cancelar(client, reservar().codigo, motivo="   ").json()
    assert corpo["cancelamento"]["motivo"] is None


def test_pagar_reserva_cancelada_da_409(client, reservar, emails):
    reserva = reservar(pagar=False)
    _cancelar(client, reserva.codigo)
    resp = client.post(f"/api/reservas/{reserva.codigo}/pagamento", json={"metodo": "pix"})
    assert resp.status_code == 409
    assert resp.json()["code"] == "RESERVA_CANCELADA"


# --- CT14: aviso ao dono ---------------------------------------------------------------------


def test_dono_recebe_aviso_por_email(client, reservar, emails):
    reserva = reservar()
    _cancelar(client, reserva.codigo, motivo="Vou viajar")

    [mensagem] = emails
    assert mensagem.para == "dono@muzzi.test"
    assert "Quadra Central" in mensagem.assunto
    assert f"{DAQUI_3_DIAS:%d/%m/%Y}" in mensagem.assunto
    assert reserva.codigo in mensagem.corpo
    assert "Carlos Dono" in mensagem.corpo
    assert "Ana Cliente (ana@muzzi.test, 31999990000)" in mensagem.corpo
    assert "das 10:00 às 11:00" in mensagem.corpo
    assert "R$ 80,00" in mensagem.corpo
    assert "Motivo informado: Vou viajar" in mensagem.corpo


def test_sem_smtp_o_email_vai_para_o_log(monkeypatch):
    registros = []
    monkeypatch.setattr(settings, "smtp_host", None)
    monkeypatch.setattr(notificacao.logger, "info", lambda *args: registros.append(args))
    monkeypatch.setattr(
        notificacao.smtplib, "SMTP", lambda *a, **k: pytest.fail("não deveria abrir SMTP")
    )
    notificacao.enviar_email(notificacao.MensagemEmail("dono@x.test", "Assunto", "Corpo"))
    assert registros and "dono@x.test" in registros[0]


class _SMTPFalso:
    instancias: list["_SMTPFalso"] = []
    falhar = False

    def __init__(self, host, port, timeout):
        self.host, self.port, self.timeout = host, port, timeout
        self.passos: list = []
        _SMTPFalso.instancias.append(self)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False

    def starttls(self):
        self.passos.append("starttls")

    def login(self, usuario, senha):
        self.passos.append(("login", usuario, senha))

    def send_message(self, email):
        if _SMTPFalso.falhar:
            raise OSError("conexão recusada")
        self.passos.append(("send", email["To"], email["Subject"], email["From"]))


@pytest.fixture
def smtp_falso(monkeypatch):
    _SMTPFalso.instancias, _SMTPFalso.falhar = [], False
    monkeypatch.setattr(notificacao.smtplib, "SMTP", _SMTPFalso)
    monkeypatch.setattr(settings, "smtp_host", "smtp.exemplo.test")
    monkeypatch.setattr(settings, "smtp_port", 2525)
    monkeypatch.setattr(settings, "smtp_usuario", "usuario")
    monkeypatch.setattr(settings, "smtp_senha", "segredo")
    return _SMTPFalso


def test_com_smtp_o_email_e_enviado(smtp_falso):
    notificacao.enviar_email(notificacao.MensagemEmail("dono@x.test", "Assunto", "Corpo"))
    [smtp] = smtp_falso.instancias
    assert (smtp.host, smtp.port) == ("smtp.exemplo.test", 2525)
    assert smtp.passos == [
        "starttls",
        ("login", "usuario", "segredo"),
        ("send", "dono@x.test", "Assunto", settings.email_remetente),
    ]


def test_falha_no_envio_nao_desfaz_o_cancelamento(client, db, reservar, smtp_falso, monkeypatch):
    smtp_falso.falhar = True
    erros = []
    monkeypatch.setattr(notificacao.logger, "exception", lambda *args: erros.append(args))
    reserva = reservar()
    resp = _cancelar(client, reserva.codigo)
    assert resp.status_code == 201
    assert _recarregar(db, reserva).status == StatusReserva.CANCELADA
    assert erros  # a falha foi registrada no log
