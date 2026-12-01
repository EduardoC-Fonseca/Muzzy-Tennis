"""Tarefa 14 — criação da reserva pelo cliente sem login (HU01, CT01, CT02, CT04)."""

import re
from datetime import datetime, time, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import select

from app.core.config import settings
from app.core.tempo import hoje_local
from app.db.base import utcnow
from app.models import (
    HorarioQuadra,
    PapelUsuario,
    Reserva,
    StatusHorario,
    StatusReserva,
    Usuario,
)
from app.services import horario_service
from tests.conftest import SENHA_TESTE

RESERVAS = "/api/reservas"
AMANHA = hoje_local() + timedelta(days=1)


@pytest.fixture
def quadra(criar_usuario, nova_quadra):
    dono = criar_usuario(email="dono@muzzi.test")
    return nova_quadra(dono, preco_hora=80, limite_jogadores=4)


def _horario(db, quadra, dia=AMANHA, inicio=10, status=StatusHorario.DISPONIVEL, **campos):
    h = HorarioQuadra(
        quadra_id=quadra.id,
        data=dia,
        hora_inicio=time(inicio),
        hora_fim=time(inicio + 1),
        status=status,
        **campos,
    )
    db.add(h)
    db.commit()
    return h


def _corpo(quadra, horario, **campos):
    corpo = {
        "quadra_id": quadra.id,
        "horario_id": horario.id,
        "quantidade_jogadores": 2,
        "nome": "Ana Cliente",
        "email": "ana@muzzi.test",
        "telefone": "(31) 98888-7777",
    }
    corpo.update(campos)
    return corpo


def _reservar(client, quadra, horario, **campos):
    return client.post(RESERVAS, json=_corpo(quadra, horario, **campos))


def _erros(resp):
    assert resp.status_code == 422, resp.text
    return {e["campo"]: e["mensagem"] for e in resp.json()["erros"]}


# --- Caminho feliz (CT01 até o pagamento) -------------------------------------------------


def test_cria_reserva_sem_login(client, db, quadra):
    h = _horario(db, quadra)
    resp = _reservar(client, quadra, h, observacoes="  Levo as bolinhas  ")
    assert resp.status_code == 201, resp.text
    corpo = resp.json()

    assert re.fullmatch(r"MZ-[2-9A-HJKMNP-Z]{8}", corpo["codigo"])
    assert corpo["status"] == "aguardando_pagamento"
    assert corpo["quantidade_jogadores"] == 2
    assert corpo["valor_total"] == 80.0
    assert corpo["observacoes"] == "Levo as bolinhas"
    assert corpo["quadra"]["id"] == quadra.id and corpo["quadra"]["nome"] == quadra.nome
    assert corpo["horario"] == {
        "id": h.id,
        "data": AMANHA.isoformat(),
        "hora_inicio": "10:00",
        "hora_fim": "11:00",
    }
    assert corpo["cliente"] == {
        "nome": "Ana Cliente",
        "email": "ana@muzzi.test",
        "telefone": "(31) 98888-7777",
    }
    assert corpo["expira_em"].endswith("-03:00") and corpo["criado_em"].endswith("-03:00")


def test_reserva_ocupa_o_horario_e_tem_prazo_para_pagar(client, db, quadra):
    h = _horario(db, quadra)
    antes = utcnow()
    codigo = _reservar(client, quadra, h).json()["codigo"]

    reserva = db.scalar(select(Reserva).where(Reserva.codigo == codigo))
    assert reserva.horario.status == StatusHorario.RESERVADO
    assert reserva.status == StatusReserva.AGUARDANDO_PAGAMENTO
    prazo = timedelta(minutes=settings.reserva_prazo_pagamento_minutos)
    # O DATETIME do MySQL descarta (arredonda) os microssegundos: tolerância de 1 segundo.
    folga = timedelta(seconds=1)
    assert antes + prazo - folga <= reserva.expira_em <= utcnow() + prazo + folga


def test_horario_reservado_some_da_disponibilidade(client, db, quadra):
    h = _horario(db, quadra)
    _horario(db, quadra, inicio=11)
    _reservar(client, quadra, h)
    disponiveis = client.get(f"/api/quadras/{quadra.id}/horarios").json()
    assert [x["hora_inicio"] for x in disponiveis] == ["11:00"]


def test_valor_usa_o_preco_proprio_do_horario(client, db, quadra):
    h = _horario(db, quadra, preco=Decimal("95.50"))
    assert _reservar(client, quadra, h).json()["valor_total"] == 95.5


def test_primeira_reserva_cria_o_cliente_sem_senha(client, db, quadra):
    h = _horario(db, quadra)
    _reservar(client, quadra, h, email="  NOVO@Muzzi.Test ")
    cliente = db.scalar(select(Usuario).where(Usuario.email == "novo@muzzi.test"))
    assert cliente.papel == PapelUsuario.CLIENTE
    assert cliente.senha_hash is None
    assert cliente.ativo


def test_cliente_e_reaproveitado_pelo_email_sem_alterar_os_dados(client, db, quadra):
    h1, h2 = _horario(db, quadra, inicio=8), _horario(db, quadra, inicio=9)
    _reservar(client, quadra, h1)
    resp = _reservar(client, quadra, h2, nome="Outro Nome", telefone=None)
    assert resp.status_code == 201
    assert resp.json()["cliente"]["nome"] == "Ana Cliente"  # não sobrescreve
    clientes = db.scalars(select(Usuario).where(Usuario.email == "ana@muzzi.test")).all()
    assert len(clientes) == 1
    assert len(clientes[0].reservas) == 2


def test_dono_de_quadra_tambem_pode_reservar_com_o_proprio_email(client, db, quadra):
    h = _horario(db, quadra)
    resp = _reservar(client, quadra, h, email="dono@muzzi.test")
    assert resp.status_code == 201
    dono = db.scalar(select(Usuario).where(Usuario.email == "dono@muzzi.test"))
    assert dono.papel == PapelUsuario.DONO_QUADRA  # o papel não muda


def test_codigos_sao_unicos(client, db, quadra):
    horarios = [_horario(db, quadra, inicio=i) for i in (8, 9)]
    codigos = {
        _reservar(client, quadra, h, email=f"c{h.id}@muzzi.test").json()["codigo"] for h in horarios
    }
    assert len(codigos) == 2


def test_reserva_nao_exige_csrf_nem_login(client, db, quadra, criar_usuario):
    """Rota pública: quem está logado por cookie também reserva sem enviar X-CSRF-Token."""
    criar_usuario(email="logado@muzzi.test", senha=SENHA_TESTE)
    client.post("/api/auth/login", data={"username": "logado@muzzi.test", "password": SENHA_TESTE})
    assert client.cookies.get("muzzi_session")
    h = _horario(db, quadra)
    assert _reservar(client, quadra, h).status_code == 201


# --- CT02: horário ocupado e outros conflitos ---------------------------------------------


@pytest.mark.parametrize("status", [StatusHorario.RESERVADO, StatusHorario.BLOQUEADO])
def test_horario_ocupado_da_409(client, db, quadra, status):
    h = _horario(db, quadra, status=status)
    resp = _reservar(client, quadra, h)
    assert resp.status_code == 409
    assert resp.json()["code"] == "HORARIO_INDISPONIVEL"


def test_mesmo_horario_nao_e_reservado_duas_vezes(client, db, quadra):
    h = _horario(db, quadra)
    assert _reservar(client, quadra, h).status_code == 201
    resp = _reservar(client, quadra, h, email="outra@muzzi.test")
    assert resp.status_code == 409
    assert resp.json()["code"] == "HORARIO_INDISPONIVEL"
    assert db.scalar(select(Reserva).where(Reserva.horario_id == h.id)) is not None


def test_horario_que_ja_comecou_da_409(client, db, quadra, monkeypatch):
    agora = datetime.combine(hoje_local(), time(12))
    monkeypatch.setattr(horario_service, "agora_local", lambda: agora)
    h = _horario(db, quadra, dia=hoje_local(), inicio=12)
    resp = _reservar(client, quadra, h)
    assert resp.status_code == 409
    assert resp.json()["code"] == "HORARIO_PASSADO"


def test_horario_de_outra_quadra_da_404(client, db, quadra, criar_usuario, nova_quadra):
    outra = nova_quadra(criar_usuario(email="x@muzzi.test"))
    h = _horario(db, outra)
    resp = _reservar(client, quadra, h)
    assert resp.status_code == 404
    assert resp.json()["code"] == "HORARIO_NAO_ENCONTRADO"


def test_quadra_inativa_nao_aceita_reserva(client, db, quadra):
    h = _horario(db, quadra)
    quadra.ativa = False
    db.commit()
    assert _reservar(client, quadra, h).status_code == 404


# --- CT04: limite de jogadores ------------------------------------------------------------


def test_limite_de_jogadores_e_aceito(client, db, quadra):
    h = _horario(db, quadra)
    assert _reservar(client, quadra, h, quantidade_jogadores=4).status_code == 201


def test_acima_do_limite_de_jogadores_informa_o_maximo(client, db, quadra):
    h = _horario(db, quadra)
    resp = _reservar(client, quadra, h, quantidade_jogadores=5)
    assert resp.status_code == 422
    corpo = resp.json()
    assert corpo["code"] == "LIMITE_JOGADORES_EXCEDIDO"
    assert corpo["limite_jogadores"] == 4
    assert "4 jogadores" in corpo["detail"]
    db.refresh(h)
    assert h.status == StatusHorario.DISPONIVEL  # nada foi reservado


@pytest.mark.parametrize("quantidade", [0, -1])
def test_quantidade_de_jogadores_invalida(client, db, quadra, quantidade):
    h = _horario(db, quadra)
    assert "quantidade_jogadores" in _erros(
        _reservar(client, quadra, h, quantidade_jogadores=quantidade)
    )


# --- Limite de reservas por dia do cliente ------------------------------------------------


def test_limite_de_reservas_no_mesmo_dia(client, db, quadra, criar_usuario, nova_quadra):
    outra = nova_quadra(criar_usuario(email="dono2@muzzi.test"))
    h1, h2 = _horario(db, quadra, inicio=8), _horario(db, outra, inicio=9)
    h3 = _horario(db, quadra, inicio=10)
    assert _reservar(client, quadra, h1).status_code == 201
    assert _reservar(client, outra, h2).status_code == 201  # conta todas as quadras

    resp = _reservar(client, quadra, h3)
    assert resp.status_code == 422
    assert resp.json()["code"] == "LIMITE_RESERVAS_DIA"
    assert resp.json()["limite"] == settings.limite_reservas_dia_cliente


def test_limite_diario_e_por_data_do_horario(client, db, quadra):
    for inicio in (8, 9):
        _reservar(client, quadra, _horario(db, quadra, inicio=inicio))
    outro_dia = _horario(db, quadra, dia=AMANHA + timedelta(days=1))
    assert _reservar(client, quadra, outro_dia).status_code == 201


@pytest.mark.parametrize("status", [StatusReserva.CANCELADA, StatusReserva.EXPIRADA])
def test_reservas_canceladas_ou_expiradas_nao_contam(client, db, quadra, status):
    for inicio in (8, 9):
        _reservar(client, quadra, _horario(db, quadra, inicio=inicio))
    for reserva in db.scalars(select(Reserva)):
        reserva.status = status
    db.commit()
    assert _reservar(client, quadra, _horario(db, quadra, inicio=10)).status_code == 201


def test_cliente_desativado_nao_reserva(client, db, quadra, criar_usuario):
    criar_usuario(email="ana@muzzi.test", senha=None, papel=PapelUsuario.CLIENTE, status=False)
    h = _horario(db, quadra)
    resp = _reservar(client, quadra, h)
    assert resp.status_code == 403
    assert resp.json()["code"] == "CLIENTE_INATIVO"
    db.refresh(h)
    assert h.status == StatusHorario.DISPONIVEL


# --- Validação do corpo ---------------------------------------------------------------------


@pytest.mark.parametrize(
    ("campos", "campo"),
    [
        ({"nome": "   "}, "nome"),
        ({"nome": "123"}, "nome"),
        ({"nome": "Ana123"}, "nome"),
        ({"nome": "@@@"}, "nome"),
        ({"nome": "A"}, "nome"),
        ({"email": "sem-arroba"}, "email"),
        ({"telefone": "123"}, "telefone"),
        ({"observacoes": "x" * 301}, "observacoes"),
        ({"horario_id": 0}, "horario_id"),
        ({"senha": "nao-existe"}, "senha"),
    ],
)
def test_validacoes_do_corpo(client, db, quadra, campos, campo):
    h = _horario(db, quadra)
    assert campo in _erros(_reservar(client, quadra, h, **campos))


@pytest.mark.parametrize("faltando", ["quadra_id", "horario_id", "quantidade_jogadores", "nome"])
def test_campos_obrigatorios(client, db, quadra, faltando):
    h = _horario(db, quadra)
    corpo = _corpo(quadra, h)
    del corpo[faltando]
    erros = _erros(client.post(RESERVAS, json=corpo))
    assert erros[faltando] == "Campo obrigatório."


def test_nome_invalido_explica_a_regra(client, db, quadra):
    h = _horario(db, quadra)
    erros = _erros(_reservar(client, quadra, h, nome="Ana123"))
    assert erros["nome"] == "Use apenas letras, espaços, apóstrofo, hífen e ponto."
    db.refresh(h)
    assert h.status == StatusHorario.DISPONIVEL


@pytest.mark.parametrize("nome", ["Maria José da Silva", "D'Ávila", "João-Pedro", "Ana M. Souza"])
def test_nomes_reais_sao_aceitos(client, db, quadra, nome):
    h = _horario(db, quadra)
    resp = _reservar(client, quadra, h, nome=nome)
    assert resp.status_code == 201, resp.text
    assert resp.json()["cliente"]["nome"] == nome


def test_telefone_e_opcional(client, db, quadra):
    h = _horario(db, quadra)
    corpo = _corpo(quadra, h)
    del corpo["telefone"]
    resp = client.post(RESERVAS, json=corpo)
    assert resp.status_code == 201
    assert resp.json()["cliente"]["telefone"] is None
